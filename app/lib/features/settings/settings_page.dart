import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../data/backup/backup_codec.dart';
import '../../data/backup/menu_archive.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';
import '../update/update_dialog.dart';

/// 我的：家庭人数、忌口、外观、数据导出。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final AppPalette p = context.palette;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: <Widget>[
          Text('我的', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('家用设置，改完立即生效', style: TextStyle(fontSize: 12, color: p.sub)),
          const SectionHeader(title: '家庭人数'),
          AppCard(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('${state.servings} 人', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text)),
                      const SizedBox(height: 2),
                      Text('购物清单份量按此换算', style: TextStyle(fontSize: 11, color: p.sub)),
                    ],
                  ),
                ),
                _RoundButton(
                  icon: Icons.remove,
                  onTap: state.servings > 1 ? () => state.setServings(state.servings - 1) : null,
                ),
                const SizedBox(width: 8),
                _RoundButton(
                  icon: Icons.add,
                  onTap: state.servings < 8 ? () => state.setServings(state.servings + 1) : null,
                ),
              ],
            ),
          ),
          const SectionHeader(title: '家人口味'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('忌口与不吃的东西，自动排菜会避开',
                    style: TextStyle(fontSize: 11.5, color: p.sub)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final String keyword in state.dislikes)
                      InputChip(
                        label: Text(keyword, style: TextStyle(fontSize: 12, color: p.text)),
                        backgroundColor: p.chip,
                        side: BorderSide(color: p.border),
                        deleteIconColor: p.sub,
                        onDeleted: () => state.toggleDislike(keyword),
                      ),
                    ActionChip(
                      label: Text('添加', style: TextStyle(fontSize: 12, color: p.accent)),
                      backgroundColor: p.accentSoft,
                      side: BorderSide(color: p.accentSoft),
                      onPressed: () => _addDislike(context, state),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SectionHeader(title: '外观'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('日间为暖陶土，夜间为深焙夜', style: TextStyle(fontSize: 11.5, color: p.sub)),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    _ModeChip(
                      label: '跟随系统',
                      selected: state.themeMode == ThemeMode.system,
                      onTap: () => state.setThemeMode(ThemeMode.system),
                    ),
                    const SizedBox(width: 6),
                    _ModeChip(
                      label: '日间 A',
                      selected: state.themeMode == ThemeMode.light,
                      onTap: () => state.setThemeMode(ThemeMode.light),
                    ),
                    const SizedBox(width: 6),
                    _ModeChip(
                      label: '夜间 C',
                      selected: state.themeMode == ThemeMode.dark,
                      onTap: () => state.setThemeMode(ThemeMode.dark),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SectionHeader(title: '数据'),
          AppCard(
            child: Column(
              children: <Widget>[
                InkWell(
                  onTap: () => _confirmRestore(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.restore, size: 18, color: p.sub),
                        const SizedBox(width: 10),
                        Text('恢复默认菜谱', style: TextStyle(fontSize: 13, color: p.text)),
                        const Spacer(),
                        Icon(Icons.chevron_right, size: 18, color: p.sub),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: p.border),
                InkWell(
                  onTap: () => _exportBackup(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.archive_outlined, size: 18, color: p.sub),
                        const SizedBox(width: 10),
                        Text('导出备份（含图片 zip）', style: TextStyle(fontSize: 13, color: p.text)),
                        const Spacer(),
                        Icon(Icons.chevron_right, size: 18, color: p.sub),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: p.border),
                InkWell(
                  onTap: () => _copyExport(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.ios_share, size: 18, color: p.sub),
                        const SizedBox(width: 10),
                        Text('导出数据（JSON）', style: TextStyle(fontSize: 13, color: p.text)),
                        const Spacer(),
                        Icon(Icons.chevron_right, size: 18, color: p.sub),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: p.border),
                InkWell(
                  onTap: () => _importFromFile(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.unarchive_outlined, size: 18, color: p.sub),
                        const SizedBox(width: 10),
                        Text('从备份文件导入', style: TextStyle(fontSize: 13, color: p.text)),
                        const Spacer(),
                        Icon(Icons.chevron_right, size: 18, color: p.sub),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: p.border),
                InkWell(
                  onTap: () => _importData(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.file_download_outlined, size: 18, color: p.sub),
                        const SizedBox(width: 10),
                        Text('导入数据（JSON）', style: TextStyle(fontSize: 13, color: p.text)),
                        const Spacer(),
                        Icon(Icons.chevron_right, size: 18, color: p.sub),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: p.border),
                InkWell(
                  onTap: () => _checkUpdate(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.system_update_alt, size: 18, color: p.sub),
                        const SizedBox(width: 10),
                        Text('检查更新', style: TextStyle(fontSize: 13, color: p.text)),
                        const Spacer(),
                        Icon(Icons.chevron_right, size: 18, color: p.sub),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 1, color: p.border),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.info_outline, size: 18, color: p.sub),
                      const SizedBox(width: 10),
                      Text('版本', style: TextStyle(fontSize: 13, color: p.text)),
                      const Spacer(),
                      FutureBuilder<String>(
                        future: UpdateService.currentVersion(),
                        builder: (BuildContext context, AsyncSnapshot<String> snapshot) {
                          final String version = snapshot.data ?? '';
                          return Text(
                            version.isEmpty ? '—' : 'v$version',
                            style: TextStyle(fontSize: 12, color: p.sub),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addDislike(BuildContext context, AppState state) async {
    final TextEditingController controller = TextEditingController();
    final String? keyword = await showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('添加忌口', style: TextStyle(fontSize: 16)),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: '如：香菜、花生、辣'),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
            TextButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('添加'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (keyword != null && keyword.trim().isNotEmpty) {
      await state.toggleDislike(keyword);
    }
  }

  /// 恢复内置菜谱前明确告知会覆盖自定义数据。
  Future<void> _confirmRestore(BuildContext context, AppState state) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('恢复默认菜谱', style: TextStyle(fontSize: 16)),
        content: const Text(
          '将用内置的 16 道菜替换当前全部菜谱，自定义菜谱会丢失（建议先导出备份）。本周菜单里的自定义菜也会被移除。',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('恢复')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    await state.restoreSeedDishes();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已恢复内置菜谱')),
    );
  }

  /// 粘贴 JSON 备份并覆盖本机数据。
  ///
  /// WHY: 手机之间迁移只能靠复制文本，必须先明确告知覆盖风险再执行。
  Future<void> _importData(BuildContext context, AppState state) async {
    final TextEditingController controller = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('导入备份', style: TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              '粘贴之前导出的 JSON。导入会覆盖当前全部菜谱、菜单与设置。',
              style: TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 5,
              style: const TextStyle(fontSize: 12),
              decoration: const InputDecoration(hintText: '在此粘贴备份内容'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    try {
      await state.importData(controller.text);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入成功，数据已恢复')),
      );
    } on FormatException catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导入失败：${error.message}')),
      );
    }
  }

  /// 展示提示，先收起上一条，避免连续操作时提示堆叠不消失。
  void _snack(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 导出含图片的 zip 备份，并交给系统分享面板。
  ///
  /// WHY: 菜谱图片存在应用私有目录，用户无法直接取出，
  /// 只能打包成单个 zip 通过微信 / 网盘 / 文件管理器带走。
  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    _snack(messenger, '正在打包备份…');
    try {
      const MenuArchive archive = MenuArchive();
      final String path = await archive.exportZip(state.repository);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(path, mimeType: 'application/zip')],
          subject: '每日菜单备份',
          text: '每日菜单备份（含菜谱图片）',
        ),
      );
      _snack(messenger, '备份已生成，可保存到网盘或发给家人');
    } catch (error) {
      debugPrint('导出备份失败: $error');
      _snack(messenger, '导出备份失败：$error');
    }
  }

  /// 从备份文件（zip 或 json）导入数据。
  ///
  /// WHY: 换机迁移时用户手里只有一个备份文件，用系统文件选择器最直观；
  /// 导入会覆盖现有数据，必须先二次确认。
  Future<void> _importFromFile(BuildContext context, AppState state) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        dialogTitle: '选择备份文件',
        type: FileType.custom,
        allowedExtensions: <String>['zip', 'json'],
      );
    } catch (error) {
      debugPrint('选择备份文件失败: $error');
      _snack(messenger, '无法打开文件选择器：$error');
      return;
    }
    if (picked.isEmpty) {
      return;
    }
    final PlatformFile file = picked.first;
    final String? path = file.path;
    if (path == null) {
      _snack(messenger, '无法读取所选文件，请先下载到本机后重试');
      return;
    }
    if (!context.mounted) {
      return;
    }

    final bool isZip = path.toLowerCase().endsWith('.zip');
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('从备份文件导入', style: TextStyle(fontSize: 16)),
        content: Text(
          isZip
              ? '将用备份包里的菜谱、图片、菜单与设置覆盖当前全部数据，确定继续？'
              : '将用备份文件里的数据覆盖当前全部菜谱、菜单与设置（图片不随 JSON 迁移），确定继续？',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    _snack(messenger, '正在导入…');
    try {
      if (isZip) {
        const MenuArchive archive = MenuArchive();
        final MenuBackup backup = await archive.importZip(path, state.repository);
        await state.reloadAfterImport();
        _snack(messenger, '已导入 ${backup.dishes.length} 道菜谱（含图片）');
      } else {
        final String raw = utf8.decode(await file.readAsBytes(), allowMalformed: true);
        await state.importData(raw);
        _snack(messenger, '导入成功，数据已恢复');
      }
    } on FormatException catch (error) {
      _snack(messenger, '导入失败：${error.message}');
    } catch (error) {
      debugPrint('从备份文件导入失败: $error');
      _snack(messenger, '导入失败：文件已损坏或无法读取');
    }
  }

  /// 手动检查更新。
  ///
  /// WHY: 手动点击代表用户明确想看结果，因此不传 skippedVersion，
  /// 即使之前忽略过该版本也重新提示。
  Future<void> _checkUpdate(BuildContext context, AppState state) async {
    final UpdateInfo? info = await UpdateService.check();
    if (!context.mounted) {
      return;
    }
    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已是最新版本，或暂时无法连接网络')),
      );
      return;
    }
    final bool skip = await showUpdateDialog(
      context,
      info,
      proxyId: state.downloadProxyId,
      onProxySelected: state.setDownloadProxy,
    );
    if (skip) {
      await state.skipVersion(info.version);
    }
  }

  Future<void> _copyExport(BuildContext context, AppState state) async {
    await Clipboard.setData(ClipboardData(text: state.exportData()));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('数据 JSON 已复制到剪贴板')),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final bool enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: enabled ? p.primarySoft : p.chip,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Icon(icon, size: 18, color: enabled ? p.primary : p.sub),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? p.primary : p.chip,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? p.onPrimary : p.sub,
          ),
        ),
      ),
    );
  }
}
