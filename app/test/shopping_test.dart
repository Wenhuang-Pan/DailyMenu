import 'dart:convert';

import 'package:daily_menu/core/constants/shopping_categories.dart';
import 'package:daily_menu/data/backup/backup_codec.dart';
import 'package:daily_menu/data/models/dish.dart';
import 'package:daily_menu/data/models/meal_plan.dart';
import 'package:daily_menu/data/models/shopping_item.dart';
import 'package:daily_menu/data/repository/menu_repository.dart';
import 'package:daily_menu/data/seed/seed_dishes.dart';
import 'package:daily_menu/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内存仓库：测试环境没有 path_provider，所有读写都在内存中完成。
class _FakeRepository extends MenuRepository {
  Map<String, dynamic> settings = <String, dynamic>{};
  WeekPlan? savedPlan;
  List<Dish>? savedDishes;

  @override
  Future<void> init() async {}

  @override
  List<Dish> loadDishes() => savedDishes ?? List<Dish>.of(seedDishes);

  @override
  Future<void> saveDishes(List<Dish> dishes) async {
    savedDishes = List<Dish>.of(dishes);
  }

  @override
  WeekPlan? loadPlan() => savedPlan;

  @override
  Future<void> savePlan(WeekPlan plan) async {
    savedPlan = plan;
  }

  @override
  Map<String, dynamic> loadSettings() => settings;

  @override
  Future<void> saveSettings(Map<String, dynamic> value) async {
    settings = value;
  }

  @override
  String exportJson() => jsonEncode(<String, dynamic>{
        'version': 1,
        'dishes': (savedDishes ?? seedDishes).map((Dish d) => d.toJson()).toList(),
        'plan': savedPlan?.toJson(),
        'settings': settings,
      });

  @override
  Future<void> importJson(String raw) async {
    final MenuBackup backup = parseBackup(raw);
    savedDishes = List<Dish>.of(backup.dishes);
    savedPlan = backup.plan;
    settings = Map<String, dynamic>.of(backup.settings);
  }
}

