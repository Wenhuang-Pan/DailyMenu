import 'dart:convert';

import '../models/dish.dart';
import '../models/meal_plan.dart';

/// 解析后的备份内容。
class MenuBackup {
  const MenuBackup({
    required this.dishes,
    required this.plan,
    required this.settings,
  });

  final List<Dish> dishes;
  final WeekPlan? plan;
  final Map<String, dynamic> settings;
}

/// 解析并校验备份 JSON。
///
/// WHY: 导入是系统边界，必须在校验完成后再落库；
/// 校验逻辑独立成纯函数，不依赖 Hive，便于单测覆盖各种坏数据。
MenuBackup parseBackup(String raw) {
  if (raw.trim().isEmpty) {
    throw const FormatException('备份内容为空');
  }

  dynamic decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw const FormatException('不是有效的 JSON，请确认复制完整');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('备份格式不正确：缺少顶层对象');
  }

  final dynamic dishesRaw = decoded['dishes'];
  if (dishesRaw is! List || dishesRaw.isEmpty) {
    throw const FormatException('备份里没有菜谱数据');
  }

  final List<Dish> dishes = <Dish>[];
  for (final dynamic item in dishesRaw) {
    if (item is! Map<String, dynamic>) {
      throw const FormatException('菜谱数据格式不正确');
    }
    final Dish dish = Dish.fromJson(item);
    if (dish.id.isEmpty || dish.name.isEmpty) {
      throw const FormatException('备份中存在缺少 id 或名称的菜谱');
    }
    dishes.add(dish);
  }

  WeekPlan? plan;
  final dynamic planRaw = decoded['plan'];
  if (planRaw is Map<String, dynamic>) {
    plan = WeekPlan.fromJson(planRaw);
  }

  final dynamic settingsRaw = decoded['settings'];
  final Map<String, dynamic> settings =
      settingsRaw is Map<String, dynamic> ? settingsRaw : <String, dynamic>{};

  return MenuBackup(dishes: dishes, plan: plan, settings: settings);
}
