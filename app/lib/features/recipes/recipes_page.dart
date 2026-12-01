import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/pinyin_search.dart';
import '../../core/utils/unit_utils.dart';
import '../../data/models/dish.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';
import '../cooking/cooking_page.dart';
import 'dish_edit_page.dart';

/// 菜谱页：搜索 + 分类筛选 + 详情。
class RecipesPage extends StatefulWidget {
  const RecipesPage({super.key});

  @override
  State<RecipesPage> createState() => _RecipesPageState();
}

class _RecipesPageState extends State<RecipesPage> {
  String _query = '';
  DishCategory? _category;
  int? _quickIndex;
  _SortMode _sort = _SortMode.normal;

  static final List<_QuickFilter> _quickFilters = <_QuickFilter>[
    _QuickFilter('15 分钟内', (Dish d) => d.minutes <= 15),
    _QuickFilter('清淡', (Dish d) => d.tags.contains('清淡')),
    _QuickFilter('下饭', (Dish d) => d.tags.contains('下饭')),
    _QuickFilter('孩子爱吃', (Dish d) => d.tags.contains('孩子爱吃')),
  ];

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final AppPalette p = context.palette;
    // WHY: 收藏需要读当前状态，无法放进静态常量，因此在 build 时前置拼接
    final List<_QuickFilter> quickFilters = <_QuickFilter>[
      _QuickFilter('收藏', (Dish d) => state.isFavorite(d.id)),
      ..._quickFilters,
    ];
    List<Dish> list = state.dishes.where((Dish dish) {
      final bool hitQuery = _query.isEmpty ||
          matchesPinyin(dish.name, _query) ||
          dish.ingredients.any((Ingredient i) => matchesPinyin(i.name, _query));
      final bool hitCategory = _category == null || dish.category == _category;
      final bool hitQuick = _quickIndex == null || quickFilters[_quickIndex!].test(dish);
      return hitQuery && hitCategory && hitQuick;
    }).toList();

