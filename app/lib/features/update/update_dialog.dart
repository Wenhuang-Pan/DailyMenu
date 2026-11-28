import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// 新版本弹窗里用户的选择。
enum _UpdateChoice { later, skipVersion, update }

/// 展示新版本信息。
///
/// 返回 true 表示用户选择「忽略此版本」，调用方应把该版本号持久化，
/// 之后静默检查不再打扰。
Future<bool> showUpdateDialog(BuildContext context, UpdateInfo info) async {
  final _UpdateChoice? choice = await showDialog<_UpdateChoice>(
    context: context,
    builder: (BuildContext dialogContext) {
      final AppPalette p = dialogContext.palette;
      return AlertDialog(
        title: Text(
          '发现新版本 v${info.version}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: ConstrainedBox(
          // WHY: Release 说明篇幅不可控，限高滚动避免弹窗超出屏幕导致按钮点不到
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(
            child: Text(
              info.notes.isEmpty ? '包含若干体验改进与问题修复。' : info.notes,
              style: TextStyle(fontSize: 12.5, height: 1.6, color: p.sub),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, _UpdateChoice.later),
            child: const Text('稍后'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, _UpdateChoice.skipVersion),
            child: const Text('忽略此版本'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, _UpdateChoice.update),
            child: const Text('立即更新'),
          ),
        ],
      );
    },
  );

  if (choice == _UpdateChoice.update) {
    final bool opened = await _openDownload(info.downloadUrl);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开下载页面，请到 GitHub Releases 手动下载')),
      );
    }
    return false;
  }
  return choice == _UpdateChoice.skipVersion;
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
