import '../../data/models/dish.dart';
import '../../data/models/meal_plan.dart';
import '../../data/models/shopping_item.dart';
import '../../state/app_state.dart';
import 'date_utils.dart';

/// 生成本周菜单的可分享纯文本。
///
/// WHY: 家庭场景最常见的动作是"把菜单发给家人"，纯文本在微信里最稳，
/// 不依赖图片渲染，也能被搜索和复制。
String buildWeekMenuText(AppState state) {
  final DateTime monday = state.plan.startDate;
  final StringBuffer buffer = StringBuffer()
    ..writeln('【本周菜单】')
    ..writeln(
      '${monthDayLabel(monday)} - ${monthDayLabel(monday.add(const Duration(days: 6)))}',
    );

  for (int i = 0; i < 7; i++) {
    final DateTime day = monday.add(Duration(days: i));
    final List<String> lines = <String>[];
    for (final MealType meal in MealType.values) {
      final List<Dish> dishes = state.dishesOf(day, meal);
      if (dishes.isEmpty) {
        continue;
      }
      lines.add('${meal.label}：${dishes.map((Dish d) => d.name).join('、')}');
    }
    buffer
      ..writeln()
      ..writeln('${weekdayLabel(day)} ${monthDayLabel(day)}');
    if (lines.isEmpty) {
      buffer.writeln('（未安排）');
    } else {
      for (final String line in lines) {
        buffer.writeln(line);
      }
    }
  }

  buffer
    ..writeln()
    ..write('—— 每日菜单');
  return buffer.toString();
}

/// 生成购物清单的可分享纯文本，已买项目保留勾选标记。
String buildShoppingText(AppState state) {
  final List<ShoppingItem> items = state.shoppingItems;
  final StringBuffer buffer = StringBuffer()
    ..writeln('【买菜清单】${state.servings} 人份 · 共 ${items.length} 项')
    ..writeln();

  if (items.isEmpty) {
    buffer.writeln('本周还没有安排菜品');
  } else {
    for (final ShoppingItem item in items) {
      buffer.writeln('${item.checked ? '☑' : '☐'} ${item.name}  ${item.amountLabel}');
    }
  }

  buffer
    ..writeln()
    ..write('—— 每日菜单');
  return buffer.toString();
}
