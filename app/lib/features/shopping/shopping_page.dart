import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/share_text.dart';
import '../../data/models/shopping_item.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';

/// 购物清单页：按本周菜单聚合食材，支持勾选与人数换算。
class ShoppingPage extends StatelessWidget {
  const ShoppingPage({super.key});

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

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final AppPalette p = context.palette;
    final List<ShoppingItem> items = state.shoppingItems;
    final int checked = state.checkedCount;
    final double progress = items.isEmpty ? 0 : checked / items.length;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('购物清单', style: Theme.of(context).textTheme.headlineSmall),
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
          if (items.isEmpty)
            const EmptyHint(text: '本周还没有菜单，先去「今日」或「本周」安排吧')
          else
            for (final ShoppingItem item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _ShoppingRow(item: item, onTap: () => state.toggleShopping(item.key)),
              ),
        ],
      ),
    );
  }
}

class _ShoppingRow extends StatelessWidget {
  const _ShoppingRow({required this.item, required this.onTap});

  final ShoppingItem item;
  final VoidCallback onTap;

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
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
