import 'package:flutter/foundation.dart';

/// 餐次。
enum MealType {
  breakfast('早餐'),
  lunch('午餐'),
  dinner('晚餐');

  const MealType(this.label);

  final String label;
}

/// 一天的安排：每个餐次对应若干菜品 id。
@immutable
class DayPlan {
  DayPlan({Map<MealType, List<String>>? meals})
      : meals = meals ??
            <MealType, List<String>>{
              for (final MealType m in MealType.values) m: <String>[],
            };

  final Map<MealType, List<String>> meals;

  List<String> of(MealType type) => meals[type] ?? const <String>[];

  DayPlan copyWith(Map<MealType, List<String>> next) => DayPlan(meals: next);

  factory DayPlan.fromJson(Map<String, dynamic> json) {
    return DayPlan(
      meals: <MealType, List<String>>{
        for (final MealType m in MealType.values)
          m: (json[m.name] as List<dynamic>? ?? const <dynamic>[]).cast<String>(),
      },
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        for (final MealType m in MealType.values) m.name: of(m),
      };
}

/// 一周计划：以周一为起点，按日期字符串索引。
@immutable
class WeekPlan {
  WeekPlan({required this.startDate, Map<String, DayPlan>? days})
      : days = days ?? <String, DayPlan>{};

  final DateTime startDate;
  final Map<String, DayPlan> days;

  factory WeekPlan.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> rawDays = (json['days'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    return WeekPlan(
      startDate: DateTime.parse(json['startDate'] as String),
      days: rawDays.map<String, DayPlan>(
        (String key, dynamic value) => MapEntry<String, DayPlan>(key, DayPlan.fromJson(value as Map<String, dynamic>)),
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'startDate': startDate.toIso8601String(),
        'days': days.map<String, dynamic>((String key, DayPlan value) => MapEntry<String, dynamic>(key, value.toJson())),
      };
}
