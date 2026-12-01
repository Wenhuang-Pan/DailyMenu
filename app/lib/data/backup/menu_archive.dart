import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../repository/menu_repository.dart';
import 'backup_codec.dart';

/// 目录解析器。
///
/// WHY: 备份流程依赖 path_provider，但单元测试环境没有原生插件，
/// 因此把「目录从哪来」抽成可注入的解析器，IO 逻辑才能被测试覆盖。
typedef DirectoryResolver = Future<Directory> Function();

/// 含图片的备份包（zip）导入导出。
///
/// WHY: 纯 JSON 备份只能带走文字，换机后菜谱图片全部失效；
/// zip 把数据与图片打成一体，一个文件即可完整迁移。
class MenuArchive {
  /// 构造。
  ///
  /// @param tempDirectoryResolver 可选：zip 输出目录，默认系统临时目录
  /// @param imageDirectoryResolver 可选：图片落盘目录，默认「应用文档目录/dish_images」
  const MenuArchive({this.tempDirectoryResolver, this.imageDirectoryResolver});

  /// zip 内数据文件名。
  static const String backupEntryName = 'backup.json';

  /// zip 内图片目录名。
  static const String imagesDirName = 'images';

  /// 应用私有目录下的图片子目录名，与 ImageStore 保持一致。
  static const String imageDirName = 'dish_images';

  /// zip 输出目录解析器，为空时使用系统临时目录。
  final DirectoryResolver? tempDirectoryResolver;

  /// 图片落盘目录解析器，为空时使用应用文档目录下的 dish_images。
  final DirectoryResolver? imageDirectoryResolver;

  /// 导出含图片的 zip 备份。
  ///
  /// zip 结构为 `backup.json` + `images/<文件名>`；JSON 中所有 `imagePath`
  /// 都会改写成 zip 内的相对路径 `images/<文件名>`。
  /// 图片文件已不存在时跳过该图片，并把对应字段置空（读取时视为无图）。
  ///
  /// @param repo 数据仓库，提供与 [MenuRepository.exportJson] 相同的 JSON
  /// @return 生成的 zip 文件绝对路径
  /// @throws Exception 读取图片或写入临时文件失败时抛出，由调用方提示用户
  Future<String> exportZip(MenuRepository repo) async {
    final String raw = repo.exportJson();
    final Map<String, File> images = <String, File>{};

    final String rewritten = rewriteImagePaths(raw, (String path) {
      final File file = File(path);
      if (!file.existsSync()) {
        // WHY: 图片可能被系统清理或用户手动删除，缺一张图不该让整份备份失败
        debugPrint('备份跳过缺失图片: $path');
        return '';
      }
      final String name = _archiveImageName(path, images);
      images[name] = file;
      return '$imagesDirName/$name';
    });

    final Archive archive = Archive()
      ..addFile(ArchiveFile.string(backupEntryName, rewritten));
    for (final MapEntry<String, File> entry in images.entries) {
      final Uint8List bytes = await entry.value.readAsBytes();
      archive.addFile(ArchiveFile.bytes('$imagesDirName/${entry.key}', bytes));
    }

    final Directory temp = await _resolveTempDirectory();
    if (!await temp.exists()) {
      await temp.create(recursive: true);
    }
    final File zipFile = File('${temp.path}/daily_menu_backup_${_timestamp()}.zip');
    // WHY: 家庭规模数据量小（几十道菜 + 几十张压缩图），整包内存压缩即可，
    // 无需引入原生压缩依赖，也避免额外平台权限
    await zipFile.writeAsBytes(ZipEncoder().encode(archive), flush: true);
    debugPrint('备份已生成: ${zipFile.path}（含图片 ${images.length} 张）');
    return zipFile.path;
  }

  /// 导入含图片的 zip 备份，覆盖本机全部数据。
  ///
  /// 流程：解压 → 校验 `backup.json`（复用 [parseBackup]）→ 图片写入应用私有目录
  /// （文件名加时间戳前缀，避免覆盖已有图片）→ 相对路径改回绝对路径 → 落库。
  /// 备份内缺少某张图片时保留空路径，不抛异常。
  ///
  /// @param zipPath zip 备份文件路径
  /// @param repo 目标数据仓库
  /// @return 解析后的备份内容，`dishes.length` 可用于提示导入数量
  /// @throws FormatException 文件不存在、不是合法 zip、缺少 backup.json 或数据校验失败时抛出
  Future<MenuBackup> importZip(String zipPath, MenuRepository repo) async {
    final String path = zipPath.trim();
    if (path.isEmpty) {
      throw const FormatException('未选择备份文件');
    }
    final File file = File(path);
    if (!await file.exists()) {
      throw const FormatException('备份文件不存在或已被移动');
    }

    final Archive archive;
    try {
      // WHY: verify 会逐条校验 CRC，能挡住传输/下载途中损坏的包
      archive = ZipDecoder().decodeBytes(await file.readAsBytes(), verify: true);
    } catch (error) {
      debugPrint('备份解压失败: $error');
      throw const FormatException('备份文件已损坏，无法解压');
    }

    final ArchiveFile? entry = _findBackupEntry(archive);
    if (entry == null) {
      throw const FormatException('不是有效的备份包：缺少 $backupEntryName');
    }

    final String rawJson;
    try {
      rawJson = utf8.decode(entry.readBytes() ?? const <int>[]);
    } catch (error) {
      debugPrint('备份 JSON 解码失败: $error');
      throw const FormatException('备份内容编码异常，无法读取');
    }

    // WHY: 先完整校验再写图片，坏备份不会把图片目录写脏
    parseBackup(rawJson);

    final Directory target = await _resolveImageDirectory();
    final String prefix = DateTime.now().microsecondsSinceEpoch.toString();
    final Map<String, String> saved = <String, String>{};

    for (final ArchiveFile item in archive.files) {
      final String name = item.name.replaceAll('\\', '/');
      if (item.isDirectory || !name.startsWith('$imagesDirName/')) {
        continue;
      }
      final String fileName = _fileName(name.substring(imagesDirName.length + 1));
      final Uint8List? bytes = item.readBytes();
      if (bytes == null || bytes.isEmpty) {
        debugPrint('备份内图片为空，按无图处理: $name');
        continue;
      }
      if (!await target.exists()) {
        await target.create(recursive: true);
      }
      final File out = File('${target.path}/${prefix}_$fileName');
      await out.writeAsBytes(bytes, flush: true);
      saved[name] = out.path;
    }

    final String restored = rewriteImagePaths(
      rawJson,
      (String path) => saved[path] ?? '',
    );
    await repo.importJson(restored);
    final MenuBackup backup = parseBackup(restored);
    debugPrint('备份导入完成：菜谱 ${backup.dishes.length} 道，图片 ${saved.length} 张');
    return backup;
  }

