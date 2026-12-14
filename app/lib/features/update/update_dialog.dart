import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/apk_download_service.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_state.dart';

/// 下载进度百分比（0.0 ~ 1.0）；总大小未知时返回 null。
///
/// WHY: Android DownloadManager 在服务器未返回 Content-Length 时 totalBytes 为 -1，
/// 此时界面必须改用不确定进度条，不能拿 0 做除数。
///
/// @param received 已下载字节数
/// @param total 总字节数，0 或负数视为未知
/// @return 0.0 ~ 1.0 的进度，或 null（未知总大小）
double? downloadProgress(int received, int total) {
  if (total <= 0) {
    return null;
  }
  final double value = received / total;
  return value.clamp(0.0, 1.0).toDouble();
}

/// 把字节数格式化为 KB / MB 文本。
///
/// @param bytes 字节数，0 或负数视为 0
/// @return 形如 `512.0 KB`、`8.4 MB` 的展示文本
String formatDownloadSize(int bytes) {
  if (bytes <= 0) {
    return '0 KB';
  }
  const int kb = 1024;
  const int mb = 1024 * 1024;
  if (bytes < mb) {
    final double value = bytes / kb;
    // WHY: 接近 1MB 时保留 1 位小数会显示成「1024.0 KB」，既越界又难读，故退为整数
    return value >= 1000 ? '${value.toStringAsFixed(0)} KB' : '${value.toStringAsFixed(1)} KB';
  }
  return '${(bytes / mb).toStringAsFixed(1)} MB';
}

/// 展示新版本信息，返回 true 表示用户选择「跳过此版本」。
///
/// [proxyId] 为当前选中的加速节点 id，[onProxySelected] 用于切换后立即持久化，
/// 下次更新与浏览器下载沿用同一节点。
///
/// WHY: Android 端在对话框内直接完成下载与安装（系统 DownloadManager + 系统安装器），
/// iOS/桌面/Web 无法安装 APK，仍降级为浏览器打开下载地址。
Future<bool> showUpdateDialog(
  BuildContext context,
  UpdateInfo info, {
  String? proxyId,
  Future<void> Function(String id)? onProxySelected,
}) async {
  final bool? skip = await showDialog<bool>(
    context: context,
    // WHY: 点击遮罩与返回键统一交给对话框内的 PopScope 判定——
    // 系统后台下载时允许关闭（下载在系统层继续），流式下载时禁止
    barrierDismissible: true,
    builder: (BuildContext dialogContext) => _UpdateDialog(
      info: info,
      initialProxy: proxyById(proxyId),
      onProxySelected: onProxySelected,
    ),
  );
  return skip ?? false;
}

/// 更新对话框的下载阶段。
enum _UpdatePhase { ready, downloading, done, failed }

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({
    required this.info,
    required this.initialProxy,
    this.onProxySelected,
  });

  final UpdateInfo info;
  final GithubProxy initialProxy;
  final Future<void> Function(String id)? onProxySelected;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

/// 带应用内下载的更新对话框。
///
/// 状态流转：ready（更新内容 + 节点选择）→ downloading（进度，可取消）
/// → done（自动调起安装器）/ failed（重试或改用浏览器）。
class _UpdateDialogState extends State<_UpdateDialog> with WidgetsBindingObserver {
  late GithubProxy _proxy = widget.initialProxy;
  _UpdatePhase _phase = _UpdatePhase.ready;
  int _received = 0;
  int _total = 0;
  String? _apkPath;
  bool _installFailed = false;
  String? _errorText;

  Timer? _pollTimer;
  int? _downloadId;
  AppState? _appState;

  /// 是否走系统后台下载（Android 专属，离开应用不中断）。
  bool get _backgroundDownload => ApkDownloadService.supportsSystemDownload;

  /// 当前平台能否在应用内直接安装 APK。
  bool get _canInstall => ApkDownloadService.canInstallInApp;

