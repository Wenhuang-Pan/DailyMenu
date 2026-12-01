import 'dart:convert';

import 'package:daily_menu/app.dart';
import 'package:daily_menu/core/constants/dish_tags.dart';
import 'package:daily_menu/core/services/update_service.dart';
import 'package:daily_menu/core/theme/app_theme.dart';
import 'package:daily_menu/core/utils/pinyin_search.dart';
import 'package:daily_menu/core/utils/share_text.dart';
import 'package:daily_menu/core/utils/unit_utils.dart';
import 'package:daily_menu/data/backup/backup_codec.dart';
import 'package:daily_menu/data/models/dish.dart';
import 'package:daily_menu/data/models/meal_plan.dart';
import 'package:daily_menu/data/models/shopping_item.dart';
import 'package:daily_menu/data/repository/menu_repository.dart';
import 'package:daily_menu/data/seed/seed_dishes.dart';
import 'package:daily_menu/features/cooking/cooking_page.dart';
import 'package:daily_menu/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

Future<AppState> _pumpApp(WidgetTester tester) async {
  // WHY: 默认测试视口 800x600 过矮，列表懒加载不会构建屏幕外的餐次卡片
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final AppState state = AppState(_FakeRepository());
  await state.load();
  // WHY: 主界面套件默认已完成引导，首次引导由专门用例覆盖
  await state.completeOnboarding(servings: 3, dislikes: <String>['香菜']);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(value: state, child: const DailyMenuApp()),
  );
  await tester.pumpAndSettle();
  return state;
}

