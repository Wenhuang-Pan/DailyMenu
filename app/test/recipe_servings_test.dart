import 'package:daily_menu/core/utils/unit_utils.dart';
import 'package:daily_menu/features/recipes/recipes_page.dart' show formatIngredientAmount;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('菜谱份量换算 scaleDishAmount', () {
    test('3 人份是基准，用量原样返回', () {
      expect(scaleDishAmount(300, 3), 300);
      expect(scaleDishAmount(0.5, 3), 0.5);
    });

    test('2 人份减半，6 人份翻倍', () {
      expect(scaleDishAmount(300, 2), 200);
      expect(scaleDishAmount(300, 6), 600);
    });

    test('除不尽时保留原始精度，展示时保留一位小数', () {
      expect(scaleDishAmount(100, 2), closeTo(66.6667, 0.0001));
      expect(formatIngredientAmount(scaleDishAmount(100, 2)), '66.7');
      // 整数结果不带小数点
      expect(formatIngredientAmount(scaleDishAmount(300, 2)), '200');
    });

    test('1 人与 8 人边界', () {
      expect(scaleDishAmount(300, 1), 100);
      expect(scaleDishAmount(300, 8), 800);
      expect(formatIngredientAmount(scaleDishAmount(300, 8)), '800');
    });

    test('非法人数兜底：小于 1 回到基准 3 人份，超过 8 收敛到 8', () {
      expect(scaleDishAmount(300, 0), 300);
      expect(scaleDishAmount(300, -5), 300);
      expect(scaleDishAmount(300, 12), 800);
    });

    test('与购物清单的 servings / 3 系数完全一致', () {
      for (int servings = 1; servings <= 8; servings++) {
        final double factor = servings / 3;
        expect(
          scaleDishAmount(240, servings),
          closeTo(240 * factor, 0.0001),
          reason: '$servings 人份应与购物清单换算结果相同',
        );
      }
    });
  });
}
