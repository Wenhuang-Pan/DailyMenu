import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:daily_menu/data/backup/backup_codec.dart';
import 'package:daily_menu/data/backup/menu_archive.dart';
import 'package:daily_menu/data/models/dish.dart';
import 'package:daily_menu/data/models/meal_plan.dart';
import 'package:daily_menu/data/repository/menu_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内存版仓库：只保留原始 JSON，让备份流程的测试不依赖 Hive。
class _FakeRepository implements MenuRepository {
  _FakeRepository(this.json);

  /// 当前持有的备份 JSON（与 MenuRepository.exportJson 输出等价）。
  String json;

  /// 最近一次 importJson 收到的原始文本，用于断言落库内容。
  String? importedRaw;

  @override
  Future<void> init() async {}

  @override
  String exportJson() => json;

  @override
  Future<void> importJson(String raw) async {
    importedRaw = raw;
    json = raw;
  }

  @override
  List<Dish> loadDishes() => const <Dish>[];

  @override
  Future<void> saveDishes(List<Dish> dishes) async {}

  @override
  WeekPlan? loadPlan() => null;

  @override
  Future<void> savePlan(WeekPlan plan) async {}

  @override
  Map<String, dynamic> loadSettings() => <String, dynamic>{};

  @override
  Future<void> saveSettings(Map<String, dynamic> settings) async {}
}

/// 构造一道最小可用菜谱（字段与 Dish.fromJson 的要求一致）。
Map<String, dynamic> _dish(String id, {String? cover, String? stepImage}) {
  final Map<String, dynamic> step = <String, dynamic>{'text': '切块'};
  if (stepImage != null) {
    step['imagePath'] = stepImage;
  }
  final Map<String, dynamic> dish = <String, dynamic>{
    'id': id,
    'name': '番茄炒蛋$id',
    'category': 'meat',
    'minutes': 10,
    'difficulty': '简单',
    'kcal': 220,
    'spicy': false,
    'tags': <String>['家常'],
    'ingredients': <Map<String, dynamic>>[
      <String, dynamic>{'name': '番茄', 'amount': 2, 'unit': '个'},
    ],
    'steps': <Map<String, dynamic>>[step],
  };
  if (cover != null) {
    dish['imagePath'] = cover;
  }
  return dish;
}

/// 拼出与 repo.exportJson 同结构的备份 JSON。
String _backupJson(List<Map<String, dynamic>> dishes) {
  return jsonEncode(<String, dynamic>{
    'version': 1,
    'exportedAt': '2026-01-01T00:00:00.000',
    'dishes': dishes,
    'plan': null,
    'settings': <String, dynamic>{'servings': 3},
  });
}

/// 取 zip 内指定条目，不存在返回 null。
ArchiveFile? _entry(Archive archive, String name) {
  for (final ArchiveFile file in archive.files) {
    if (file.name == name) {
      return file;
    }
  }
  return null;
}