void main() {
  test('种子菜谱覆盖荤菜、素菜、汤羹、主食', () {
    final Set<DishCategory> categories =
        seedDishes.map((Dish d) => d.category).toSet();
    expect(categories.contains(DishCategory.meat), isTrue);
    expect(categories.contains(DishCategory.veg), isTrue);
    expect(categories.contains(DishCategory.soup), isTrue);
    expect(categories.contains(DishCategory.staple), isTrue);
  });

  test('周计划可 JSON 往返', () {
    final WeekPlan plan = WeekPlan(
      startDate: DateTime(2026, 11, 16),
      days: <String, DayPlan>{
        '2026-11-16': DayPlan(
          meals: <MealType, List<String>>{
            MealType.breakfast: <String>['d_millet_porridge'],
            MealType.lunch: <String>['d_rice'],
            MealType.dinner: <String>['d_steamed_fish'],
          },
        ),
      },
    );
    final WeekPlan restored = WeekPlan.fromJson(plan.toJson());
    expect(restored.days['2026-11-16']!.of(MealType.dinner), <String>['d_steamed_fish']);
  });

  test('购物数量格式化：整数不带小数点', () {
    expect(formatAmount(3), '3');
    expect(formatAmount(2.5), '2.5');
  });

  test('忌口命中时不会进入自动排菜', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    final Iterable<String> allIds = state.plan.days.values.expand(
      (DayPlan day) => MealType.values.expand(day.of),
    );
    expect(allIds.contains('d_cilantro_beef'), isFalse);
  });

  test('新增、加菜与删除菜谱联动计划', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    final DateTime today = DateTime.now();

    const Dish dish = Dish(
      id: 'd_new',
      name: '测试菜',
      category: DishCategory.veg,
      minutes: 10,
      difficulty: '简单',
      kcal: 100,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[Ingredient(name: '白菜', amount: 1, unit: '颗')],
    );

    await state.addDish(dish);
    expect(state.dishes.any((Dish d) => d.id == 'd_new'), isTrue);

    await state.addDishToMeal(today, MealType.dinner, 'd_new');
    expect(
      state.dishesOf(today, MealType.dinner).any((Dish d) => d.id == 'd_new'),
      isTrue,
    );

    await state.deleteDish('d_new');
    expect(state.dishes.any((Dish d) => d.id == 'd_new'), isFalse);
    expect(
      state.dishesOf(today, MealType.dinner).any((Dish d) => d.id == 'd_new'),
      isFalse,
    );
  });

  test('菜谱步骤可 JSON 往返，并兼容旧的纯字符串格式', () {
    const Dish dish = Dish(
      id: 'd_steps',
      name: '带步骤的菜',
      category: DishCategory.veg,
      minutes: 10,
      difficulty: '简单',
      kcal: 100,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[Ingredient(name: '白菜', amount: 1, unit: '颗')],
      imagePath: '/data/user/0/app/files/dish_images/cover.jpg',
      steps: <DishStep>[
        DishStep('洗菜', imagePath: '/data/user/0/app/files/dish_images/s1.jpg'),
        DishStep('下锅', minutes: 8),
      ],
    );
    final Dish restored = Dish.fromJson(dish.toJson());
    expect(restored.steps.length, 2);
    expect(restored.steps[0].text, '洗菜');
    expect(restored.steps[0].minutes, isNull);
    expect(restored.steps[1].minutes, 8);
    // WHY: 封面与步骤图路径必须原样往返，否则重进编辑页会丢图
    expect(restored.imagePath, dish.imagePath);
    expect(restored.steps[0].imagePath, dish.steps[0].imagePath);
    expect(restored.steps[1].imagePath, isNull);

    // WHY: 旧版本步骤是纯字符串数组，必须能继续读出
    final Dish legacySteps = Dish.fromJson(<String, dynamic>{
      'id': 'd_legacy2',
      'name': '旧步骤菜',
      'category': 'veg',
      'minutes': 10,
      'difficulty': '简单',
      'kcal': 100,
      'spicy': false,
      'tags': <dynamic>[],
      'ingredients': <dynamic>[],
      'steps': <dynamic>['洗菜', '下锅'],
    });
    expect(legacySteps.steps.length, 2);
    expect(legacySteps.steps.first.text, '洗菜');
    expect(legacySteps.steps.first.minutes, isNull);

    // WHY: 旧版本存档没有 steps 字段，读出来必须是空列表而不是抛异常
    final Dish legacy = Dish.fromJson(<String, dynamic>{
      'id': 'd_legacy',
      'name': '旧菜',
      'category': 'veg',
      'minutes': 10,
      'difficulty': '简单',
      'kcal': 100,
      'spicy': false,
      'tags': <dynamic>[],
      'ingredients': <dynamic>[],
    });
    expect(legacy.steps, isEmpty);
  });

  test('菜单与清单分享文本包含关键信息', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    await state.completeOnboarding(servings: 3, dislikes: <String>['香菜']);

    final String menu = buildWeekMenuText(state);
    expect(menu.contains('【本周菜单】'), isTrue);
    expect(menu.contains('午餐：'), isTrue);

    final String shopping = buildShoppingText(state);
    expect(shopping.contains('【买菜清单】3 人份'), isTrue);
    expect(shopping.contains('☐'), isTrue);
  });

  test('备份校验会拒绝无效内容', () {
    expect(() => parseBackup(''), throwsFormatException);
    expect(() => parseBackup('not json'), throwsFormatException);
    expect(() => parseBackup('[]'), throwsFormatException);
    expect(() => parseBackup('{"dishes": []}'), throwsFormatException);
    expect(
      () => parseBackup(
        '{"dishes":[{"id":"d1","name":"","category":"veg","minutes":10,'
        '"difficulty":"简单","kcal":10,"spicy":false,"tags":[],"ingredients":[]}]}',
      ),
      throwsFormatException,
    );
  });

  test('导出后可完整导入恢复', () async {
    final _FakeRepository repository = _FakeRepository();
    final AppState state = AppState(repository);
    await state.load();
    await state.completeOnboarding(servings: 4, dislikes: <String>['香菜', '辣']);

    const Dish custom = Dish(
      id: 'd_backup_extra',
      name: '备份测试菜',
      category: DishCategory.veg,
      minutes: 10,
      difficulty: '简单',
      kcal: 100,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[Ingredient(name: '白菜', amount: 1, unit: '颗')],
    );
    await state.addDish(custom);
    final String backup = state.exportData();

    await state.setServings(2);
    await state.toggleDislike('葱');
    await state.deleteDish('d_backup_extra');
    expect(state.servings, 2);
    expect(state.dishById('d_backup_extra'), isNull);

    await state.importData(backup);

    expect(state.servings, 4);
    expect(state.dislikes.contains('辣'), isTrue);
    expect(state.dislikes.contains('葱'), isFalse);
    expect(state.dishById('d_backup_extra'), isNotNull);
    expect(state.onboarded, isTrue);
  });

  test('完成引导会保存设置并按新忌口重排菜单', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    expect(state.onboarded, isFalse);

    await state.completeOnboarding(servings: 5, dislikes: <String>['番茄']);

    expect(state.onboarded, isTrue);
    expect(state.servings, 5);
    expect(state.dislikes, <String>['番茄']);
    final Iterable<String> ids =
        state.plan.days.values.expand((DayPlan day) => MealType.values.expand(day.of));
    expect(ids.contains('d_tomato_egg'), isFalse);
  });

  testWidgets('首次启动显示引导，点击开始使用后进入主界面', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final AppState state = AppState(_FakeRepository());
    await state.load();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(value: state, child: const DailyMenuApp()),
    );
    await tester.pumpAndSettle();

    expect(find.text('开始使用'), findsOneWidget);
    await tester.tap(find.text('开始使用'));
    await tester.pumpAndSettle();

    expect(state.onboarded, isTrue);
    expect(find.text('菜谱'), findsWidgets);
  });

  testWidgets('做饭模式翻步时自动带出该步建议时长', (WidgetTester tester) async {
    const Dish dish = Dish(
      id: 'd_cook',
      name: '测试菜',
      category: DishCategory.veg,
      minutes: 10,
      difficulty: '简单',
      kcal: 100,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[Ingredient(name: '白菜', amount: 1, unit: '颗')],
      steps: <DishStep>[
        DishStep('第一步切菜'),
        DishStep('第二步下锅', minutes: 8),
        DishStep('第三步出锅'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const CookingPage(dish: dish)),
    );
    await tester.pumpAndSettle();

    expect(find.text('第 1 / 3 步'), findsOneWidget);
    expect(find.text('第一步切菜'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 3 步'), findsOneWidget);
    expect(find.text('第二步下锅'), findsOneWidget);
    // 该步建议 8 分钟，计时器应自动带出 08:00
    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('本步建议 8 分钟'), findsOneWidget);

    await tester.tap(find.text('5 分钟'));
    await tester.pumpAndSettle();
    expect(find.text('05:00'), findsOneWidget);

    // 离开做饭页会关闭常亮；测试环境没有插件实现，必须静默降级不抛异常
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('恢复默认菜谱会移除自定义菜并清理计划', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    final DateTime today = DateTime.now();

    const Dish custom = Dish(
      id: 'd_custom',
      name: '自定义菜',
      category: DishCategory.veg,
      minutes: 10,
      difficulty: '简单',
      kcal: 100,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[Ingredient(name: '白菜', amount: 1, unit: '颗')],
    );
    await state.addDish(custom);
    await state.addDishToMeal(today, MealType.breakfast, 'd_custom');
    expect(state.dishesOf(today, MealType.breakfast).any((Dish d) => d.id == 'd_custom'), isTrue);

    await state.restoreSeedDishes();

    expect(state.dishes.length, seedDishes.length);
    expect(state.dishes.any((Dish d) => d.id == 'd_custom'), isFalse);
    expect(
      state.dishesOf(today, MealType.breakfast).any((Dish d) => d.id == 'd_custom'),
      isFalse,
    );
  });

  test('拼音首字母与全拼可命中中文菜名', () {
    expect(matchesPinyin('西红柿鸡蛋面', 'xhs'), isTrue);
    expect(matchesPinyin('番茄炒蛋', 'fanqie'), isTrue);
    expect(matchesPinyin('番茄炒蛋', 'fqcd'), isTrue);
    expect(matchesPinyin('番茄炒蛋', '排骨'), isFalse);
    expect(matchesPinyin('番茄炒蛋', 'zzz'), isFalse);
    // 纯数字查询不做拼音转换
    expect(matchesPinyin('番茄炒蛋', '123'), isFalse);
  });

  test('标签别名归并到预置标签', () {
    expect(normalizeDishTag('快手菜'), '快手');
    expect(normalizeDishTag('  清淡少油  '), '清淡');
    expect(normalizeDishTag('自创标签'), '自创标签');
    expect(presetDishTags.contains('快手'), isTrue);
  });

  test('单位别名与量纲归一', () {
    expect(normalizeQuantity(0.5, '千克').amount, 500);
    expect(normalizeQuantity(0.5, '千克').unit, 'g');
    expect(normalizeQuantity(300, '克').unit, 'g');
    expect(normalizeQuantity(1, '升').amount, 1000);
    expect(normalizeQuantity(2, '汤匙').unit, '勺');
    expect(normalizeQuantity(3, '只').unit, '个');
  });

  test('同一食材不同单位合并为一行，同量纲累加', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    final DateTime today = DateTime.now();

    const Dish first = Dish(
      id: 'd_t1',
      name: '凉拌番茄',
      category: DishCategory.veg,
      minutes: 5,
      difficulty: '简单',
      kcal: 50,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[Ingredient(name: '测试番茄', amount: 2, unit: '个')],
    );
    const Dish second = Dish(
      id: 'd_t2',
      name: '番茄汤',
      category: DishCategory.soup,
      minutes: 15,
      difficulty: '简单',
      kcal: 60,
      spicy: false,
      tags: <String>[],
      ingredients: <Ingredient>[
        Ingredient(name: '测试番茄', amount: 300, unit: '克'),
        Ingredient(name: '测试番茄', amount: 0.2, unit: 'kg'),
      ],
    );

    await state.addDish(first);
    await state.addDish(second);
    await state.addDishToMeal(today, MealType.breakfast, 'd_t1');
    await state.addDishToMeal(today, MealType.breakfast, 'd_t2');

    final List<ShoppingItem> tomatoes =
        state.shoppingItems.where((ShoppingItem e) => e.name == '测试番茄').toList();
    expect(tomatoes.length, 1);
    expect(tomatoes.single.amountLabel, '2个 + 500g');
  });

  test('收藏可切换，删除菜谱后自动清理', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    final String id = state.dishes.first.id;

    await state.toggleFavorite(id);
    expect(state.isFavorite(id), isTrue);
    expect(state.favoriteDishes.any((Dish d) => d.id == id), isTrue);

    await state.deleteDish(id);
    expect(state.isFavorite(id), isFalse);
    expect(state.favoriteDishes.any((Dish d) => d.id == id), isFalse);
  });

  test('最近做过按完成时间倒序', () async {
    final AppState state = AppState(_FakeRepository());
    await state.load();
    final String first = state.dishes[0].id;
    final String second = state.dishes[1].id;

    await state.markCooked(first);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await state.markCooked(second);

    expect(state.cookedAt(second), isNotNull);
    expect(state.getRecentCooked().first.id, second);
    expect(state.getRecentCooked().length, 2);
  });

  testWidgets('菜谱页可按快捷筛选与排序操作不报错', (WidgetTester tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('菜谱').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('15 分钟内'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('默认'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('耗时最短').last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('今日页渲染三餐与 AI 入口', (WidgetTester tester) async {
    await _pumpApp(tester);
    expect(find.text('早餐'), findsWidgets);
    expect(find.text('午餐'), findsWidgets);
    expect(find.text('晚餐'), findsWidgets);
    expect(find.text('饮食建议'), findsOneWidget);
    expect(find.text('本周搭配'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点「换一道」会替换当前菜品', (WidgetTester tester) async {
    final AppState state = await _pumpApp(tester);
    final DateTime today = DateTime.now();
    final String before = state.dishesOf(today, MealType.breakfast).first.id;

    await tester.tap(find.text('换一道').first);
    await tester.pumpAndSettle();

    final String after = state.dishesOf(today, MealType.breakfast).first.id;
    expect(after, isNot(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('五个 Tab 均可切换且渲染对应页面', (WidgetTester tester) async {
    await _pumpApp(tester);
    final List<String> labels = <String>['本周', '菜谱', '清单', '我的', '今日'];
    final List<String> expectations = <String>[
      '重新生成本周菜单',
      '搜菜名、食材或拼音',
      '按本周菜单聚合',
      '家用设置，改完立即生效',
      '饮食建议',
    ];

    for (int i = 0; i < labels.length; i++) {
      await tester.tap(find.text(labels[i]).last);
      await tester.pumpAndSettle();
      expect(find.textContaining(expectations[i]), findsWidgets);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('切换到夜间主题后 themeMode 生效', (WidgetTester tester) async {
    final AppState state = await _pumpApp(tester);
    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('夜间 C'));
    await tester.pumpAndSettle();

    expect(state.themeMode, ThemeMode.dark);
    expect(tester.takeException(), isNull);
  });

  test('版本号按段比较，避免 1.10 被判成小于 1.9', () {
    expect(compareVersions('1.10.0', '1.9.0'), greaterThan(0));
    expect(compareVersions('v1.0.0', '1.0.0'), 0);
    expect(compareVersions('1.0.0', '1.0.1'), lessThan(0));
    expect(compareVersions('1.0', '1.0.0'), 0);
  });

  test('解析 Release：跳过草稿预发布，去 v 前缀并优先 APK 直链', () {
    expect(
      parseLatestRelease(<String, dynamic>{'tag_name': 'v1.2.0', 'prerelease': true}),
      isNull,
    );
    expect(
      parseLatestRelease(<String, dynamic>{'tag_name': 'v1.2.0', 'draft': true}),
      isNull,
    );
    expect(parseLatestRelease(<String, dynamic>{'tag_name': ''}), isNull);

    final UpdateInfo? info = parseLatestRelease(<String, dynamic>{
      'tag_name': 'v1.2.0',
      'body': '修复若干问题',
      'assets': <dynamic>[
        <String, dynamic>{
          'name': 'daily-menu-v1.2.0-sha256.txt',
          'browser_download_url': 'https://example.com/sha',
        },
        <String, dynamic>{
          'name': 'daily-menu-v1.2.0-release.apk',
          'browser_download_url': 'https://example.com/apk',
        },
      ],
    });

    expect(info, isNotNull);
    expect(info!.version, '1.2.0');
    expect(info.downloadUrl, 'https://example.com/apk');
    expect(info.notes, '修复若干问题');
  });

  test('解析 Release：没有 APK 资源时回退到 Release 页面', () {
    final UpdateInfo? info = parseLatestRelease(<String, dynamic>{
      'tag_name': 'v1.1.0',
      'assets': <dynamic>[],
    });

    expect(info, isNotNull);
    expect(info!.downloadUrl, contains('/releases/latest'));
  });

  test('加速节点：直连不加前缀、镜像加前缀、未知节点回退默认', () {
    const String apk = 'https://github.com/o/r/releases/download/v1.0.0/x.apk';
    final GithubProxy direct = proxyById('direct');
    final GithubProxy mirror = proxyById('gh-proxy');

    expect(applyDownloadProxy(apk, proxy: direct), apk);
    expect(applyDownloadProxy(apk, proxy: mirror), mirror.prefix + apk);
    expect(applyDownloadProxy('https://example.com/x.apk', proxy: mirror),
        'https://example.com/x.apk');
    // WHY: 节点下架后旧存档里的 id 可能不存在，必须回退默认节点而不是抛异常
    expect(proxyById(null).id, defaultDownloadProxyId);
    expect(proxyById('已下架节点').id, defaultDownloadProxyId);
  });

  test('加速节点选择会持久化，重启后仍然生效', () async {
    final _FakeRepository repo = _FakeRepository();
    final AppState state = AppState(repo);
    await state.load();
    expect(state.downloadProxyId, defaultDownloadProxyId);

    await state.setDownloadProxy('direct');
    final AppState reloaded = AppState(repo);
    await reloaded.load();
    expect(reloaded.downloadProxyId, 'direct');
  });

  test('只有更高版本才提示，已忽略的版本不再提示', () {
    expect(shouldPromptUpdate(latest: '1.1.0', current: '1.0.0'), isTrue);
    expect(shouldPromptUpdate(latest: '1.0.0', current: '1.0.0'), isFalse);
    expect(shouldPromptUpdate(latest: '0.9.0', current: '1.0.0'), isFalse);
    expect(
      shouldPromptUpdate(latest: '1.1.0', current: '1.0.0', skippedVersion: '1.1.0'),
      isFalse,
    );
    expect(
      shouldPromptUpdate(latest: '1.2.0', current: '1.0.0', skippedVersion: '1.1.0'),
      isTrue,
    );
  });

  test('忽略的版本会持久化，重启后仍然生效', () async {
    final _FakeRepository repo = _FakeRepository();
    final AppState state = AppState(repo);
    await state.load();
    await state.skipVersion('1.1.0');

    expect(state.skippedVersion, '1.1.0');
    expect(repo.settings['skippedVersion'], '1.1.0');

    final AppState reloaded = AppState(repo);
    await reloaded.load();
    expect(reloaded.skippedVersion, '1.1.0');
  });
}