    switch (_sort) {
      case _SortMode.time:
        list.sort((Dish a, Dish b) => a.minutes.compareTo(b.minutes));
      case _SortMode.kcal:
        list.sort((Dish a, Dish b) => a.kcal.compareTo(b.kcal));
      case _SortMode.recent:
        list = list.reversed.toList();
      case _SortMode.recentCooked:
        list.sort((Dish a, Dish b) {
          final DateTime? ta = state.cookedAt(a.id);
          final DateTime? tb = state.cookedAt(b.id);
          if (ta == null && tb == null) {
            return 0;
          }
          if (ta == null) {
            return 1;
          }
          if (tb == null) {
            return -1;
          }
          return tb.compareTo(ta);
        });
      case _SortMode.normal:
        break;
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(
              children: <Widget>[
                Text('菜谱', style: Theme.of(context).textTheme.headlineSmall),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _openEditor(context, null),
                  icon: Icon(Icons.add, size: 16, color: p.primary),
                  label: Text('新建', style: TextStyle(fontSize: 12.5, color: p.primary)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Text('共 ${state.dishes.length} 道家常菜',
                style: TextStyle(fontSize: 12, color: p.sub)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (String value) => setState(() => _query = value.trim()),
              style: TextStyle(fontSize: 13, color: p.text),
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜菜名、食材或拼音',
                hintStyle: TextStyle(fontSize: 13, color: p.sub),
                prefixIcon: Icon(Icons.search, size: 18, color: p.sub),
                filled: true,
                fillColor: p.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: p.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: p.primary),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: <Widget>[
                _FilterChip(
                  label: '全部',
                  selected: _category == null,
                  onTap: () => setState(() => _category = null),
                ),
                for (final DishCategory category in DishCategory.values)
                  _FilterChip(
                    label: category.label,
                    selected: _category == category,
                    onTap: () => setState(() => _category = category),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 10, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: <Widget>[
                        for (int i = 0; i < quickFilters.length; i++)
                          _FilterChip(
                            label: quickFilters[i].label,
                            selected: _quickIndex == i,
                            onTap: () => setState(
                              () => _quickIndex = _quickIndex == i ? null : i,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                PopupMenuButton<_SortMode>(
                  onSelected: (_SortMode value) => setState(() => _sort = value),
                  itemBuilder: (BuildContext context) => _SortMode.values
                      .map((_SortMode mode) => PopupMenuItem<_SortMode>(
                            value: mode,
                            child: Text(mode.label, style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(_sort.label, style: TextStyle(fontSize: 11, color: p.sub)),
                        Icon(Icons.arrow_drop_down, size: 16, color: p.sub),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const EmptyHint(text: '没有找到相关菜谱')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final Dish dish = list[index];
                      return AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        child: DishRow(
                          dish: dish,
                          favorite: state.isFavorite(dish.id),
                          onFavoriteToggle: () => state.toggleFavorite(dish.id),
                          onTap: () => _showDetail(context, dish),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showDetail(BuildContext context, Dish dish) {
    // WHY: 弹层内部也有名为 context 的 Builder 参数，先保存页面级 context 供编辑/删除跳转
    final BuildContext pageContext = context;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext context) {
        final AppPalette p = context.palette;
        final AppState state = context.read<AppState>();
        final bool blocked = state.isBlocked(dish);
        // WHY: 份量只在本次弹层内生效，不写回全局设置，因此用局部变量承载；
        // 由 StatefulBuilder 局部刷新，避免整页重建把弹层内容重置
        int servings = state.servings.clamp(kDishMinServings, kDishMaxServings);
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) => SafeArea(
          // WHY: 食材/步骤多的菜谱会超出屏幕，必须限制最大高度并允许滚动，
          // 否则 Column 溢出会把底部的「开始做」按钮挤掉
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.86,
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                _ServingsStepper(
                  servings: servings,
                  onChanged: (int value) => setSheetState(() => servings = value),
                ),
                const SizedBox(height: 14),
                if (dish.imagePath != null) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 176,
                      child: LocalDishPhoto(
                        path: dish.imagePath,
                        fallback: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: <Widget>[
                    DishThumb(dish: dish, size: 54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(dish.name, style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            '${dish.category.label} · ${dish.minutes} 分钟 · ${dish.difficulty} · 约 ${dish.kcal} kcal',
                            style: TextStyle(fontSize: 11.5, color: p.sub),
                          ),
                        ],
                      ),
                    ),
                    StatefulBuilder(
                      builder: (BuildContext _, StateSetter setSheetState) {
                        final bool fav = pageContext.read<AppState>().isFavorite(dish.id);
                        return IconButton(
                          onPressed: () async {
                            await pageContext.read<AppState>().toggleFavorite(dish.id);
                            setSheetState(() {});
                          },
                          tooltip: fav ? '取消收藏' : '收藏',
                          icon: Icon(
                            fav ? Icons.favorite : Icons.favorite_border,
                            size: 20,
                            color: fav ? p.primary : p.sub,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        _openEditor(pageContext, dish);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('编辑', style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(foregroundColor: p.sub),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        _confirmDelete(pageContext, dish);
                      },
                      icon: const Icon(Icons.delete_outline, size: 15),
                      label: const Text('删除', style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(foregroundColor: p.danger),
                    ),
                  ],
                ),
                if (blocked) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: p.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('含家人忌口成分，不会出现在自动排菜中',
                        style: TextStyle(fontSize: 11.5, color: p.danger)),
                  ),
                ],
                const SectionHeader(title: '食材'),
                AppCard(
                  child: Column(
                    children: <Widget>[
                      for (int i = 0; i < dish.ingredients.length; i++) ...<Widget>[
                        if (i > 0) Divider(height: 1, thickness: 1, color: p.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: <Widget>[
                              Text(dish.ingredients[i].name,
                                  style: TextStyle(fontSize: 13, color: p.text)),
                              const Spacer(),
                              Text(
                                '${formatIngredientAmount(scaleDishAmount(dish.ingredients[i].amount, servings))}${dish.ingredients[i].unit}',
                                style: TextStyle(fontSize: 12, color: p.sub),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (dish.ingredients.isNotEmpty) ...<Widget>[
                        Divider(height: 1, thickness: 1, color: p.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.info_outline, size: 12, color: p.sub),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '按 $servings 人份换算，基准 $kDishBaseServings 人份',
                                  style: TextStyle(fontSize: 11, color: p.sub),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (dish.steps.isNotEmpty) ...<Widget>[
                  const SectionHeader(title: '步骤'),
                  AppCard(
                    child: Column(
                      children: <Widget>[
                        for (int i = 0; i < dish.steps.length; i++) ...<Widget>[
                          if (i > 0) Divider(height: 1, thickness: 1, color: p.border),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.chip,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text('${i + 1}',
                                      style: TextStyle(fontSize: 11, color: p.sub)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        dish.steps[i].text,
                                        style: TextStyle(fontSize: 13, height: 1.6, color: p.text),
                                      ),
                                      if (dish.steps[i].minutes != null) ...<Widget>[
                                        const SizedBox(height: 4),
                                        Row(
                                          children: <Widget>[
                                            Icon(Icons.timer_outlined, size: 12, color: p.sub),
                                            const SizedBox(width: 3),
                                            Text('约 ${dish.steps[i].minutes} 分钟',
                                                style: TextStyle(fontSize: 11, color: p.sub)),
                                          ],
                                        ),
                                      ],
                                      if (dish.steps[i].imagePath != null) ...<Widget>[
                                        const SizedBox(height: 8),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: SizedBox(
                                            width: double.infinity,
                                            height: 140,
                                            child: LocalDishPhoto(
                                              path: dish.steps[i].imagePath,
                                              fallback: const SizedBox.shrink(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (dish.tags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: dish.tags.map((String tag) => TagChip(label: tag)).toList(),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: dish.steps.isEmpty
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            Navigator.of(pageContext).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CookingPage(
                                  dish: dish,
                                  onFinished: () =>
                                      pageContext.read<AppState>().markCooked(dish.id),
                                ),
                              ),
                            );
                          },
                    child: Text(dish.steps.isEmpty ? '还没有步骤，点「编辑」补充' : '开始做这道菜'),
                  ),
                ),
                  ],
                ),
              ),
            ),
          ),
        ));
      },
    );
  }

  /// 打开编辑器，original 为空表示新建。
  Future<void> _openEditor(BuildContext context, Dish? original) async {
    final Dish? result = await Navigator.of(context).push<Dish>(
      MaterialPageRoute<Dish>(builder: (_) => DishEditPage(original: original)),
    );
    if (result == null || !context.mounted) {
      return;
    }
    final AppState state = context.read<AppState>();
    if (original == null) {
      await state.addDish(result);
    } else {
      await state.updateDish(result);
    }
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(original == null ? '已添加「${result.name}」' : '已保存「${result.name}」')),
    );
  }

  /// 删除前确认，避免误触丢失自定义菜谱。
  Future<void> _confirmDelete(BuildContext context, Dish dish) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('删除菜谱', style: TextStyle(fontSize: 16)),
        content: Text(
          '确定删除「${dish.name}」？本周菜单中的这道菜也会一并移除。',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final AppState state = context.read<AppState>();
    await state.deleteDish(dish.id);
    if (!context.mounted) {
      return;
    }
    // WHY: 二次确认仍可能误删，给一次撤销机会；撤销只恢复菜谱本身，
    // 本周菜单中的位置需重新添加（删除确认弹窗已提前告知）
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已删除「${dish.name}」'),
        action: SnackBarAction(label: '撤销', onPressed: () => state.addDish(dish)),
      ),
    );
  }
}

/// 快捷筛选条件。
class _QuickFilter {
  const _QuickFilter(this.label, this.test);

  final String label;
  final bool Function(Dish dish) test;
}

/// 菜谱排序方式。
enum _SortMode {
  normal('默认'),
  time('耗时最短'),
  kcal('热量最低'),
  recent('最近添加'),
  recentCooked('最近做过');

  const _SortMode(this.label);

  final String label;
}

/// 数量格式化：整数不带小数点。
String formatIngredientAmount(double value) {
  return value == value.roundToDouble() ? value.round().toString() : value.toStringAsFixed(1);
}

/// 详情弹层顶部的份量步进器。
///
/// WHY: 份量只影响本次查看的用量展示，不写回家庭设置，所以由弹层自身持有状态。
class _ServingsStepper extends StatelessWidget {
  const _ServingsStepper({required this.servings, required this.onChanged});

  /// 当前份量（1-8 人份）
  final int servings;

  /// 份量变化回调，入参为夹紧到 1-8 后的新份量
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: <Widget>[
          Text('份量', style: TextStyle(fontSize: 12.5, color: p.sub)),
          const Spacer(),
          _StepButton(
            icon: Icons.remove,
            tooltip: '减少一份',
            enabled: servings > kDishMinServings,
            onTap: () =>
                onChanged((servings - 1).clamp(kDishMinServings, kDishMaxServings)),
          ),
          SizedBox(
            width: 64,
            child: Text(
              '$servings 人份',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
            ),
          ),
          _StepButton(
            icon: Icons.add,
            tooltip: '增加一份',
            enabled: servings < kDishMaxServings,
            onTap: () =>
                onChanged((servings + 1).clamp(kDishMinServings, kDishMaxServings)),
          ),
        ],
      ),
    );
  }
}

/// 步进器圆形按钮，禁用时不响应点击。
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  /// 按钮图标
  final IconData icon;

  /// 长按提示文案
  final String tooltip;

  /// 是否可用
  final bool enabled;

  /// 点击回调
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: enabled ? p.chip : p.chip.withValues(alpha: 0.4),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 16,
              color: enabled ? p.text : p.sub.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
      ),
    );
  }
}
