import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// 菜谱图片的本地存储。
///
/// WHY: 相册原图随时可能被用户删除或迁移，直接存相册路径会导致菜谱图丢失；
/// 因此选完立刻复制一份到应用私有目录，菜谱只引用这份副本。
class ImageStore {
  ImageStore._();

  /// 图片子目录名。
  static const String _dirName = 'dish_images';

  /// 统一压缩上限，兼顾清晰度与包体积。
  static const int _maxWidth = 1600;
  static const int _quality = 85;

  /// 从相册或相机取一张图并落盘，返回应用内路径；用户取消或失败返回 null。
  ///
  /// @param source 图片来源（相册 / 相机）
  /// @return 已复制到应用目录的文件路径，取消或异常时为 null
  static Future<String?> pickAndSave({required ImageSource source}) async {
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: _maxWidth.toDouble(),
        imageQuality: _quality,
      );
      if (picked == null) {
        return null;
      }
      final Directory docs = await getApplicationDocumentsDirectory();
      final Directory target = Directory('${docs.path}/$_dirName');
      if (!await target.exists()) {
        await target.create(recursive: true);
      }
      final String name = 'img_${DateTime.now().microsecondsSinceEpoch}.jpg';
      final File copied = await File(picked.path).copy('${target.path}/$name');
      // WHY: 极端情况下 copy 出 0 字节文件（权限/空间不足），校验后当作失败
      if (await copied.length() == 0) {
        await copied.delete();
        return null;
      }
      return copied.path;
    } catch (error) {
      debugPrint('图片保存失败: $error');
      return null;
    }
  }

  /// 删除应用目录内的图片；非本应用路径（如换机导入残留）直接忽略。
  ///
  /// @param path 图片路径
  static Future<void> remove(String? path) async {
    if (path == null || path.isEmpty || !path.contains(_dirName)) {
      return;
    }
    try {
      final File file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (error) {
      debugPrint('图片删除失败: $error');
    }
  }

  /// 判断图片文件当前是否真实存在（换机导入后路径会失效）。
  ///
  /// @param path 图片路径
  /// @return 文件存在返回 true
  static bool existsSync(String? path) {
    if (path == null || path.isEmpty) {
      return false;
    }
    return File(path).existsSync();
  }
}
