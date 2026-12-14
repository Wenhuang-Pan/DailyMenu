import 'dart:math';

import 'package:flutter/material.dart';

import '../core/services/update_service.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/unit_utils.dart';
import '../data/models/dish.dart';
import '../data/models/meal_plan.dart';
import '../data/models/shopping_item.dart';
import '../data/repository/menu_repository.dart';
import '../data/seed/seed_dishes.dart';

/// 应用状态中心。
///
/// WHY: 页面只读状态、只发意图，排菜与聚合逻辑集中在此，
/// 避免同一套规则散落在多个 Widget 中导致行为不一致。
class AppState extends ChangeNotifier {
  AppState(this._repo);

  final MenuRepository _repo;
  final Random _random = Random();

  List<Dish> _dishes = <Dish>[];
  WeekPlan? _plan;
  int _servings = 3;
  List<String> _dislikes = <String>['香菜'];
  ThemeMode _themeMode = ThemeMode.system;
  final Set<String> _checked = <String>{};
  final List<ManualShoppingItem> _manualShopping = <ManualShoppingItem>[];
  final Set<String> _favorites = <String>{};
  final Map<String, DateTime> _cookedAt = <String, DateTime>{};
  bool _ready = false;
  bool _onboarded = false;
  String? _skippedVersion;
  String _downloadProxyId = defaultDownloadProxyId;
  int? _updateDownloadId;
  String? _updateDownloadVersion;

  bool get ready => _ready;

  /// 本地数据仓库。
  ///
  /// WHY: 含图片的 zip 备份需要读写原始 JSON 与图片目录，状态层不方便中转，
  /// 因此把仓库暴露给备份流程，避免 UI 直接碰 Hive。
  MenuRepository get repository => _repo;

  /// 是否已完成首次引导（人数 / 忌口）。
  bool get onboarded => _onboarded;

  /// 用户主动忽略的版本号，启动静默检查时跳过该版本。
  String? get skippedVersion => _skippedVersion;

  /// 更新下载加速节点 id，未知值由 [proxyById] 回退到默认节点。
  String get downloadProxyId => _downloadProxyId;

  /// 上次创建的系统下载任务 ID，未在进行中时为 null。
  ///
  /// WHY: 系统下载独立于应用进程，进程被杀后重开应用要靠该 ID 恢复进度/安装入口。
  int? get updateDownloadId => _updateDownloadId;

  /// 该下载任务对应的目标版本号，用于判断旧任务是否仍然适用。
  String? get updateDownloadVersion => _updateDownloadVersion;

  List<Dish> get dishes => List<Dish>.unmodifiable(_dishes);

  int get servings => _servings;

  List<String> get dislikes => List<String>.unmodifiable(_dislikes);

  ThemeMode get themeMode => _themeMode;

  WeekPlan get plan => _plan ?? WeekPlan(startDate: startOfWeek(DateTime.now()));

