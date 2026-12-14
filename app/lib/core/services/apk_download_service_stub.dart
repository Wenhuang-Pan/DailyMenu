/// APK 应用内下载服务的 Web / 无 `dart:io` 平台替身。
///
/// WHY: Web 与不支持 `dart:io` 的环境必须能编译通过（条件导入的兜底分支），
/// 这些平台无法安装 APK，因此统一声明为「不支持」，调用方据此降级为浏览器下载。
class ApkDownloadService {
  ApkDownloadService._();

  /// 当前平台能否在应用内直接安装 APK。
  ///
  /// @return 恒定 false（Web 无安装能力）
  static bool get canInstallInApp => false;

  /// 当前平台是否支持系统后台下载。
  ///
  /// @return 恒定 false（Web 无系统下载器）
  static bool get supportsSystemDownload => false;

  /// 创建系统下载任务。
  ///
  /// @param url APK 下载地址，本平台不支持该能力
  /// @return 不会返回；始终抛出 [UnsupportedError]
  /// @throws UnsupportedError Web 端无系统下载器
  static Future<int> startSystemDownload(String url) async {
    throw UnsupportedError('当前平台不支持系统下载: $url');
  }

  /// 查询系统下载任务状态。
  ///
  /// @param id 系统下载任务 ID
  /// @return 恒定 null（无此能力）
  static Future<Map<String, dynamic>?> querySystemDownload(int id) async {
    return null;
  }

  /// 取消系统下载任务。
  ///
  /// @param id 系统下载任务 ID
  /// @return 恒定 false（无此能力）
  static Future<bool> cancelSystemDownload(int id) async {
    return false;
  }

  /// 流式下载 APK。
  ///
  /// @param url APK 下载地址
  /// @param onProgress 进度回调，本平台不会回调
  /// @return 不会返回；始终抛出 [UnsupportedError]
  /// @throws UnsupportedError Web 端不支持应用内下载
  static Future<String> downloadApk(
    String url,
    void Function(int received, int total) onProgress,
  ) async {
    throw UnsupportedError('当前平台不支持应用内下载: $url');
  }

  /// 取消流式下载，本平台空实现。
  static void cancelDownload() {}

  /// 调起系统安装器。
  ///
  /// @param path APK 本地路径
  /// @return 恒定 false（Web 端无法安装 APK）
  static Future<bool> installApk(String path) async {
    return false;
  }
}
