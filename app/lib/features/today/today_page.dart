import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/dish.dart';
import '../../data/models/meal_plan.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';
import '../cooking/cooking_page.dart';

/// 今日页：当天三餐 + 每周搭配概览。
class TodayPage extends StatelessWidget {
  const TodayPage({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final AppPalette p = context.palette;
    final DateTime today = DateTime.now();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '${monthDayLabel(today)} · ${weekdayLabel(today)} · 今日菜单',
                style: TextStyle(fontSize: 11.5, color: p.sub, letterSpacing: 0.3),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => onNavigate(1),
                style: TextButton.styleFrom(
                  foregroundColor: p.sub,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('本周 ›', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                const TextSpan(text: '今天，'),
                TextSpan(text: '吃点好的', style: TextStyle(color: p.primary)),
              ],
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 14),
          AiBanner(onTap: () => _showAdvice(context, state)),
          const SectionHeader(title: '今日三餐'),
          for (final MealType meal in MealType.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _MealCard(state: state, day: today, meal: meal),
            ),
          const SectionHeader(title: '本周搭配'),
          _WeekStatsCard(state: state),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => onNavigate(3),
            child: const Text('按本周菜单生成购物清单'),
          ),
        ],
      ),
    );
  }

  /// 本地规则生成的饮食建议。
  ///
  /// WHY: 本版本不接入 AI 排菜，仅用本周搭配统计给出可解释的建议，
  /// 避免在不具备真实模型能力时呈现"像 AI 其实不是"的结论。
  void _showAdvice(BuildContext context, AppState state) {
    final Map<DishCategory, int> stats = state.weekStats;
    final int meatCount = stats[DishCategory.meat] ?? 0;
    final int vegCount = stats[DishCategory.veg] ?? 0;
    final int soupCount = stats[DishCategory.soup] ?? 0;
    final int stapleCount = stats[DishCategory.staple] ?? 0;

    final List<String> tips = <String>[];
    if (state.fishDays == 0) {
      tips.add('本周还没安排鱼，建议加 1-2 次清蒸或炖煮的鱼类，补充优质蛋白。');
    }
    if (soupCount == 0) {
      tips.add('本周没有汤羹，可以加一道紫菜蛋花汤或冬瓜丸子汤，餐桌更完整。');
    }
    if (vegCount < meatCount) {
      tips.add('素菜 $vegCount 道、荤菜 $meatCount 道，建议每餐至少配一道绿叶菜。');
    }
    if (stapleCount > 14) {
      tips.add('主食已安排 $stapleCount 次，偏多，可把部分白米饭换成杂粮。');
    }
    if (state.dislikes.isNotEmpty) {
      tips.add('当前忌口：${state.dislikes.join('、')}，自动排菜已自动避开。');
    }
    if (tips.isEmpty) {
      tips.add('本周荤素、汤羹搭配比较均衡，继续保持。');
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext context) {
        final AppPalette p = context.palette;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('本周饮食建议', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                for (final String tip in tips)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          margin: const EdgeInsets.only(top: 5, right: 8),
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                        ),
                        Expanded(
                          child: Text(tip,
                              style: TextStyle(fontSize: 13, height: 1.6, color: p.text)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Text('以上为本地规则建议，AI 饮食建议将在后续版本接入。',
                    style: TextStyle(fontSize: 10.5, color: p.sub)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({required this.state, required this.day, required this.meal});

  final AppState state;
  final DateTime day;
  final MealType meal;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final List<Dish> dishes = state.dishesOf(day, meal);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(meal.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.text)),
              const Spacer(),
              Text(
                dishes.isEmpty ? '未安排' : '约 ${state.mealKcal(day, meal)} kcal',
                style: TextStyle(fontSize: 11, color: p.sub),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _showAddSheet(context, state, day, meal),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(999)),
                  child: Icon(Icons.add, size: 15, color: p.primary),
                ),
              ),
            ],
          ),
          if (dishes.isEmpty)
            const EmptyHint(text: '这一餐还没安排，去「本周」里生成吧')
          else
            for (int i = 0; i < dishes.length; i++) ...<Widget>[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.border),
              DishRow(
                dish: dishes[i],
                onSwap: state.isBlocked(dishes[i])
                    ? null
                    : () => state.swapDish(day, meal, dishes[i].id),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CookingPage(
                      dish: dishes[i],
                      onFinished: () => state.markCooked(dishes[i].id),
                    ),
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }

  /// 每餐手动加菜。
  void _showAddSheet(BuildContext context, AppState state, DateTime day, MealType meal) {
    final Set<String> existing = state.dishesOf(day, meal).map((Dish d) => d.id).toSet();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          builder: (BuildContext context, ScrollController controller) {
            final AppPalette p = context.palette;
            final List<Dish> candidates =
                state.dishes.where((Dish d) => !existing.contains(d.id)).toList();
            return ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: <Widget>[
                Text('加到${meal.label}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text('选一道菜加进这一餐', style: TextStyle(fontSize: 11.5, color: p.sub)),
                const SizedBox(height: 12),
                if (candidates.isEmpty)
                  const EmptyHint(text: '菜谱都已在餐次里，去「菜谱」新建几道吧')
                else
                  for (final Dish dish in candidates)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        child: DishRow(
                          dish: dish,
                          onTap: () async {
                            Navigator.of(sheetContext).pop();
                            await state.addDishToMeal(day, meal, dish.id);
                          },
                        ),
                      ),
                    ),
              ],
            );
          },
        );
      },
    );
  }
}

class _WeekStatsCard extends StatelessWidget {
  const _WeekStatsCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final Map<DishCategory, int> stats = state.weekStats;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('搭配统计', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.text)),
              const Spacer(),
              Text('估算 · 仅供参考', style: TextStyle(fontSize: 10, color: p.sub)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _StatPill(label: '荤菜', value: stats[DishCategory.meat] ?? 0),
              _StatPill(label: '素菜', value: stats[DishCategory.veg] ?? 0),
              _StatPill(label: '汤羹', value: stats[DishCategory.soup] ?? 0),
              _StatPill(label: '主食', value: stats[DishCategory.staple] ?? 0),
              _StatPill(label: '吃鱼天数', value: state.fishDays),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(label, style: TextStyle(fontSize: 11, color: p.sub)),
          const SizedBox(width: 4),
          Text('$value', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.text)),
        ],
      ),
    );
  }
}
