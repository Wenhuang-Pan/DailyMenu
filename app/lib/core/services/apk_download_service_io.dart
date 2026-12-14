// WHY: 该文件仅在 dart:io 可用平台参与编译，Web 端由 stub 替代
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// APK 应用内下载与安装服务（IO 平台实现）。
///
/// Android 走系统 `DownloadManager`（后台下载不中断、自带通知栏进度）；
/// 其他 IO 平台走前台流式下载。下载完成后通过系统安装器覆盖安装。
class ApkDownloadService {
  ApkDownloadService._();

  static http.Client? _activeClient;
  static bool _cancelRequested = false;

  // WHY: 与 android/.../MainActivity.kt 注册的系统下载通道名保持一致
  static const MethodChannel _systemChannel = MethodChannel(
    'daily_menu/system_downloader/methods',
  );

  /// 下载到本地的 APK 文件名（与原生侧保持一致）。
  ///
  /// WHY: 固定文件名，重装时覆盖旧包，避免私有目录堆积多个安装包。
  static const String apkFileName = 'daily_menu_update.apk';

  /// 当前平台能否在应用内直接安装 APK。
  ///
  /// @return 仅 Android 返回 true；iOS/桌面/Web 均无法安装 APK 安装包
  static bool get canInstallInApp => !kIsWeb && Platform.isAndroid;

  /// 当前平台是否支持系统后台下载（Android 专属能力）。
  ///
  /// @return 仅 Android 返回 true
  static bool get supportsSystemDownload => !kIsWeb && Platform.isAndroid;

  /// 通过系统 `DownloadManager` 创建后台下载任务。
  ///
  /// WHY: 系统下载器独立于应用进程，用户离开应用或进程被杀后下载依然继续，
  /// 且自带断点续传与通知栏进度。
  ///
  /// @param url APK 下载地址（GitHub Releases 的 302 重定向由系统下载器自动跟随）
  /// @return 系统下载任务 ID，用于后续查询进度与取消
  /// @throws Exception 平台调用失败或返回非法任务 ID 时抛出
  static Future<int> startSystemDownload(String url) async {
    final int? id = await _systemChannel.invokeMethod<int>(
      'enqueueApkDownload',
      <String, String>{'url': url},
    );
    if (id == null || id <= 0) {
      throw Exception('创建系统下载任务失败: downloadId=$id');
    }
    debugPrint('[Update] 系统下载任务已创建: $id');
    return id;
  }

  /// 查询系统下载任务的状态与进度。
  ///
  /// @param id [startSystemDownload] 返回的任务 ID
  /// @return 状态 Map：status（running/paused/pending/successful/failed）、
  ///         bytesSoFar、totalBytes、filePath（仅成功时非空）；任务不存在返回 null
  /// @throws Exception 平台调用失败时抛出（调用方可忽略单次失败）
  static Future<Map<String, dynamic>?> querySystemDownload(int id) async {
    final Map<dynamic, dynamic>? raw =
        await _systemChannel.invokeMethod<Map<dynamic, dynamic>>(
      'queryApkDownloadStatus',
      <String, int>{'downloadId': id},
    );
    return raw?.cast<String, dynamic>();
  }

  /// 取消系统下载任务并删除已下载内容。
  ///
  /// @param id [startSystemDownload] 返回的任务 ID
  /// @return true 表示任务存在且已移除
  /// @throws Exception 平台调用失败时抛出
  static Future<bool> cancelSystemDownload(int id) async {
    final bool? ok = await _systemChannel.invokeMethod<bool>(
      'cancelApkDownload',
      <String, int>{'downloadId': id},
    );
    return ok ?? false;
  }

  /// 流式下载 APK 到本地，并通过回调汇报进度（非系统下载器平台的兜底实现）。
  ///
  /// @param url APK 下载地址（GitHub Releases 的 302 重定向由 http 自动跟随）
  /// @param onProgress 进度回调：(已下载字节数, 总字节数)，总字节数未知时为 0
  /// @return 下载完成后的本地文件路径
  /// @throws Exception 网络错误、HTTP 非 200、用户取消或写文件失败时抛出
  static Future<String> downloadApk(
    String url,
    void Function(int received, int total) onProgress,
  ) async {
    _cancelRequested = false;
    final http.Client client = http.Client();
    _activeClient = client;
    IOSink? sink;
    File? file;
    try {
      final http.Request request = http.Request('GET', Uri.parse(url));
      // WHY: 30s 只约束建连；下载过程不设总超时（大文件慢网耗时长），停滞可由用户取消
      final http.StreamedResponse response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('服务器返回 HTTP ${response.statusCode}');
      }
      final int total = response.contentLength ?? 0;

      // WHY: getExternalStorageDirectory 为应用私有外部目录，Android 10+ 免存储权限
      final Directory dir = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      file = File('${dir.path}${Platform.pathSeparator}${ApkDownloadService.apkFileName}');
      sink = file.openWrite();

      int received = 0;
      // O(n)：按分块流式写入，内存占用为单个分块大小而非整个文件
      await for (final List<int> chunk in response.stream) {
        if (_cancelRequested) {
          throw Exception('下载已取消');
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      debugPrint('[Update] APK 下载完成: ${file.path}, $received 字节');
      return file.path;
    } catch (e) {
      // WHY: 失败/取消时删除半成品文件，避免残留占用空间或被误安装
      debugPrint('[Update] APK 下载中断: $e');
      if (file != null && await file.exists()) {
        await file.delete();
      }
      rethrow;
    } finally {
      await sink?.close();
      _activeClient = null;
      client.close();
    }
  }

  /// 取消正在进行的流式下载：置取消标记并断开连接。
  static void cancelDownload() {
    _cancelRequested = true;
    _activeClient?.close();
  }

  /// 调起系统安装器安装 APK。
  ///
  /// WHY: Android 8+ 安装未知来源应用由系统弹窗确认，无需运行时权限申请；
  /// open_filex 内部已配置 FileProvider，无需额外 manifest 声明。
  ///
  /// @param path APK 本地路径
  /// @return true 表示安装器成功调起；false 表示失败或被系统拒绝
  static Future<bool> installApk(String path) async {
    try {
      final OpenResult result = await OpenFilex.open(
        path,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done) {
        debugPrint('[Update] 调起安装器失败: ${result.type} ${result.message}');
      }
      return result.type == ResultType.done;
    } catch (e) {
      debugPrint('[Update] 调起安装器异常: $e');
      return false;
    }
  }
}
