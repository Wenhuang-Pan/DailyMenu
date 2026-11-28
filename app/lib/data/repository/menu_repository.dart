import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import '../backup/backup_codec.dart';
import '../models/dish.dart';
import '../models/meal_plan.dart';
import '../seed/seed_dishes.dart';

/// 本地持久化。
///
/// WHY: 家庭场景无账号、无后端，全部数据落在本机 Hive 中；
/// 统一用 JSON 字符串存储，避免为每个模型写 TypeAdapter，模型改字段时也不会读崩旧数据。
class MenuRepository {
  static const String _boxName = 'daily_menu';
  static const String _dishesKey = 'dishes';
  static const String _planKey = 'plan';
  static const String _settingsKey = 'settings';

  late Box<String> _box;

  Future<void> init() async {
    await Hive.initFlutter();
    _box = await Hive.openBox<String>(_boxName);
  }

  List<Dish> loadDishes() {
    final String? raw = _box.get(_dishesKey);
    if (raw == null || raw.isEmpty) {
      return List<Dish>.of(seedDishes);
    }
    final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((dynamic e) => Dish.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> saveDishes(List<Dish> dishes) async {
    await _box.put(_dishesKey, jsonEncode(dishes.map((Dish e) => e.toJson()).toList()));
  }

  WeekPlan? loadPlan() {
    final String? raw = _box.get(_planKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return WeekPlan.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> savePlan(WeekPlan plan) async {
    await _box.put(_planKey, jsonEncode(plan.toJson()));
  }

  Map<String, dynamic> loadSettings() {
    final String? raw = _box.get(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return <String, dynamic>{};
    }
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> saveSettings(Map<String, dynamic> settings) async {
    await _box.put(_settingsKey, jsonEncode(settings));
  }

  /// 导出全部数据，用于备份或迁移到另一台手机。
  String exportJson() {
    // WHY: 导入时若备份没有计划，会写入空串；导出必须容忍空值
    final String rawPlan = _box.get(_planKey) ?? '';
    return jsonEncode(<String, dynamic>{
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'dishes': jsonDecode(_box.get(_dishesKey) ?? '[]'),
      'plan': rawPlan.isEmpty ? null : jsonDecode(rawPlan),
      'settings': loadSettings(),
    });
  }

  /// 导入备份，覆盖本机全部数据。
  ///
  /// 先由 [parseBackup] 完整校验，再一次性写入，避免半损坏状态。
  Future<void> importJson(String raw) async {
    final MenuBackup backup = parseBackup(raw);

    await _box.put(
      _dishesKey,
      jsonEncode(backup.dishes.map((Dish e) => e.toJson()).toList()),
    );
    // WHY: 没有计划时写入空串，loadPlan 会返回 null 并触发重新排菜
    await _box.put(
      _planKey,
      backup.plan == null ? '' : jsonEncode(backup.plan!.toJson()),
    );
    await _box.put(_settingsKey, jsonEncode(backup.settings));
  }
}
