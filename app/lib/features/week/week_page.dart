import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/share_text.dart';
import '../../data/models/dish.dart';
import '../../data/models/meal_plan.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';

/// 周计划页：一屏看完整周，点某天可展开换菜。
class WeekPage extends StatelessWidget {
  const WeekPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final AppPalette p = context.palette;
    final DateTime monday = state.plan.startDate;
    final DateTime today = DateTime.now();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('本周菜单', style: Theme.of(context).textTheme.headlineSmall),
              ),
              IconButton(
                onPressed: () => _share(context, state),
                tooltip: '分享菜单',
                icon: Icon(Icons.ios_share, size: 20, color: p.sub),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${monthDayLabel(monday)} - ${monthDayLabel(monday.add(const Duration(days: 6)))} · 共 7 天',
            style: TextStyle(fontSize: 12, color: p.sub),
          ),
          const SizedBox(height: 14),
          FilledButton.tonal(
            onPressed: () => _regenerate(context, state),
            style: FilledButton.styleFrom(
              backgroundColor: p.accentSoft,
              foregroundColor: p.accent,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            child: const Text('重新生成本周菜单'),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < 7; i++)
            Builder(
              builder: (BuildContext context) {
                final DateTime day = monday.add(Duration(days: i));
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _DayCard(
                    day: day,
                    state: state,
                    isToday: isSameDay(day, today),
                    onTap: () => _showDaySheet(context, state, day),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  /// 通过系统分享面板发送本周菜单文本。
  Future<void> _share(BuildContext context, AppState state) async {
    try {
      await SharePlus.instance.share(ShareParams(text: buildWeekMenuText(state)));
    } catch (e) {
      // WHY: Web 端部分浏览器不支持 Web Share API，失败时提示而非静默无反应
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('分享不可用，可改用导出 JSON 备份')),
      );
    }
  }

  Future<void> _regenerate(BuildContext context, AppState state) async {
    await state.regenerateWeek();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('本周菜单已重新生成')),
    );
  }

  void _showDaySheet(BuildContext context, AppState state, DateTime day) {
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
          initialChildSize: 0.62,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (BuildContext context, ScrollController controller) {
            return Consumer<AppState>(
              builder: (BuildContext context, AppState state, Widget? child) {
                final AppPalette p = context.palette;
                return ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          '${weekdayLabel(day)} · ${monthDayLabel(day)}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Spacer(),
                        Text('约 ${_dayKcal(state, day)} kcal',
                            style: TextStyle(fontSize: 11, color: p.sub)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final MealType meal in MealType.values) ...<Widget>[
                      SectionHeader(title: meal.label),
                      AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        child: Column(
                          children: <Widget>[
                            for (int i = 0; i < state.dishesOf(day, meal).length; i++) ...<Widget>[
                              if (i > 0) Divider(height: 1, thickness: 1, color: p.border),
                              DishRow(
                                dish: state.dishesOf(day, meal)[i],
                                onSwap: () => state.swapDish(day, meal, state.dishesOf(day, meal)[i].id),
                              ),
                            ],
                            if (state.dishesOf(day, meal).isEmpty)
                              const EmptyHint(text: '这一餐还没安排'),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  int _dayKcal(AppState state, DateTime day) {
    return MealType.values.fold(0, (int sum, MealType meal) => sum + state.mealKcal(day, meal));
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.state,
    required this.isToday,
    required this.onTap,
  });

  final DateTime day;
  final AppState state;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border.all(color: isToday ? p.primary : p.border, width: isToday ? 1.4 : 1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 52,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    weekdayLabel(day),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isToday ? p.primary : p.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text('${day.month}/${day.day}', style: TextStyle(fontSize: 10.5, color: p.sub)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final MealType meal in MealType.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: 34,
                            child: Text(meal.label.substring(0, 1),
                                style: TextStyle(fontSize: 11, color: p.sub)),
                          ),
                          Expanded(
                            child: Text(
                              _summarize(meal),
                              style: TextStyle(fontSize: 12.5, height: 1.5, color: p.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: p.sub),
          ],
        ),
      ),
    );
  }

  String _summarize(MealType meal) {
    final List<Dish> dishes = state.dishesOf(day, meal);
    if (dishes.isEmpty) {
      return '未安排';
    }
    return dishes.map((Dish d) => d.name).join(' · ');
  }
}