void main() {
  group('购物分类映射', () {
    test('常见食材归入预期分类', () {
      final Map<String, ShoppingCategory> cases = <String, ShoppingCategory>{
        '白菜': ShoppingCategory.vegetable,
        '土豆': ShoppingCategory.vegetable,
        '番茄': ShoppingCategory.vegetable,
        '胡萝卜': ShoppingCategory.vegetable,
        '青菜': ShoppingCategory.vegetable,
        '菠菜': ShoppingCategory.vegetable,
        '茄子': ShoppingCategory.vegetable,
        '黄瓜': ShoppingCategory.vegetable,
        '辣椒': ShoppingCategory.vegetable,
        '香菜': ShoppingCategory.vegetable,
        '葱': ShoppingCategory.vegetable,
        '姜': ShoppingCategory.vegetable,
        '蒜': ShoppingCategory.vegetable,
        '猪肉': ShoppingCategory.meat,
        '牛肉': ShoppingCategory.meat,
        '鸡肉': ShoppingCategory.meat,
        '排骨': ShoppingCategory.meat,
        '鸡翅': ShoppingCategory.meat,
        '五花肉': ShoppingCategory.meat,
        '火腿': ShoppingCategory.meat,
        '鱼': ShoppingCategory.seafood,
        '虾': ShoppingCategory.seafood,
        '蟹': ShoppingCategory.seafood,
        '贝': ShoppingCategory.seafood,
        '海带': ShoppingCategory.seafood,
        '紫菜': ShoppingCategory.seafood,
        '鸡蛋': ShoppingCategory.eggDairy,
        '鸭蛋': ShoppingCategory.eggDairy,
        '牛奶': ShoppingCategory.eggDairy,
        '豆腐': ShoppingCategory.eggDairy,
        '豆干': ShoppingCategory.eggDairy,
        '酸奶': ShoppingCategory.eggDairy,
        '米': ShoppingCategory.staple,
        '面': ShoppingCategory.staple,
        '粉丝': ShoppingCategory.staple,
        '馒头': ShoppingCategory.staple,
        '年糕': ShoppingCategory.staple,
        '意面': ShoppingCategory.staple,
        '盐': ShoppingCategory.seasoning,
        '糖': ShoppingCategory.seasoning,
        '酱油': ShoppingCategory.seasoning,
        '醋': ShoppingCategory.seasoning,
        '料酒': ShoppingCategory.seasoning,
        '蚝油': ShoppingCategory.seasoning,
        '花椒': ShoppingCategory.seasoning,
        '八角': ShoppingCategory.seasoning,
        '淀粉': ShoppingCategory.seasoning,
        '食用油': ShoppingCategory.seasoning,
        '纸巾': ShoppingCategory.other,
        '': ShoppingCategory.other,
      };

      cases.forEach((String name, ShoppingCategory expected) {
        expect(categorizeShopping(name), expected, reason: '「$name」分类不符');
      });
    });

    test('最长关键词优先，短词不抢占', () {
      // 「鸡蛋」不能被「鸡」抢先归到肉禽
      expect(categorizeShopping('鸡蛋'), ShoppingCategory.eggDairy);
      expect(categorizeShopping('番茄酱'), ShoppingCategory.seasoning);
      expect(categorizeShopping('辣椒面'), ShoppingCategory.seasoning);
      // 「小米辣」「玉米」不能被主食的「米」抢先
      expect(categorizeShopping('小米辣'), ShoppingCategory.vegetable);
      expect(categorizeShopping('玉米'), ShoppingCategory.vegetable);
      // 前后空格不影响判断
      expect(categorizeShopping('  牛肉  '), ShoppingCategory.meat);
    });
  });

  group('手动购物项', () {
    test('添加后并入清单，并写入设置存档', () async {
      final _FakeRepository repo = _FakeRepository();
      final AppState state = AppState(repo);
      await state.load();

      await state.addManualShopping('纸巾', 2, '包');

      final ShoppingItem item =
          state.shoppingItems.firstWhere((ShoppingItem e) => e.name == '纸巾');
      expect(item.amountLabel, '2包');
      expect(state.manualShoppingNames.contains('纸巾'), isTrue);

      final List<dynamic> saved = repo.settings['manualShopping'] as List<dynamic>;
      expect(saved.length, 1);
      expect((saved.single as Map<String, dynamic>)['name'], '纸巾');
      expect((saved.single as Map<String, dynamic>)['amount'], 2.0);
      expect((saved.single as Map<String, dynamic>)['unit'], '包');

      // 重启后手动项仍在
      final AppState reloaded = AppState(repo);
      await reloaded.load();
      expect(reloaded.manualShoppingNames.contains('纸巾'), isTrue);
      expect(
        reloaded.shoppingItems
            .firstWhere((ShoppingItem e) => e.name == '纸巾')
            .amountLabel,
        '2包',
      );
    });

    test('名称去空格，同名同单位叠加数量而不新增行', () async {
      final _FakeRepository repo = _FakeRepository();
      final AppState state = AppState(repo);
      await state.load();

      await state.addManualShopping('  水果  ', 1, '份');
      await state.addManualShopping('水果', 2, '份');

      expect(state.manualShopping.length, 1);
      final List<ShoppingItem> fruits =
          state.shoppingItems.where((ShoppingItem e) => e.name == '水果').toList();
      expect(fruits.length, 1);
      expect(fruits.single.amountLabel, '3份');
    });

    test('数量非正或名称为空时不写入', () async {
      final AppState state = AppState(_FakeRepository());
      await state.load();

      await state.addManualShopping('', 1, '份');
      await state.addManualShopping('   ', 1, '份');
      await state.addManualShopping('纸巾', 0, '包');
      await state.addManualShopping('纸巾', -2, '包');

      expect(state.manualShopping, isEmpty);
      expect(state.manualShoppingNames, isEmpty);
    });

    test('删除手动项后从清单消失，存档同步清理', () async {
      final _FakeRepository repo = _FakeRepository();
      final AppState state = AppState(repo);
      await state.load();

      await state.addManualShopping('纸巾', 2, '包');
      await state.removeManualShopping('纸巾');

      expect(state.manualShoppingNames.contains('纸巾'), isFalse);
      expect(
        state.shoppingItems.any((ShoppingItem e) => e.name == '纸巾'),
        isFalse,
      );
      expect(repo.settings['manualShopping'], isEmpty);
    });

    test('手动项不随家庭人数换算，菜谱食材才换算', () async {
      final _FakeRepository repo = _FakeRepository();
      final AppState state = AppState(repo);
      await state.load();
      await state.addManualShopping('纸巾', 2, '包');

      // WHY: 用自建菜谱做对照，避免依赖随机排出的菜单里恰好有哪些食材
      const Dish dish = Dish(
        id: 'd_scale',
        name: '份量测试菜',
        category: DishCategory.veg,
        minutes: 10,
        difficulty: '简单',
        kcal: 100,
        spicy: false,
        tags: <String>[],
        ingredients: <Ingredient>[Ingredient(name: '测试土豆', amount: 300, unit: '克')],
      );
      await state.addDish(dish);
      await state.addDishToMeal(DateTime.now(), MealType.breakfast, 'd_scale');

      expect(
        state.shoppingItems.firstWhere((ShoppingItem e) => e.name == '测试土豆').amountLabel,
        '300g',
      );

      await state.setServings(6);

      expect(
        state.shoppingItems.firstWhere((ShoppingItem e) => e.name == '纸巾').amountLabel,
        '2包',
      );
      expect(
        state.shoppingItems.firstWhere((ShoppingItem e) => e.name == '测试土豆').amountLabel,
        '600g',
      );
    });

    test('存档里的脏数据会被丢弃而不是读崩', () async {
      final _FakeRepository repo = _FakeRepository();
      repo.settings = <String, dynamic>{
        'manualShopping': <dynamic>[
          <String, dynamic>{'name': '纸巾', 'amount': 2, 'unit': '包'},
          <String, dynamic>{'name': '  ', 'amount': 2, 'unit': '包'},
          <String, dynamic>{'name': '坏数据', 'amount': 0, 'unit': '份'},
          <String, dynamic>{'name': '缺字段'},
          'oops',
        ],
      };

      final AppState state = AppState(repo);
      await state.load();

      expect(state.manualShopping.length, 1);
      expect(state.manualShopping.single.name, '纸巾');
    });
  });
}
