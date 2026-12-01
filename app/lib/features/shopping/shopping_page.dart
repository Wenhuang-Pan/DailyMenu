import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/shopping_categories.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/share_text.dart';
import '../../data/models/shopping_item.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';

/// 购物清单页：按本周菜单聚合食材，支持分类分组、手动添加、勾选与人数换算。
class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key});

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  /// 「已买」折叠区是否展开，默认收起，避免已买完的条目占满屏幕。
  bool _checkedExpanded = false;

  /// 通过系统分享面板发送购物清单文本。
  Future<void> _share(BuildContext context, AppState state) async {
    try {
      await SharePlus.instance.share(ShareParams(text: buildShoppingText(state)));
    } catch (e) {
      // WHY: 部分浏览器不支持 Web Share API，需给出明确提示而不是毫无反应
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('分享不可用，可手动截图清单')),
      );
    }
  }

  /// 弹出「添加物品」对话框，确认后写入手动清单项。
  Future<void> _addItem(BuildContext context, AppState state) async {
    final _ManualItemDraft? draft = await showDialog<_ManualItemDraft>(
      context: context,
      builder: (BuildContext _) => const _AddShoppingDialog(),
    );
    if (draft == null || !context.mounted) {
      return;
    }
    await state.addManualShopping(draft.name, draft.amount, draft.unit);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已添加「${draft.name}」')));
  }

  /// 二次确认后删除手动添加的清单项。
  ///
  /// WHY: 删除不可撤销，按项目规范所有删除动作都要二次确认。
  Future<void> _removeItem(BuildContext context, AppState state, ShoppingItem item) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final AppPalette p = dialogContext.palette;
        return AlertDialog(
          backgroundColor: p.surface,
          title: Text('删除物品', style: TextStyle(fontSize: 16, color: p.text)),
          content: Text(
            '确定从清单删除「${item.name}」？',
            style: TextStyle(fontSize: 13, color: p.sub),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text('取消', style: TextStyle(fontSize: 13, color: p.sub)),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text('删除', style: TextStyle(fontSize: 13, color: p.danger)),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    await state.removeManualShopping(item.name);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已删除「${item.name}」')));
  }

  /// 构建一条清单行，手动添加的条目额外带删除按钮。
  Widget _buildRow(AppState state, ShoppingItem item, Set<String> manualNames) {
    final bool manual = manualNames.contains(item.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: _ShoppingRow(
        item: item,
        onTap: () => state.toggleShopping(item.key),
        onDelete: manual ? () => _removeItem(context, state, item) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final AppPalette p = context.palette;
    final List<ShoppingItem> items = state.shoppingItems;
    final Set<String> manualNames = state.manualShoppingNames;
    final int checked = state.checkedCount;
    final double progress = items.isEmpty ? 0 : checked / items.length;

    final List<ShoppingItem> openItems =
        items.where((ShoppingItem e) => !e.checked).toList(growable: false);
    final List<ShoppingItem> doneItems =
        items.where((ShoppingItem e) => e.checked).toList(growable: false);

    // WHY: 分组按枚举声明顺序（蔬菜 → 肉禽 → 水产 → …）走，符合菜市场动线；
    // 组内沿用 shoppingItems 的名称排序，保证每次进入顺序稳定。
    final Map<ShoppingCategory, List<ShoppingItem>> groups =
        <ShoppingCategory, List<ShoppingItem>>{};
    for (final ShoppingItem item in openItems) {
      groups.putIfAbsent(categorizeShopping(item.name), () => <ShoppingItem>[]).add(item);
    }

    final List<Widget> children = <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text('购物清单', style: Theme.of(context).textTheme.headlineSmall),
          ),
          IconButton(
            onPressed: () => _addItem(context, state),
            tooltip: '添加物品',
            icon: Icon(Icons.add, size: 22, color: p.sub),
          ),
          IconButton(
            onPressed: () => _share(context, state),
            tooltip: '分享清单',
            icon: Icon(Icons.ios_share, size: 20, color: p.sub),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        '按本周菜单聚合 · ${state.servings} 人份',
        style: TextStyle(fontSize: 12, color: p.sub),
      ),
      const SizedBox(height: 14),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text('共 ${items.length} 项',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
                const SizedBox(width: 8),
                Text('已买 $checked',
                    style: TextStyle(fontSize: 12, color: p.sub)),
                const Spacer(),
                if (checked > 0)
                  TextButton(
                    onPressed: state.clearChecked,
                    style: TextButton.styleFrom(
                      foregroundColor: p.sub,
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('清空已买', style: TextStyle(fontSize: 11.5)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: p.chip,
                valueColor: AlwaysStoppedAnimation<Color>(p.primary),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
    ];

    if (items.isEmpty) {
      children.add(const EmptyHint(text: '本周还没有菜单，先去「今日」或「本周」安排吧'));
    } else {
      for (final ShoppingCategory category in ShoppingCategory.values) {
        final List<ShoppingItem> group = groups[category] ?? const <ShoppingItem>[];
        if (group.isEmpty) {
          continue;
        }
        children.add(
          SectionHeader(
            title: category.label,
            trailing: Text(
              '${group.length} 项',
              style: TextStyle(fontSize: 11.5, color: p.sub),
            ),
          ),
        );
        for (final ShoppingItem item in group) {
          children.add(_buildRow(state, item, manualNames));
        }
      }

      // 已买折叠区：默认收起，勾完的条目从主列表移到这里，主列表始终保持「还没买」的清爽感
      if (doneItems.isNotEmpty) {
        children
          ..add(const SizedBox(height: 6))
          ..add(
            InkWell(
              onTap: () => setState(() => _checkedExpanded = !_checkedExpanded),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _checkedExpanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                      size: 18,
                      color: p.sub,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '已买（${doneItems.length}）',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.sub,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        if (_checkedExpanded) {
          for (final ShoppingItem item in doneItems) {
            children.add(_buildRow(state, item, manualNames));
          }
        }
      }
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: children,
      ),
    );
  }
}

/// 「添加物品」对话框提交的草稿数据。
@immutable
class _ManualItemDraft {
  const _ManualItemDraft({
    required this.name,
    required this.amount,
    required this.unit,
  });

  final String name;
  final double amount;
  final String unit;
}

/// 添加手动购物项的输入对话框：名称 / 数量 / 单位。
class _AddShoppingDialog extends StatefulWidget {
  const _AddShoppingDialog();

  @override
  State<_AddShoppingDialog> createState() => _AddShoppingDialogState();
}

class _AddShoppingDialogState extends State<_AddShoppingDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController(text: '1');
  final TextEditingController _unitController = TextEditingController(text: '份');
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  /// 校验输入，通过后把草稿回传给调用方。
  ///
  /// WHY: 名称空、数量非数字或非正、单位空都会让后续聚合失真，必须在这里拦住。
  void _submit() {
    final String name = _nameController.text.trim();
    final double? amount = double.tryParse(_amountController.text.trim());
    final String unit = _unitController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请填写物品名称');
      return;
    }
    if (amount == null || amount.isNaN || amount <= 0) {
      setState(() => _error = '数量需为大于 0 的数字');
      return;
    }
    if (unit.isEmpty) {
      setState(() => _error = '请填写单位，如「包」「份」');
      return;
    }
    Navigator.of(context).pop(_ManualItemDraft(name: name, amount: amount, unit: unit));
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: p.border),
    );
    return AlertDialog(
      backgroundColor: p.surface,
      title: Text('添加物品', style: TextStyle(fontSize: 16, color: p.text)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _nameController,
            autofocus: true,
            style: TextStyle(fontSize: 13.5, color: p.text),
            decoration: InputDecoration(
              labelText: '名称',
              hintText: '如：纸巾',
              isDense: true,
              labelStyle: TextStyle(fontSize: 12.5, color: p.sub),
              hintStyle: TextStyle(fontSize: 12.5, color: p.sub),
              enabledBorder: border,
              focusedBorder: border,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(fontSize: 13.5, color: p.text),
                  decoration: InputDecoration(
                    labelText: '数量',
                    isDense: true,
                    labelStyle: TextStyle(fontSize: 12.5, color: p.sub),
                    hintStyle: TextStyle(fontSize: 12.5, color: p.sub),
                    enabledBorder: border,
                    focusedBorder: border,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _unitController,
                  style: TextStyle(fontSize: 13.5, color: p.text),
                  decoration: InputDecoration(
                    labelText: '单位',
                    hintText: '包 / 份 / 个',
                    isDense: true,
                    labelStyle: TextStyle(fontSize: 12.5, color: p.sub),
                    hintStyle: TextStyle(fontSize: 12.5, color: p.sub),
                    enabledBorder: border,
                    focusedBorder: border,
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(fontSize: 11.5, color: p.danger)),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('取消', style: TextStyle(fontSize: 13, color: p.sub)),
        ),
        TextButton(
          onPressed: _submit,
          child: Text('添加', style: TextStyle(fontSize: 13, color: p.primary)),
        ),
      ],
    );
  }
}

class _ShoppingRow extends StatelessWidget {
  const _ShoppingRow({required this.item, required this.onTap, this.onDelete});

  final ShoppingItem item;
  final VoidCallback onTap;

  /// 手动添加的条目才提供删除入口，来自菜谱的条目删不掉（由菜单决定）。
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            Checkbox(
              value: item.checked,
              onChanged: (_) => onTap(),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Text(
                item.name,
                style: TextStyle(
                  fontSize: 13,
                  color: item.checked ? p.sub : p.text,
                  decoration: item.checked ? TextDecoration.lineThrough : TextDecoration.none,
                  decorationColor: p.sub,
                ),
              ),
            ),
            Text(
              item.amountLabel,
              style: TextStyle(
                fontSize: 12,
                color: item.checked ? p.sub : p.text,
                decoration: item.checked ? TextDecoration.lineThrough : TextDecoration.none,
              ),
            ),
            if (onDelete != null)
              InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.close, size: 15, color: p.sub),
                ),
              ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
