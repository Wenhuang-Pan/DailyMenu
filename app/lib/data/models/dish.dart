import 'package:flutter/foundation.dart';

/// 菜品分类。label 用于界面展示，name 用于持久化。
enum DishCategory {
  meat('荤菜'),
  veg('素菜'),
  soup('汤羹'),
  staple('主食'),
  other('其他');

  const DishCategory(this.label);

  final String label;

  static DishCategory fromKey(String? key) {
    return values.firstWhere((DishCategory e) => e.name == key, orElse: () => DishCategory.other);
  }
}

/// 食材：名称 + 数量 + 单位。
@immutable
class Ingredient {
  const Ingredient({required this.name, required this.amount, required this.unit});

  final String name;
  final double amount;
  final String unit;

  factory Ingredient.fromJson(Map<String, dynamic> json) {
    return Ingredient(
      name: json['name'] as String,
      amount: (json['amount'] as num).toDouble(),
      unit: json['unit'] as String,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{'name': name, 'amount': amount, 'unit': unit};
}

/// 一个烹饪步骤：文本 + 可选建议时长（分钟）。
///
/// WHY: 只有需要等待的步骤（蒸、炖、收汁）才需要计时，
/// 因此 minutes 可空，做饭模式据此自动带出计时器预设。
@immutable
class DishStep {
  const DishStep(this.text, {this.minutes, this.imagePath});

  final String text;
  final int? minutes;

  /// 该步骤配图的本地文件路径（应用私有目录），为空表示没配图。
  final String? imagePath;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        if (minutes != null) 'minutes': minutes,
        if (imagePath != null && imagePath!.isNotEmpty) 'imagePath': imagePath,
      };

  /// 兼容旧版本：步骤曾以纯字符串数组存储。
  factory DishStep.fromJson(dynamic json) {
    if (json is String) {
      return DishStep(json);
    }
    final Map<String, dynamic> map = json as Map<String, dynamic>;
    // WHY: 图片文件可能被系统清理或换机导入后不存在，空串统一视为无图
    final String? image = (map['imagePath'] as String?)?.trim();
    return DishStep(
      (map['text'] as String? ?? '').trim(),
      minutes: (map['minutes'] as num?)?.toInt(),
      imagePath: (image == null || image.isEmpty) ? null : image,
    );
  }
}

/// 菜谱。
@immutable
class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.category,
    required this.minutes,
    required this.difficulty,
    required this.kcal,
    required this.spicy,
    required this.tags,
    required this.ingredients,
    this.steps = const <DishStep>[],
    this.imagePath,
  });

  final String id;
  final String name;
  final DishCategory category;

  /// 预计耗时（分钟）
  final int minutes;

  /// 难度：简单 / 中等 / 较难
  final String difficulty;

  /// 估算热量（kcal），WHY: 只做量级参考，不追求精确营养计算
  final int kcal;

  final bool spicy;
  final List<String> tags;
  final List<Ingredient> ingredients;

  /// 烹饪步骤，按顺序展示。
  ///
  /// WHY: 默认空列表，保证旧版本存档（无 steps 字段）读出后依然可用。
  final List<DishStep> steps;

  /// 封面图本地路径（应用私有目录），为空时界面回退到分类色块图标。
  final String? imagePath;

  bool get isBreakfast => tags.contains('早餐');

  factory Dish.fromJson(Map<String, dynamic> json) {
    return Dish(
      id: json['id'] as String,
      name: json['name'] as String,
      category: DishCategory.fromKey(json['category'] as String?),
      minutes: (json['minutes'] as num).toInt(),
      difficulty: json['difficulty'] as String,
      kcal: (json['kcal'] as num).toInt(),
      spicy: json['spicy'] as bool? ?? false,
      tags: (json['tags'] as List<dynamic>? ?? const <dynamic>[]).cast<String>(),
      ingredients: (json['ingredients'] as List<dynamic>? ?? const <dynamic>[])
          .map((dynamic e) => Ingredient.fromJson(e as Map<String, dynamic>))
          .toList(),
      steps: (json['steps'] as List<dynamic>? ?? const <dynamic>[])
          .map(DishStep.fromJson)
          .toList(),
      imagePath: _normalizePath(json['imagePath']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'category': category.name,
        'minutes': minutes,
        'difficulty': difficulty,
        'kcal': kcal,
        'spicy': spicy,
        'tags': tags,
        'ingredients': ingredients.map((Ingredient e) => e.toJson()).toList(),
        'steps': steps.map((DishStep e) => e.toJson()).toList(),
        if (imagePath != null && imagePath!.isNotEmpty) 'imagePath': imagePath,
      };

  /// 空串 / 全空白统一当作无图，避免各处重复判空。
  static String? _normalizePath(Object? raw) {
    final String? value = (raw as String?)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }
}
