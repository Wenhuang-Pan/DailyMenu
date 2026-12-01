import 'package:daily_menu/data/models/dish.dart';
import 'package:daily_menu/data/seed/seed_dishes.dart';
import 'package:flutter_test/flutter_test.dart';

/// 忌口匹配口径与 `AppState.isBlocked` 保持一致：菜名、标签、食材名命中即视为「含」。
bool _hit(Dish dish, String keyword) {
  if (dish.name.contains(keyword) || dish.tags.contains(keyword)) {
    return true;
  }
  return dish.ingredients.any((Ingredient i) => i.name.contains(keyword));
}

/// 任一关键字命中。
bool _hitAny(Dish dish, List<String> keywords) {
  return keywords.any((String keyword) => _hit(dish, keyword));
}

/// 各类忌口维度的「含该食材」判定。
final Map<String, bool Function(Dish)> _contains = <String, bool Function(Dish)>{
  '辣': (Dish d) => d.spicy || _hit(d, '辣'),
  '香菜': (Dish d) => _hit(d, '香菜'),
  '海鲜': (Dish d) => _hitAny(d, <String>['鱼', '虾', '蟹', '贝', '蛤', '鱿', '紫菜', '海带', '蚝']),
  '鸡蛋': (Dish d) => _hit(d, '蛋'),
  '牛奶': (Dish d) => _hitAny(d, <String>['奶']),
  '羊肉': (Dish d) => _hit(d, '羊肉'),
  '花生': (Dish d) => _hit(d, '花生'),
};

/// 无法参与购物清单合并的模糊单位/用量写法。
const List<String> _vague = <String>['适量', '少许', '少量', '一些', '若干'];

void main() {
  test('种子菜谱总数不少于 40 道', () {
    expect(seedDishes.length, greaterThanOrEqualTo(40));
  });

  test('id 与菜名全局唯一，且 id 使用 d_ 前缀', () {
    final Set<String> ids = <String>{};
    final Set<String> names = <String>{};
    for (final Dish dish in seedDishes) {
      expect(dish.id.startsWith('d_'), isTrue, reason: '${dish.name} 的 id 缺少 d_ 前缀');
      expect(ids.add(dish.id), isTrue, reason: 'id 重复：${dish.id}');
      expect(names.add(dish.name), isTrue, reason: '菜名重复：${dish.name}');
    }
  });

  test('四个主要分类数量达标', () {
    int count(DishCategory category) =>
        seedDishes.where((Dish d) => d.category == category).length;

    expect(count(DishCategory.meat), greaterThanOrEqualTo(14));
    expect(count(DishCategory.veg), greaterThanOrEqualTo(10));
    expect(count(DishCategory.soup), greaterThanOrEqualTo(6));
    expect(count(DishCategory.staple), greaterThanOrEqualTo(10));
    // 分类枚举齐全，避免只覆盖部分分类
    for (final DishCategory category in <DishCategory>[
      DishCategory.meat,
      DishCategory.veg,
      DishCategory.soup,
      DishCategory.staple,
    ]) {
      expect(count(category), greaterThan(0));
    }
  });

  test('早餐类菜谱不少于 6 道', () {
    final List<Dish> breakfast = seedDishes.where((Dish d) => d.isBreakfast).toList();
    expect(breakfast.length, greaterThanOrEqualTo(6));
  });

  test('每道菜的步骤数与食材数在规范区间内，内容不为空', () {
    for (final Dish dish in seedDishes) {
      expect(dish.steps.length, inInclusiveRange(3, 6), reason: '${dish.name} 步骤数不合规');
      expect(
        dish.ingredients.length,
        inInclusiveRange(3, 8),
        reason: '${dish.name} 食材数不合规',
      );
      for (final DishStep step in dish.steps) {
        expect(step.text.trim().isNotEmpty, isTrue, reason: '${dish.name} 存在空步骤');
        if (step.minutes != null) {
          expect(step.minutes! > 0, isTrue, reason: '${dish.name} 步骤时长需为正数');
        }
      }
    }
  });

  test('食材用量为正数，单位规范可汇总', () {
    for (final Dish dish in seedDishes) {
      for (final Ingredient item in dish.ingredients) {
        expect(item.name.trim().isNotEmpty, isTrue, reason: '${dish.name} 存在空食材名');
        expect(item.amount > 0, isTrue, reason: '${dish.name}-${item.name} 用量需大于 0');
        expect(item.unit.trim().isNotEmpty, isTrue, reason: '${dish.name}-${item.name} 单位为空');
        expect(
          _vague.contains(item.unit.trim()),
          isFalse,
          reason: '${dish.name}-${item.name} 单位不规范：${item.unit}',
        );
        expect(
          _vague.any((String word) => item.unit.contains(word)),
          isFalse,
          reason: '${dish.name}-${item.name} 单位含模糊词：${item.unit}',
        );
      }
    }
  });

  test('耗时、热量、难度取值合理', () {
    const Set<String> difficulties = <String>{'简单', '中等', '较难'};
    for (final Dish dish in seedDishes) {
      expect(dish.minutes, inInclusiveRange(5, 120), reason: '${dish.name} 耗时不合理');
      expect(dish.kcal, inInclusiveRange(40, 800), reason: '${dish.name} 热量不合理');
      expect(difficulties.contains(dish.difficulty), isTrue, reason: '${dish.name} 难度不合法');
      // 内置菜谱不配图，界面按分类色块回退
      expect(dish.imagePath, isNull);
    }
  });

  test('每类忌口过滤后仍有足够可选菜（不少于 8 道）', () {
    _contains.forEach((String keyword, bool Function(Dish) matched) {
      final int usable = seedDishes.where((Dish d) => !matched(d)).length;
      expect(usable, greaterThanOrEqualTo(8), reason: '不含「$keyword」的菜仅 $usable 道');
    });
  });

  test('忌口维度两侧都有样本，避免出现「全都含」或「全都不含」', () {
    _contains.forEach((String keyword, bool Function(Dish) matched) {
      final int contained = seedDishes.where(matched).length;
      expect(contained, greaterThan(0), reason: '没有任何菜品包含「$keyword」，维度形同虚设');
    });
    // 香辣口味应有足够选择，spicy 标记不能全是 false
    expect(seedDishes.where((Dish d) => d.spicy).length, greaterThanOrEqualTo(3));
  });
}