/// 手工打一个备份 zip，模拟用户从别的手机拿到的备份包。
Future<String> _writeZip(
  Directory dir,
  String json, {
  Map<String, List<int>> images = const <String, List<int>>{},
}) async {
  final Archive archive = Archive()
    ..addFile(ArchiveFile.string('backup.json', json));
  for (final MapEntry<String, List<int>> entry in images.entries) {
    archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
  }
  final File file = File('${dir.path}/backup.zip');
  await file.writeAsBytes(ZipEncoder().encode(archive), flush: true);
  return file.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('图片路径可绝对→相对→绝对改写', () {
    const String absolute = r'C:\Users\me\dish_images\img_1.jpg';
    final String raw = _backupJson(<Map<String, dynamic>>[
      _dish('d1', cover: absolute, stepImage: absolute),
    ]);

    final String relative = rewriteImagePaths(
      raw,
      (String path) => 'images/${path.split(RegExp(r'[\\/]')).last}',
    );
    expect(relative.contains('C:'), isFalse);
    expect(relative.contains('images/img_1.jpg'), isTrue);

    const String restoredPath = '/data/user/0/app/dish_images/restored.jpg';
    final String back = rewriteImagePaths(relative, (String path) => restoredPath);
    final Map<String, dynamic> decoded = jsonDecode(back) as Map<String, dynamic>;
    final Map<String, dynamic> dish =
        (decoded['dishes'] as List<dynamic>).first as Map<String, dynamic>;
    expect(dish['imagePath'], restoredPath);
    final Map<String, dynamic> step =
        (dish['steps'] as List<dynamic>).first as Map<String, dynamic>;
    expect(step['imagePath'], restoredPath);
  });

  test('导出 zip：JSON 内不含绝对路径且图片被打包', () async {
    final Directory root = await Directory.systemTemp.createTemp('menu_archive_export');
    addTearDown(() => root.delete(recursive: true));
    final Directory imageDir = Directory('${root.path}/dish_images');
    await imageDir.create(recursive: true);
    final File image = File('${imageDir.path}/img_1.jpg');
    await image.writeAsBytes(<int>[1, 2, 3, 4]);

    final _FakeRepository repo = _FakeRepository(
      _backupJson(<Map<String, dynamic>>[
        _dish('d1', cover: image.path, stepImage: image.path),
      ]),
    );
    final MenuArchive archive = MenuArchive(tempDirectoryResolver: () async => root);
    final String zipPath = await archive.exportZip(repo);

    expect(File(zipPath).existsSync(), isTrue);
    final Archive zip = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
    final ArchiveFile? jsonEntry = _entry(zip, 'backup.json');
    expect(jsonEntry, isNotNull);
    final String json = utf8.decode(jsonEntry!.readBytes() ?? const <int>[]);
    expect(json.contains(root.path), isFalse);
    expect(json.contains('images/img_1.jpg'), isTrue);

    final ArchiveFile? imageEntry = _entry(zip, 'images/img_1.jpg');
    expect(imageEntry, isNotNull);
    expect(imageEntry!.readBytes(), <int>[1, 2, 3, 4]);
  });

  test('导出时缺失的图片降级为空路径', () async {
    final Directory root = await Directory.systemTemp.createTemp('menu_archive_missing');
    addTearDown(() => root.delete(recursive: true));
    final String missing = '${root.path}/dish_images/gone.jpg';

    final _FakeRepository repo = _FakeRepository(
      _backupJson(<Map<String, dynamic>>[
        _dish('d1', cover: missing, stepImage: missing),
      ]),
    );
    final String zipPath =
        await MenuArchive(tempDirectoryResolver: () async => root).exportZip(repo);

    final Archive zip = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
    final String json = utf8.decode(_entry(zip, 'backup.json')!.readBytes()!);
    expect(json.contains('gone.jpg'), isFalse);

    final MenuBackup backup = parseBackup(json);
    expect(backup.dishes.single.imagePath, isNull);
    expect(backup.dishes.single.steps.single.imagePath, isNull);
    expect(zip.files.where((ArchiveFile f) => f.name.startsWith('images/')), isEmpty);
  });

  test('老版本 JSON（无 imagePath）仍可导入 zip 流程', () async {
    final Directory root = await Directory.systemTemp.createTemp('menu_archive_old');
    addTearDown(() => root.delete(recursive: true));
    final String raw = _backupJson(<Map<String, dynamic>>[_dish('d1')]);

    final String rewritten = rewriteImagePaths(raw, (String path) => 'images/x.jpg');
    expect(parseBackup(rewritten).dishes.single.imagePath, isNull);

    final String zipPath = await _writeZip(root, raw);
    final _FakeRepository repo = _FakeRepository('{}');
    final MenuBackup backup = await MenuArchive(
      imageDirectoryResolver: () async => Directory('${root.path}/dish_images'),
    ).importZip(zipPath, repo);

    expect(backup.dishes.length, 1);
    expect(backup.dishes.single.imagePath, isNull);
    expect(repo.importedRaw, isNotNull);
  });

  test('导入 zip：图片落盘并改回绝对路径', () async {
    final Directory root = await Directory.systemTemp.createTemp('menu_archive_import');
    addTearDown(() => root.delete(recursive: true));
    final Directory target = Directory('${root.path}/dish_images');
    final String raw = _backupJson(<Map<String, dynamic>>[
      _dish('d1', cover: 'images/img_1.jpg', stepImage: 'images/img_1.jpg'),
    ]);
    final String zipPath = await _writeZip(
      root,
      raw,
      images: <String, List<int>>{
        'images/img_1.jpg': <int>[9, 8, 7],
      },
    );

    final _FakeRepository repo = _FakeRepository('{}');
    final MenuBackup backup = await MenuArchive(
      imageDirectoryResolver: () async => target,
    ).importZip(zipPath, repo);

    final String restored = backup.dishes.single.imagePath!;
    expect(restored.startsWith(target.path), isTrue);
    expect(File(restored).existsSync(), isTrue);
    expect(await File(restored).readAsBytes(), <int>[9, 8, 7]);
    expect(backup.dishes.single.steps.single.imagePath, restored);
    expect(repo.importedRaw, isNotNull);
  });

  test('导入 zip：图片缺失时保留空路径而不抛异常', () async {
    final Directory root = await Directory.systemTemp.createTemp('menu_archive_absent');
    addTearDown(() => root.delete(recursive: true));
    final String raw = _backupJson(<Map<String, dynamic>>[
      _dish('d1', cover: 'images/none.jpg', stepImage: 'images/none.jpg'),
    ]);
    final String zipPath = await _writeZip(root, raw);

    final _FakeRepository repo = _FakeRepository('{}');
    final MenuBackup backup = await MenuArchive(
      imageDirectoryResolver: () async => Directory('${root.path}/dish_images'),
    ).importZip(zipPath, repo);

    expect(backup.dishes.single.imagePath, isNull);
    expect(backup.dishes.single.steps.single.imagePath, isNull);
  });

  test('导入非 zip 文件时抛出 FormatException', () async {
    final Directory root = await Directory.systemTemp.createTemp('menu_archive_broken');
    addTearDown(() => root.delete(recursive: true));
    final File broken = File('${root.path}/broken.zip');
    await broken.writeAsString('this is not a zip');

    expect(
      () => MenuArchive(imageDirectoryResolver: () async => root)
          .importZip(broken.path, _FakeRepository('{}')),
      throwsA(isA<FormatException>()),
    );
  });
}