  Future<void> load() async {
    final Map<String, dynamic> settings = _repo.loadSettings();
    _servings = (settings['servings'] as num?)?.toInt() ?? 3;
    _dislikes = (settings['dislikes'] as List<dynamic>? ?? <dynamic>['香菜']).cast<String>();
    _onboarded = settings['onboarded'] == true;
    _skippedVersion = settings['skippedVersion'] as String?;
    _downloadProxyId = settings['downloadProxyId'] as String? ?? defaultDownloadProxyId;
    final int? savedDownloadId = (settings['updateDownloadId'] as num?)?.toInt();
    final String? savedDownloadVersion = settings['updateDownloadVersion'] as String?;
    // WHY: 缺任一项都无法恢复下载现场，脏存档按「无下载任务」处理
    _updateDownloadId = savedDownloadId != null && savedDownloadId > 0 ? savedDownloadId : null;
    _updateDownloadVersion =
        _updateDownloadId != null && (savedDownloadVersion ?? '').isNotEmpty
            ? savedDownloadVersion
            : null;
    _themeMode = ThemeMode.values.firstWhere(
      (ThemeMode m) => m.name == settings['themeMode'],
      orElse: () => ThemeMode.system,
    );
    _checked
      ..clear()
      ..addAll((settings['checked'] as List<dynamic>? ?? const <dynamic>[]).cast<String>());
    _favorites
      ..clear()
      ..addAll((settings['favorites'] as List<dynamic>? ?? const <dynamic>[]).cast<String>());
    _manualShopping
      ..clear()
      ..addAll(
        (settings['manualShopping'] as List<dynamic>? ?? const <dynamic>[])
            .map(ManualShoppingItem.fromJson)
            .whereType<ManualShoppingItem>(),
      );
    _cookedAt.clear();
    final Map<String, dynamic> cooked =
        settings['cookedAt'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    cooked.forEach((String id, dynamic value) {
      final DateTime? time = DateTime.tryParse(value.toString());
      if (time != null) {
        _cookedAt[id] = time;
      }
    });

    _dishes = _repo.loadDishes();

    final WeekPlan? saved = _repo.loadPlan();
    final DateTime monday = startOfWeek(DateTime.now());
    // WHY: 跨周后旧计划不再适用于「今天」，自动重建本周，避免今日页空白
    if (saved != null && dateKey(saved.startDate) == dateKey(monday)) {
      _plan = saved;
    } else {
      _plan = _buildWeek(monday);
      await _repo.savePlan(_plan!);
    }

    _ready = true;
    notifyListeners();
  }

  Dish? dishById(String id) {
    for (final Dish dish in _dishes) {
      if (dish.id == id) {
        return dish;
      }
    }
    return null;
  }

  List<Dish> dishesOf(DateTime day, MealType meal) {
    final DayPlan? dayPlan = plan.days[dateKey(day)];
    if (dayPlan == null) {
      return const <Dish>[];
    }
    return dayPlan
        .of(meal)
        .map(dishById)
        .whereType<Dish>()
        .toList(growable: false);
  }

  int mealKcal(DateTime day, MealType meal) {
    return dishesOf(day, meal).fold(0, (int sum, Dish dish) => sum + dish.kcal);
  }

  /// 忌口命中判断：菜名、标签、任一食材名包含忌口词即视为命中。
  bool isBlocked(Dish dish) {
    return _dislikes.any(
      (String keyword) =>
          keyword.isNotEmpty &&
          (dish.name.contains(keyword) ||
              dish.tags.contains(keyword) ||
              dish.ingredients.any((Ingredient i) => i.name.contains(keyword))),
    );
  }

  List<Dish> _pool(MealType meal, {DishCategory? category}) {
    bool matches(Dish dish) {
      if (isBlocked(dish)) {
        return false;
      }
      if (category != null && dish.category != category) {
        return false;
      }
      return meal == MealType.breakfast ? dish.isBreakfast : !dish.isBreakfast;
    }

    final List<Dish> list = _dishes.where(matches).toList();
    if (list.isEmpty && meal == MealType.breakfast) {
      return _dishes
          .where((Dish d) => !isBlocked(d) && d.category == DishCategory.staple)
          .toList();
    }
    return list;
  }

  Dish? _pickOne(List<Dish> pool, Set<String> used) {
    final List<Dish> candidates =
        pool.where((Dish d) => !used.contains(d.id)).toList();
    if (candidates.isEmpty) {
      return null;
    }
    final Dish picked = candidates[_random.nextInt(candidates.length)];
    used.add(picked.id);
    return picked;
  }

  DayPlan _buildDay() {
    final Set<String> used = <String>{};

    final List<String> breakfast = <String>[];
    final Dish? b = _pickOne(_pool(MealType.breakfast), used);
    if (b != null) {
      breakfast.add(b.id);
    }

    final List<String> lunch = <String>[];
    for (final Dish? dish in <Dish?>[
      _pickOne(_pool(MealType.lunch, category: DishCategory.meat), used),
      _pickOne(_pool(MealType.lunch, category: DishCategory.veg), used),
      _pickOne(_pool(MealType.lunch, category: DishCategory.staple), used),
    ]) {
      if (dish != null) {
        lunch.add(dish.id);
      }
    }

    final List<String> dinner = <String>[];
    for (final Dish? dish in <Dish?>[
      _pickOne(_pool(MealType.dinner, category: DishCategory.meat), used),
      _pickOne(_pool(MealType.dinner, category: DishCategory.veg), used),
      _pickOne(_pool(MealType.dinner, category: DishCategory.soup), used),
    ]) {
      if (dish != null) {
        dinner.add(dish.id);
      }
    }

    return DayPlan(
      meals: <MealType, List<String>>{
        MealType.breakfast: breakfast,
        MealType.lunch: lunch,
        MealType.dinner: dinner,
      },
    );
  }

  WeekPlan _buildWeek(DateTime monday) {
    final Map<String, DayPlan> days = <String, DayPlan>{};
    for (int i = 0; i < 7; i++) {
      days[dateKey(monday.add(Duration(days: i)))] = _buildDay();
    }
    return WeekPlan(startDate: monday, days: days);
  }

  Future<void> regenerateWeek() async {
    _plan = _buildWeek(startOfWeek(DateTime.now()));
    await _repo.savePlan(plan);
    notifyListeners();
  }

  /// 换一道：优先同分类替换，保证「荤换荤、汤换汤」。
  Future<void> swapDish(DateTime day, MealType meal, String currentId) async {
    final String key = dateKey(day);
    final DayPlan dayPlan = plan.days[key] ?? DayPlan();
    final DishCategory? category = dishById(currentId)?.category;

    List<Dish> pool = _pool(meal, category: category)
        .where((Dish d) => d.id != currentId)
        .toList();
    // WHY: 同类只有一道菜时（如早餐蒸蛋羹），继续按分类过滤会导致换菜无响应，
    // 因此回退到同餐次任意菜品，保证按钮永远有反馈。
    if (pool.isEmpty) {
      pool = _pool(meal).where((Dish d) => d.id != currentId).toList();
    }
    if (pool.isEmpty) {
      return;
    }

    final Dish next = pool[_random.nextInt(pool.length)];
    final List<String> list = List<String>.of(dayPlan.of(meal));
    final int index = list.indexOf(currentId);
    if (index >= 0) {
      list[index] = next.id;
    } else {
      list.add(next.id);
    }

    plan.days[key] = dayPlan.copyWith(
      Map<MealType, List<String>>.of(dayPlan.meals)..[meal] = list,
    );
    await _repo.savePlan(plan);
    notifyListeners();
  }

  /// 新增菜谱。
  Future<void> addDish(Dish dish) async {
    _dishes = <Dish>[..._dishes, dish];
    await _repo.saveDishes(_dishes);
    notifyListeners();
  }

  /// 编辑菜谱：按 id 覆盖。
  Future<void> updateDish(Dish dish) async {
    _dishes = _dishes.map((Dish d) => d.id == dish.id ? dish : d).toList();
    await _repo.saveDishes(_dishes);
    notifyListeners();
  }

  /// 删除菜谱。
  ///
  /// WHY: 菜谱被删后本周计划里会留下指向不存在菜品的 id，
  /// 因此同时清理所有餐次中的引用，避免界面出现空行。
  Future<void> deleteDish(String id) async {
    _dishes = _dishes.where((Dish d) => d.id != id).toList();

    bool planChanged = false;
    for (final String key in plan.days.keys.toList()) {
      final DayPlan day = plan.days[key]!;
      final Map<MealType, List<String>> next = <MealType, List<String>>{};
      for (final MealType meal in MealType.values) {
        final List<String> list = List<String>.of(day.of(meal));
        final int before = list.length;
        list.removeWhere((String dishId) => dishId == id);
        if (list.length != before) {
          planChanged = true;
        }
        next[meal] = list;
      }
      plan.days[key] = day.copyWith(next);
    }

    await _repo.saveDishes(_dishes);
    if (planChanged) {
      await _repo.savePlan(plan);
    }
    // WHY: 菜谱删除后，收藏与「最近做过」里的残留 id 必须一并清理
    _favorites.remove(id);
    _cookedAt.remove(id);
    await _persistSettings();
    notifyListeners();
  }

  /// 恢复内置菜谱。
  ///
  /// WHY: 用户删光菜谱后无法回退，需要一键还原；
  /// 同时清理计划里指向自定义菜品的 id，避免出现空行。
  Future<void> restoreSeedDishes() async {
    _dishes = List<Dish>.of(seedDishes);
    final Set<String> validIds = _dishes.map((Dish d) => d.id).toSet();

    for (final String key in plan.days.keys.toList()) {
      final DayPlan day = plan.days[key]!;
      plan.days[key] = day.copyWith(<MealType, List<String>>{
        for (final MealType meal in MealType.values)
          meal: day.of(meal).where(validIds.contains).toList(),
      });
    }

    await _repo.saveDishes(_dishes);
    await _repo.savePlan(plan);
    notifyListeners();
  }

  /// 手动往某天某餐加一道菜。
  Future<void> addDishToMeal(DateTime day, MealType meal, String dishId) async {
    final String key = dateKey(day);
    final DayPlan dayPlan = plan.days[key] ?? DayPlan();
    final List<String> list = List<String>.of(dayPlan.of(meal));
    if (list.contains(dishId)) {
      return;
    }
    list.add(dishId);
    plan.days[key] = dayPlan.copyWith(
      Map<MealType, List<String>>.of(dayPlan.meals)..[meal] = list,
    );
    await _repo.savePlan(plan);
    notifyListeners();
  }

  Map<DishCategory, int> get weekStats {
    final Map<DishCategory, int> stats = <DishCategory, int>{
      for (final DishCategory c in DishCategory.values) c: 0,
    };
    for (final DayPlan day in plan.days.values) {
      for (final MealType meal in MealType.values) {
        for (final String id in day.of(meal)) {
          final Dish? dish = dishById(id);
          if (dish != null) {
            stats[dish.category] = (stats[dish.category] ?? 0) + 1;
          }
        }
      }
    }
    return stats;
  }

  /// 本周吃到鱼的天数，仅作搭配参考。
  int get fishDays {
    int count = 0;
    for (final DayPlan day in plan.days.values) {
      final bool hasFish = MealType.values.any(
        (MealType meal) => day.of(meal).any((String id) => dishById(id)?.name.contains('鱼') ?? false),
      );
      if (hasFish) {
        count++;
      }
    }
    return count;
  }

  bool isFavorite(String id) => _favorites.contains(id);

  /// 最近一次做这道菜的时间，未做过返回 null。
  DateTime? cookedAt(String id) => _cookedAt[id];

  List<Dish> get favoriteDishes =>
      _dishes.where((Dish d) => _favorites.contains(d.id)).toList();

  /// 最近做过的菜，按完成时间倒序，最多 [limit] 道。
  List<Dish> getRecentCooked({int limit = 8}) {
    final List<MapEntry<String, DateTime>> entries = _cookedAt.entries
        .where((MapEntry<String, DateTime> e) => dishById(e.key) != null)
        .toList()
      ..sort((MapEntry<String, DateTime> a, MapEntry<String, DateTime> b) =>
          b.value.compareTo(a.value));
    return entries
        .take(limit)
        .map((MapEntry<String, DateTime> e) => dishById(e.key)!)
        .toList();
  }

  Future<void> toggleFavorite(String id) async {
    if (!_favorites.remove(id)) {
      _favorites.add(id);
    }
    await _persistSettings();
    notifyListeners();
  }

  /// 做饭完成后记录一次，用于「最近做过」排序。
  Future<void> markCooked(String id) async {
    if (dishById(id) == null) {
      return;
    }
    _cookedAt[id] = DateTime.now();
    await _persistSettings();
    notifyListeners();
  }

  /// 手动添加的购物项，按添加顺序返回。
  List<ManualShoppingItem> get manualShopping =>
      List<ManualShoppingItem>.unmodifiable(_manualShopping);

  /// 手动添加的物品名集合，供 UI 判断哪些清单行可以删除。
  Set<String> get manualShoppingNames =>
      _manualShopping.map((ManualShoppingItem e) => e.name).toSet();

  /// 购物清单：先做单位归一，再按食材名聚合，菜谱食材随家庭人数换算。
  ///
  /// WHY: 同一种食材可能用不同单位记录（番茄 2 个 / 番茄 300g），
  /// 按名合并后同量纲累加、不同量纲并列（"2个 + 300g"），既避免重复行也不臆造换算。
  /// 手动项（纸巾、水果等）同样并入，但换算系数固定 1.0，不随家庭人数变化。
  List<ShoppingItem> get shoppingItems {
    final double factor = _servings / 3;
    final Map<String, List<ShoppingQuantity>> grouped = <String, List<ShoppingQuantity>>{};

    void addPart(String name, double amount, String unit) {
      final ({double amount, String unit}) normalized = normalizeQuantity(amount, unit);
      if (normalized.amount <= 0) {
        return;
      }
      final List<ShoppingQuantity> parts =
          grouped.putIfAbsent(name, () => <ShoppingQuantity>[]);
      final int index = parts.indexWhere((ShoppingQuantity p) => p.unit == normalized.unit);
      if (index >= 0) {
        parts[index] = ShoppingQuantity(
          amount: parts[index].amount + normalized.amount,
          unit: normalized.unit,
        );
      } else {
        parts.add(ShoppingQuantity(amount: normalized.amount, unit: normalized.unit));
      }
    }

    for (final DayPlan day in plan.days.values) {
      for (final MealType meal in MealType.values) {
        for (final String id in day.of(meal)) {
          final Dish? dish = dishById(id);
          if (dish == null) {
            continue;
          }
          for (final Ingredient ingredient in dish.ingredients) {
            addPart(ingredient.name, ingredient.amount * factor, ingredient.unit);
          }
        }
      }
    }

    // WHY: 手动项的份量由用户自己决定，系数固定 1.0，不参与 servings / 3 换算
    for (final ManualShoppingItem item in _manualShopping) {
      addPart(item.name, item.amount, item.unit);
    }

    final List<ShoppingItem> items = grouped.entries
        .map(
          (MapEntry<String, List<ShoppingQuantity>> entry) => ShoppingItem(
            name: entry.key,
            parts: entry.value,
            checked: _checked.contains(entry.key),
          ),
        )
        .toList()
      ..sort((ShoppingItem a, ShoppingItem b) => a.name.compareTo(b.name));
    return items;
  }

  int get checkedCount => shoppingItems.where((ShoppingItem e) => e.checked).length;

  /// 手动往购物清单加一件物品。
  ///
  /// 数量与单位先走 [normalizeQuantity] 归一；同名且同单位视为同一件物品，
  /// 直接把数量叠加（不新增行），同名但单位不同则追加一条同名记录，
  /// 由购物清单并列展示（如「2包 + 1提」）。
  /// 名称 trim 后为空或数量非正时直接忽略，不写入存档。
  ///
  /// @param name 物品名，如「纸巾」，首尾空格会被去掉
  /// @param amount 数量，必须为正数
  /// @param unit 单位，如「包」「份」
  /// @return 持久化完成的 Future
  Future<void> addManualShopping(String name, double amount, String unit) async {
    final String text = name.trim();
    if (text.isEmpty || amount.isNaN || amount <= 0) {
      return;
    }
    final ({double amount, String unit}) normalized = normalizeQuantity(amount, unit);
    if (normalized.amount <= 0) {
      return;
    }
    final int index = _manualShopping.indexWhere(
      (ManualShoppingItem e) => e.name == text && e.unit == normalized.unit,
    );
    if (index >= 0) {
      final ManualShoppingItem old = _manualShopping[index];
      _manualShopping[index] = ManualShoppingItem(
        name: text,
        amount: old.amount + normalized.amount,
        unit: normalized.unit,
      );
    } else {
      _manualShopping.add(
        ManualShoppingItem(name: text, amount: normalized.amount, unit: normalized.unit),
      );
    }
    await _persistSettings();
    notifyListeners();
  }

  /// 从购物清单删除手动添加的物品，同名记录一并删除。
  ///
  /// @param name 要删除的物品名，首尾空格会被去掉
  /// @return 持久化完成的 Future；名称不存在时不做任何事
  Future<void> removeManualShopping(String name) async {
    final String text = name.trim();
    if (text.isEmpty) {
      return;
    }
    final int before = _manualShopping.length;
    _manualShopping.removeWhere((ManualShoppingItem e) => e.name == text);
    if (_manualShopping.length == before) {
      return;
    }
    await _persistSettings();
    notifyListeners();
  }

  void toggleShopping(String key) {
    if (!_checked.remove(key)) {
      _checked.add(key);
    }
    _persistSettings();
    notifyListeners();
  }

  void clearChecked() {
    _checked.clear();
    _persistSettings();
    notifyListeners();
  }

  Future<void> setServings(int value) async {
    _servings = value.clamp(1, 8);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> toggleDislike(String keyword) async {
    final String text = keyword.trim();
    if (text.isEmpty) {
      return;
    }
    if (_dislikes.contains(text)) {
      _dislikes = List<String>.of(_dislikes)..remove(text);
    } else {
      _dislikes = List<String>.of(_dislikes)..add(text);
    }
    await _persistSettings();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _persistSettings();
    notifyListeners();
  }

  /// 记录被忽略的版本号，之后静默检查不再提示该版本。
  Future<void> skipVersion(String version) async {
    final String text = version.trim();
    if (text.isEmpty) {
      return;
    }
    _skippedVersion = text;
    await _persistSettings();
    notifyListeners();
  }

  /// 记录用户选择的下载加速节点，下次检查更新沿用。
  Future<void> setDownloadProxy(String id) async {
    if (id.isEmpty || id == _downloadProxyId) {
      return;
    }
    _downloadProxyId = id;
    await _persistSettings();
    notifyListeners();
  }

  /// 保存系统下载任务 ID 与目标版本号，供重开应用时恢复下载现场。
  ///
  /// @param id 系统下载任务 ID，必须为正数
  /// @param version 下载的目标版本号，空串时忽略本次保存
  /// @return 持久化完成的 Future
  Future<void> savePendingDownload(int id, String version) async {
    final String text = version.trim();
    if (id <= 0 || text.isEmpty) {
      return;
    }
    _updateDownloadId = id;
    _updateDownloadVersion = text;
    await _persistSettings();
    notifyListeners();
  }

  /// 清理已失效（完成、失败或取消）的系统下载任务记录。
  ///
  /// @return 持久化完成的 Future；无记录时不做任何事
  Future<void> clearPendingDownload() async {
    if (_updateDownloadId == null && _updateDownloadVersion == null) {
      return;
    }
    _updateDownloadId = null;
    _updateDownloadVersion = null;
    await _persistSettings();
    notifyListeners();
  }

  String exportData() => _repo.exportJson();

  /// 完成首次引导：保存人数与忌口，并重排本周避免命中新忌口。
  Future<void> completeOnboarding({
    required int servings,
    required List<String> dislikes,
  }) async {
    _servings = servings.clamp(1, 8);
    _dislikes = dislikes
        .map((String e) => e.trim())
        .where((String e) => e.isNotEmpty)
        .toSet()
        .toList();
    _onboarded = true;
    _plan = _buildWeek(plan.startDate);
    await _repo.savePlan(_plan!);
    await _persistSettings();
    notifyListeners();
  }

  /// 从 JSON 备份恢复全部数据，成功后立即重新加载内存状态。
  ///
  /// 失败时抛出 [FormatException]，由调用方提示用户，本机数据保持不变。
  Future<void> importData(String raw) async {
    await _repo.importJson(raw);
    await _afterImport();
  }

  /// 备份文件（如含图片的 zip）已直接写入仓库后，刷新内存状态。
  ///
  /// WHY: zip 导入交由备份服务落库，界面同样需要立刻看到新数据。
  Future<void> reloadAfterImport() => _afterImport();

  Future<void> _afterImport() async {
    await load();
    // WHY: 导入后不应再弹首次引导，否则用户会误以为数据没恢复
    if (!_onboarded) {
      _onboarded = true;
      await _persistSettings();
    }
  }

  Future<void> _persistSettings() {
    return _repo.saveSettings(<String, dynamic>{
      'servings': _servings,
      'dislikes': _dislikes,
      'onboarded': _onboarded,
      'skippedVersion': _skippedVersion,
      'downloadProxyId': _downloadProxyId,
      'updateDownloadId': _updateDownloadId,
      'updateDownloadVersion': _updateDownloadVersion,
      'themeMode': _themeMode.name,
      'checked': _checked.toList(),
      'manualShopping': _manualShopping
          .map((ManualShoppingItem e) => e.toJson())
          .toList(growable: false),
      'favorites': _favorites.toList(),
      'cookedAt': _cookedAt.map(
        (String id, DateTime time) => MapEntry<String, String>(id, time.toIso8601String()),
      ),
    });
  }
}
