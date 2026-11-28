import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// 展示新版本信息，返回 true 表示用户选择「跳过此版本」。
///
/// [proxyId] 为当前选中的加速节点 id，[onProxySelected] 用于切换后立即持久化，
/// 下次更新与浏览器下载沿用同一节点（与记途一致）。
Future<bool> showUpdateDialog(
  BuildContext context,
  UpdateInfo info, {
  String? proxyId,
  Future<void> Function(String id)? onProxySelected,
}) async {
  final bool? skip = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => _UpdateDialog(
      info: info,
      initialProxy: proxyById(proxyId),
      onProxySelected: onProxySelected,
    ),
  );
  return skip ?? false;
}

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

class _UpdateDialogState extends State<_UpdateDialog> {
  late GithubProxy _proxy = widget.initialProxy;

  void _selectProxy(GithubProxy proxy) {
    if (proxy.id == _proxy.id) {
      return;
    }
    setState(() => _proxy = proxy);
    // WHY: 选完立刻存，下次检查更新默认还是这个节点；失败不影响本次下载
    widget.onProxySelected?.call(proxy.id);
  }

  Future<void> _update() async {
    final String url = applyDownloadProxy(widget.info.downloadUrl, proxy: _proxy);
    bool opened = await _openDownload(url);
    // WHY: 节点偶发超时/502 时自动退回 GitHub 直连，别让家人卡在下载页
    if (!opened && url != widget.info.downloadUrl) {
      opened = await _openDownload(widget.info.downloadUrl);
    }
    if (!mounted) {
      return;
    }
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开下载页面，请到 GitHub Releases 手动下载')),
      );
    }
    Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return AlertDialog(
      title: Text(
        '发现新版本 v${widget.info.version}',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('更新内容', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.text)),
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
                    fontWeight: _proxy.id == proxy.id ? FontWeight.w600 : FontWeight.w400,
                    color: _proxy.id == proxy.id ? p.primary : p.sub,
                  ),
                  side: BorderSide(color: _proxy.id == proxy.id ? p.primary : p.border),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('跳过此版本'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('稍后提醒'),
        ),
        FilledButton(
          onPressed: _update,
          child: const Text('立即更新'),
        ),
      ],
    );
  }
}

/// 用系统浏览器打开下载地址，成功返回 true。
///
/// WHY: 用外部浏览器而非内置 WebView，用户可直接下载 APK 交给系统安装器。
Future<bool> _openDownload(String url) async {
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