  @override
  void initState() {
    super.initState();
    _appState = _findAppState();
    if (_backgroundDownload) {
      WidgetsBinding.instance.addObserver(this);
      // WHY: 系统下载可能在对话框关闭期间就完成了，打开时先恢复现场，避免重复下载
      _restorePendingDownload();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    if (_backgroundDownload) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // WHY: 从后台切回前台时立即刷新一次，缩短 1 秒轮询带来的延迟感知
    final int? id = _downloadId;
    if (state == AppLifecycleState.resumed &&
        _phase == _UpdatePhase.downloading &&
        id != null) {
      _pollOnce(id);
    }
  }

  /// 取 AppState 用于下载任务持久化；独立场景（无 Provider）下返回 null。
  AppState? _findAppState() {
    try {
      return context.read<AppState>();
    } on ProviderNotFoundException catch (e) {
      // WHY: 缺少 Provider 时只放弃持久化，不能因为状态层缺失让更新功能直接崩
      debugPrint('[Update] 未找到 AppState，下载任务不做持久化: $e');
      return null;
    }
  }

  void _selectProxy(GithubProxy proxy) {
    if (proxy.id == _proxy.id) {
      return;
    }
    setState(() => _proxy = proxy);
    // WHY: 选完立刻存，下次检查更新默认还是这个节点；失败不影响本次下载
    widget.onProxySelected?.call(proxy.id);
  }

  /// 恢复上次未完成/已完成的系统下载任务。
  ///
  /// WHY: 任务 ID 与目标版本持久化在 settings 中，重开应用打开对话框时
  /// 直接续上进度或进入「待安装」，避免用户被迫重新下载整个 APK。
  Future<void> _restorePendingDownload() async {
    final AppState? state = _appState;
    final int? savedId = state?.updateDownloadId;
    final String? savedVersion = state?.updateDownloadVersion;
    if (state == null || savedId == null || savedVersion == null) {
      return;
    }
    if (savedVersion != widget.info.version) {
      // WHY: 目标版本已变化，旧任务与持久化记录一并清理，避免装错版本
      await ApkDownloadService.cancelSystemDownload(savedId);
      await state.clearPendingDownload();
      return;
    }
    final Map<String, dynamic>? status;
    try {
      status = await ApkDownloadService.querySystemDownload(savedId);
    } catch (e) {
      debugPrint('[Update] 恢复下载任务查询失败: $e');
      return;
    }
    if (!mounted || _phase != _UpdatePhase.ready) {
      return;
    }
    if (status == null) {
      // WHY: 任务已被系统或用户清除，持久化记录失去意义
      await state.clearPendingDownload();
      return;
    }
    // WHY: try 块内赋值的可空变量提升在闭包内失效，改用非空别名供闭包安全访问
    final Map<String, dynamic> data = status;
    switch (data['status'] as String?) {
      case 'successful':
        final String? path = data['filePath'] as String?;
        if (path == null) {
          await state.clearPendingDownload();
          return;
        }
        _downloadId = savedId;
        _apkPath = path;
        setState(() {
          _phase = _UpdatePhase.done;
          _received = (data['bytesSoFar'] as num?)?.toInt() ?? 0;
          _total = (data['totalBytes'] as num?)?.toInt() ?? 0;
        });
        await _launchInstaller();
      case 'failed':
        await state.clearPendingDownload();
      default:
        // WHY: running/paused/pending 均按下载中处理，恢复进度显示并继续轮询
        _downloadId = savedId;
        setState(() {
          _phase = _UpdatePhase.downloading;
          _received = (data['bytesSoFar'] as num?)?.toInt() ?? 0;
          _total = (data['totalBytes'] as num?)?.toInt() ?? 0;
        });
        _startPolling(savedId);
    }
  }

  /// 开始下载：Android 走系统下载器，其余平台退回前台流式下载。
  Future<void> _startDownload() async {
    setState(() {
      _phase = _UpdatePhase.downloading;
      _received = 0;
      _total = 0;
      _installFailed = false;
      _errorText = null;
    });
    if (_backgroundDownload) {
      await _startSystemDownload();
      return;
    }
    try {
      final String url = applyDownloadProxy(widget.info.downloadUrl, proxy: _proxy);
      final String path = await ApkDownloadService.downloadApk(
        url,
        (int received, int total) {
          if (!mounted) {
            return;
          }
          setState(() {
            _received = received;
            _total = total;
          });
        },
      );
      if (!mounted) {
        return;
      }
      _apkPath = path;
      setState(() => _phase = _UpdatePhase.done);
      await _launchInstaller();
    } catch (e) {
      debugPrint('[Update] 应用内下载失败: $e');
      if (!mounted) {
        return;
      }
      // WHY: 用户主动取消时阶段已被重置为 ready，不再覆盖成失败态
      if (_phase != _UpdatePhase.downloading) {
        return;
      }
      setState(() {
        _phase = _UpdatePhase.failed;
        _errorText = '$e';
      });
    }
  }

  /// Android：创建系统下载任务并持久化任务 ID。
  Future<void> _startSystemDownload() async {
    try {
      // WHY: 用当前选中节点转换 URL，国内直连 GitHub 通常只有几十 KB/s
      final String url = applyDownloadProxy(widget.info.downloadUrl, proxy: _proxy);
      final int id = await ApkDownloadService.startSystemDownload(url);
      if (!mounted) {
        return;
      }
      _downloadId = id;
      // WHY: 任务 ID 落盘，应用被杀后重开仍能恢复进度或进入待安装
      await _appState?.savePendingDownload(id, widget.info.version);
      if (!mounted) {
        return;
      }
      _startPolling(id);
    } catch (e) {
      debugPrint('[Update] 创建系统下载任务失败: $e');
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = _UpdatePhase.failed;
        _errorText = '$e';
      });
    }
  }

  /// 启动进度轮询（1 秒一次）。
  void _startPolling(int id) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) => _pollOnce(id));
  }

  /// 查询一次进度并推进状态机（轮询与回前台刷新共用）。
  Future<void> _pollOnce(int id) async {
    final Map<String, dynamic>? status;
    try {
      status = await ApkDownloadService.querySystemDownload(id);
    } catch (e) {
      // WHY: 单次查询失败不打断轮询，下个周期自动重试
      debugPrint('[Update] 查询下载进度失败: $e');
      return;
    }
    if (!mounted) {
      _pollTimer?.cancel();
      return;
    }
    if (status == null) {
      // WHY: 任务被系统或用户清除，转为失败态并清理持久化记录
      _pollTimer?.cancel();
      await _appState?.clearPendingDownload();
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = _UpdatePhase.failed;
        _errorText = '系统下载任务已不存在，请重试';
      });
      return;
    }
    // WHY: try 块内赋值的可空变量提升在闭包内失效，改用非空别名供闭包安全访问
    final Map<String, dynamic> data = status;
    switch (data['status'] as String?) {
      case 'successful':
        _pollTimer?.cancel();
        _apkPath = data['filePath'] as String?;
        setState(() {
          _phase = _UpdatePhase.done;
          _received = (data['bytesSoFar'] as num?)?.toInt() ?? _received;
          _total = (data['totalBytes'] as num?)?.toInt() ?? _total;
        });
        await _launchInstaller();
      case 'failed':
        _pollTimer?.cancel();
        await _appState?.clearPendingDownload();
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = _UpdatePhase.failed;
          _errorText = '系统下载失败，请检查网络或更换加速节点后重试';
        });
      default:
        setState(() {
          _received = (data['bytesSoFar'] as num?)?.toInt() ?? 0;
          _total = (data['totalBytes'] as num?)?.toInt() ?? 0;
        });
    }
  }

  /// 取消下载：系统任务连带记录一并清除，流式下载断开连接。
  Future<void> _cancelDownload() async {
    _pollTimer?.cancel();
    final int? id = _downloadId;
    _downloadId = null;
    setState(() {
      _phase = _UpdatePhase.ready;
      _received = 0;
      _total = 0;
      _errorText = null;
    });
    if (id != null && _backgroundDownload) {
      try {
        // WHY: 取消即移除系统任务，避免半成品 APK 残留在私有目录占用空间
        await ApkDownloadService.cancelSystemDownload(id);
      } catch (e) {
        debugPrint('[Update] 取消系统下载失败: $e');
      }
      await _appState?.clearPendingDownload();
      return;
    }
    ApkDownloadService.cancelDownload();
  }

  /// 调起系统安装器；失败时在 done 视图内联提示并允许重试。
  Future<void> _launchInstaller() async {
    final String? path = _apkPath;
    if (path == null) {
      return;
    }
    final bool ok = await ApkDownloadService.installApk(path);
    if (!mounted) {
      return;
    }
    setState(() => _installFailed = !ok);
    // WHY: 调起成功后清除记录，避免下次打开对话框重复进入「待安装」；
    // 失败则保留记录，用户可再次点击「重新安装」
    if (ok) {
      await _appState?.clearPendingDownload();
    }
  }

  /// 降级：用系统浏览器打开下载地址（优先当前加速节点）。
  Future<void> _downloadViaBrowser() async {
    final String url = applyDownloadProxy(widget.info.downloadUrl, proxy: _proxy);
    bool opened = await _openInBrowser(url);
    // WHY: 节点偶发超时/502 时自动退回 GitHub 直连，别让家人卡在下载页
    if (!opened && url != widget.info.downloadUrl) {
      opened = await _openInBrowser(widget.info.downloadUrl);
    }
    if (!mounted) {
      return;
    }
    if (!opened) {
      _showSnack('无法打开下载页面，请到 GitHub Releases 手动下载');
    }
    Navigator.pop(context, false);
  }

  Future<void> _onUpdatePressed() async {
    if (!_canInstall) {
      await _downloadViaBrowser();
      return;
    }
    await _startDownload();
  }

  void _skipVersion() {
    Navigator.pop(context, true);
  }

  void _showSnack(String message) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // WHY: 连续提示先收起上一条，避免 SnackBar 排队堆积长期不消失
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return PopScope(
      // WHY: 系统后台下载允许关闭对话框（下载在系统层继续）；
      // 流式下载绑定对话框生命周期，关闭即中断，必须拦截返回与遮罩点击
      canPop: _phase != _UpdatePhase.downloading || _backgroundDownload,
      child: AlertDialog(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          _title,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
        ),
        content: _buildContent(p),
        actions: _buildActions(),
      ),
    );
  }

  String get _title => switch (_phase) {
        _UpdatePhase.ready => '发现新版本 v${widget.info.version}',
        _UpdatePhase.downloading => '正在下载 v${widget.info.version}',
        _UpdatePhase.done => '下载完成',
        _UpdatePhase.failed => '下载失败',
      };

  Widget _buildContent(AppPalette p) => switch (_phase) {
        _UpdatePhase.ready => _buildReady(p),
        _UpdatePhase.downloading => _buildDownloading(p),
        _UpdatePhase.done => _buildDone(p),
        _UpdatePhase.failed => _buildFailed(p),
      };

  /// ready 阶段：更新内容（限高滚动）+ 加速节点选择。
  Widget _buildReady(AppPalette p) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('更新内容',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.text)),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          // WHY: Release 说明篇幅不可控，限高滚动避免弹窗超出屏幕导致按钮点不到
          constraints: const BoxConstraints(maxHeight: 140),
          decoration: BoxDecoration(
            color: p.chip,
            borderRadius: BorderRadius.circular(10),
          ),
          child: SingleChildScrollView(
            child: Text(
              widget.info.notes.isEmpty ? '包含若干体验改进与问题修复。' : widget.info.notes,
              style: TextStyle(fontSize: 12, height: 1.6, color: p.sub),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Icon(Icons.speed, size: 14, color: p.sub),
            const SizedBox(width: 4),
            Text('下载加速节点',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.text)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '选一个快的，不行就换',
                style: TextStyle(fontSize: 11, color: p.sub),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final GithubProxy proxy in downloadProxies)
              ChoiceChip(
                label: Text(proxy.name, style: const TextStyle(fontSize: 11)),
                selected: _proxy.id == proxy.id,
                onSelected: (_) => _selectProxy(proxy),
                selectedColor: p.primarySoft,
                checkmarkColor: p.primary,
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight:
                      _proxy.id == proxy.id ? FontWeight.w600 : FontWeight.w400,
                  color: _proxy.id == proxy.id ? p.primary : p.sub,
                ),
                side: BorderSide(color: _proxy.id == proxy.id ? p.primary : p.border),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ],
    );
  }

  /// downloading 阶段：进度条 + 百分比与大小。
  Widget _buildDownloading(AppPalette p) {
    final double? progress = downloadProgress(_received, _total);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: p.primarySoft,
            valueColor: AlwaysStoppedAnimation<Color>(p.primary),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          progress == null
              ? '已下载 ${formatDownloadSize(_received)}'
              : '${(progress * 100).toStringAsFixed(0)}% · '
                  '${formatDownloadSize(_received)} / ${formatDownloadSize(_total)}',
          style: TextStyle(fontSize: 12, color: p.sub),
        ),
        // WHY: 仅系统后台下载展示——提示用户可放心离开应用
        if (_backgroundDownload) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Icon(Icons.cloud_done_outlined, size: 13, color: p.sub),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '离开应用下载不中断，通知栏可查看进度',
                  style: TextStyle(fontSize: 11, color: p.sub),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// done 阶段：已自动调起安装器，失败时内联提示。
  Widget _buildDone(AppPalette p) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _installFailed ? '无法自动安装，请手动打开 APK' : '下载完成，正在调起安装器',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _installFailed ? p.warning : p.text,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _installFailed
              ? '可在文件管理器中找到下载的安装包手动安装，或点击下方「重新安装」重试。'
              : '按系统提示允许安装即可覆盖升级，本地数据自动保留。',
          style: TextStyle(fontSize: 12, height: 1.6, color: p.sub),
        ),
      ],
    );
  }

  /// failed 阶段：失败原因 + 重试/降级入口。
  Widget _buildFailed(AppPalette p) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '下载失败，请检查网络后重试，或改用浏览器下载。',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.danger),
        ),
        if (_errorText != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _errorText!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, height: 1.5, color: p.sub),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildActions() {
    switch (_phase) {
      case _UpdatePhase.ready:
        return <Widget>[
          TextButton(onPressed: _skipVersion, child: const Text('跳过此版本')),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('稍后提醒'),
          ),
          FilledButton(onPressed: _onUpdatePressed, child: const Text('立即更新')),
        ];
      case _UpdatePhase.downloading:
        return <Widget>[
          TextButton(onPressed: _cancelDownload, child: const Text('取消下载')),
        ];
      case _UpdatePhase.done:
        return <Widget>[
          if (_installFailed)
            TextButton(onPressed: _launchInstaller, child: const Text('重新安装')),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('完成'),
          ),
        ];
      case _UpdatePhase.failed:
        return <Widget>[
          TextButton(onPressed: _downloadViaBrowser, child: const Text('改用浏览器下载')),
          FilledButton(onPressed: _startDownload, child: const Text('重试')),
        ];
    }
  }
}

/// 用系统浏览器打开下载地址，成功返回 true。
///
/// WHY: 用外部浏览器而非内置 WebView，用户可直接下载 APK 交给系统安装器。
Future<bool> _openInBrowser(String url) async {
  try {
    return await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    // WHY: 部分机型没有可用浏览器或缺少 intent 处理，此时降级为提示文案
    return false;
  }
}
