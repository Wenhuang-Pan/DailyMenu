import 'dart:convert';

import 'package:daily_menu/data/backup/backup_codec.dart';
import 'package:daily_menu/data/models/dish.dart';
import 'package:daily_menu/data/models/meal_plan.dart';
import 'package:daily_menu/data/repository/menu_repository.dart';
import 'package:daily_menu/data/seed/seed_dishes.dart';
import 'package:daily_menu/features/update/update_dialog.dart';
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
  group('下载大小格式化', () {
    test('0 与负数按 0 KB 处理', () {
      expect(formatDownloadSize(0), '0 KB');
      expect(formatDownloadSize(-1), '0 KB');
    });

    test('不足 1MB 按 KB 展示，边界值不越界', () {
      expect(formatDownloadSize(512), '0.5 KB');
      expect(formatDownloadSize(1024), '1.0 KB');
      expect(formatDownloadSize(512 * 1024), '512.0 KB');
      // 1024 * 1024 - 1 保留 1 位小数会显示成 1024.0 KB，故退为整数
      expect(formatDownloadSize(1024 * 1024 - 1), '1024 KB');
    });

    test('1MB 及以上按 MB 展示', () {
      expect(formatDownloadSize(1024 * 1024), '1.0 MB');
      expect(formatDownloadSize(5 * 1024 * 1024 + 512 * 1024), '5.5 MB');
    });
  });

  group('下载进度百分比', () {
    test('总大小未知时返回 null', () {
      expect(downloadProgress(0, 0), isNull);
      expect(downloadProgress(1024, 0), isNull);
      expect(downloadProgress(1024, -1), isNull);
    });

    test('正常取已下载/总大小，并夹在 0~1 之间', () {
      expect(downloadProgress(512, 1024), 0.5);
      expect(downloadProgress(0, 1024), 0.0);
      expect(downloadProgress(1024, 1024), 1.0);
      // WHY: 系统下载器的字节数偶发超过总大小，界面不能出现 120%
      expect(downloadProgress(2048, 1024), 1.0);
    });
  });

  group('更新下载任务持久化', () {
    test('保存后重新加载仍能恢复任务 ID 与版本号', () async {
      final _FakeRepository repo = _FakeRepository();
      final AppState state = AppState(repo);
      await state.load();
      expect(state.updateDownloadId, isNull);
      expect(state.updateDownloadVersion, isNull);

      await state.savePendingDownload(9527, '1.0.2');

      expect(state.updateDownloadId, 9527);
      expect(state.updateDownloadVersion, '1.0.2');
      expect(repo.settings['updateDownloadId'], 9527);
      expect(repo.settings['updateDownloadVersion'], '1.0.2');

      // 模拟杀进程后重开应用
      final AppState reloaded = AppState(repo);
      await reloaded.load();
      expect(reloaded.updateDownloadId, 9527);
      expect(reloaded.updateDownloadVersion, '1.0.2');
    });

    test('清理后重新加载不再残留记录', () async {
      final _FakeRepository repo = _FakeRepository();
      final AppState state = AppState(repo);
      await state.load();
      await state.savePendingDownload(9527, '1.0.2');

      await state.clearPendingDownload();

      expect(state.updateDownloadId, isNull);
      expect(state.updateDownloadVersion, isNull);

      final AppState reloaded = AppState(repo);
      await reloaded.load();
      expect(reloaded.updateDownloadId, isNull);
      expect(reloaded.updateDownloadVersion, isNull);
    });

    test('非法参数不写入存档', () async {
      final AppState state = AppState(_FakeRepository());
      await state.load();

      await state.savePendingDownload(0, '1.0.2');
      await state.savePendingDownload(-1, '1.0.2');
      await state.savePendingDownload(9527, '   ');

      expect(state.updateDownloadId, isNull);
      expect(state.updateDownloadVersion, isNull);
    });
  });
}