  /// 查找 zip 内的备份 JSON，兼容带顶层目录的包。
  ArchiveFile? _findBackupEntry(Archive archive) {
    for (final ArchiveFile item in archive.files) {
      if (item.isDirectory) {
        continue;
      }
      final String name = item.name.replaceAll('\\', '/');
      if (name == backupEntryName || name.endsWith('/$backupEntryName')) {
        return item;
      }
    }
    return null;
  }

  /// 解析 zip 输出目录。
  Future<Directory> _resolveTempDirectory() async {
    final DirectoryResolver? custom = tempDirectoryResolver;
    if (custom != null) {
      return custom();
    }
    return getTemporaryDirectory();
  }

  /// 解析图片落盘目录。
  Future<Directory> _resolveImageDirectory() async {
    final DirectoryResolver? custom = imageDirectoryResolver;
    if (custom != null) {
      return custom();
    }
    final Directory docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/$imageDirName');
  }

  /// 生成本次导出的时间戳（yyyyMMdd_HHmmss）。
  String _timestamp() {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '_${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}

/// 把备份 JSON 中所有图片路径按 [map] 改写，其余内容原样保留。
///
/// 覆盖菜谱封面与每个步骤的配图；[map] 返回空串表示「没有对应文件」，
/// 该字段会被移除（读取时统一视为无图）。
/// WHY: 导出要把绝对路径换成 zip 内相对路径、导入再换回来，
/// 这段变换不涉及 IO，独立成纯函数才便于单测覆盖。
///
/// @param json 备份 JSON 文本
/// @param map 单个图片路径的映射函数
/// @return 改写后的 JSON 文本
/// @throws FormatException 内容为空、不是合法 JSON 或缺少顶层对象时抛出
String rewriteImagePaths(String json, String Function(String path) map) {
  if (json.trim().isEmpty) {
    throw const FormatException('备份内容为空');
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    throw const FormatException('不是有效的 JSON，请确认备份完整');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('备份格式不正确：缺少顶层对象');
  }

  final Object? dishes = decoded['dishes'];
  if (dishes is List) {
    for (final Object? item in dishes) {
      if (item is Map<String, dynamic>) {
        _rewriteDishImages(item, map);
      }
    }
  }
  return jsonEncode(decoded);
}

/// 改写单道菜谱的封面图与步骤配图。
void _rewriteDishImages(Map<String, dynamic> dish, String Function(String) map) {
  _rewritePathField(dish, map);
  final Object? steps = dish['steps'];
  if (steps is List) {
    for (final Object? step in steps) {
      // WHY: 旧版本步骤是纯字符串数组，没有图片字段，直接跳过
      if (step is Map<String, dynamic>) {
        _rewritePathField(step, map);
      }
    }
  }
}

/// 改写一个对象里的 imagePath 字段，映射为空时移除该字段。
void _rewritePathField(Map<String, dynamic> holder, String Function(String) map) {
  final Object? raw = holder['imagePath'];
  if (raw is! String) {
    return;
  }
  final String path = raw.trim();
  if (path.isEmpty) {
    holder.remove('imagePath');
    return;
  }
  final String next = map(path);
  if (next.isEmpty) {
    holder.remove('imagePath');
  } else {
    holder['imagePath'] = next;
  }
}

/// 取路径中的文件名（兼容 Windows 反斜杠与 posix 斜杠）。
String _fileName(String path) {
  final String normalized = path.replaceAll('\\', '/');
  final int slash = normalized.lastIndexOf('/');
  final String name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
  return name.isEmpty ? 'image' : name;
}

/// 生成 zip 内不重复的图片名，同名不同路径时加序号前缀。
String _archiveImageName(String path, Map<String, File> images) {
  final String base = _fileName(path);
  String name = base;
  int index = 1;
  while (images.containsKey(name) && images[name]!.path != path) {
    name = '${index}_$base';
    index++;
  }
  return name;
}
