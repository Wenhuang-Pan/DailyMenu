import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// 检查更新结果。
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.notes,
  });

  /// 最新版本号，已去掉 tag 前缀 v。
  final String version;

  /// 下载地址：优先 APK 直链，找不到时回退 Release 页面。
  final String downloadUrl;

  /// 更新说明（GitHub Release body）。
  final String notes;
}

/// 发布仓库，与 Release 地址保持一致。
const String updateRepoOwner = 'Wenhuang-Pan';
const String updateRepoName = 'DailyMenu';

final Uri _latestReleaseUri = Uri.parse(
  'https://api.github.com/repos/$updateRepoOwner/$updateRepoName/releases/latest',
);
final Uri _releasePageUri = Uri.parse(
  'https://github.com/$updateRepoOwner/$updateRepoName/releases/latest',
);

List<int> _versionSegments(String version) {
  return version
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split(RegExp(r'[.+-]'))
      .map((String e) => int.tryParse(e) ?? 0)
      .toList();
}

/// 比较两个版本号，返回正数表示 [a] 更新。
///
/// WHY: 字符串比较会把 1.10.0 判定为小于 1.9.0，必须分段按整数比较。
int compareVersions(String a, String b) {
  final List<int> left = _versionSegments(a);
  final List<int> right = _versionSegments(b);
  final int length = left.length > right.length ? left.length : right.length;
  for (int i = 0; i < length; i++) {
    final int l = i < left.length ? left[i] : 0;
    final int r = i < right.length ? right[i] : 0;
    if (l != r) {
      return l.compareTo(r);
    }
  }
  return 0;
}

/// 解析 GitHub `releases/latest` 响应；草稿、预发布或缺少 tag 时返回 null。
///
/// 纯函数，便于单测覆盖各种异常响应。
UpdateInfo? parseLatestRelease(Map<String, dynamic> json) {
  if (json['draft'] == true || json['prerelease'] == true) {
    return null;
  }
  final String tag = (json['tag_name'] as String? ?? '').trim();
  if (tag.isEmpty) {
    return null;
  }

  String downloadUrl = _releasePageUri.toString();
  final dynamic assets = json['assets'];
  if (assets is List) {
    for (final dynamic asset in assets) {
      if (asset is! Map<String, dynamic>) {
        continue;
      }
      final String name = (asset['name'] as String? ?? '').toLowerCase();
      final String url = asset['browser_download_url'] as String? ?? '';
      if (name.endsWith('.apk') && url.isNotEmpty) {
        downloadUrl = url;
        break;
      }
    }
  }

  return UpdateInfo(
    version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
    downloadUrl: downloadUrl,
    notes: (json['body'] as String? ?? '').trim(),
  );
}

/// 是否需要提示更新：远端更高且没有被用户忽略过。
///
/// WHY: 忽略与版本比较单独抽成纯函数，便于单测覆盖「同版本 / 低版本 / 已忽略」。
bool shouldPromptUpdate({
  required String latest,
  required String current,
  String? skippedVersion,
}) {
  if (compareVersions(latest, current) <= 0) {
    return false;
  }
  if (skippedVersion != null && skippedVersion.isNotEmpty) {
    if (compareVersions(latest, skippedVersion) == 0) {
      return false;
    }
  }
  return true;
}

/// 检查更新。
class UpdateService {
  UpdateService._();

  static String _currentVersion = '';

  /// 读取本机版本号（来自 pubspec，经 package_info_plus），失败返回空串。
  static Future<String> currentVersion() async {
    if (_currentVersion.isNotEmpty) {
      return _currentVersion;
    }
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      _currentVersion = info.version;
    } catch (_) {
      // WHY: 桌面/测试环境可能没有平台实现，读不到版本时按"无法检查"处理
      _currentVersion = '';
    }
    return _currentVersion;
  }

  /// 返回可用的新版本；无更新、已忽略、网络失败都返回 null。
  static Future<UpdateInfo?> check({String? skippedVersion}) async {
    final String current = await currentVersion();
    if (current.isEmpty) {
      return null;
    }

    try {
      final http.Response response = await http
          .get(
            _latestReleaseUri,
            headers: <String, String>{'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        return null;
      }
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final UpdateInfo? latest = parseLatestRelease(decoded);
      if (latest == null) {
        return null;
      }
      if (!shouldPromptUpdate(
        latest: latest.version,
        current: current,
        skippedVersion: skippedVersion,
      )) {
        return null;
      }
      return latest;
    } catch (_) {
      // WHY: 检查更新是后台增强能力，网络异常不应打断任何主流程
      return null;
    }
  }
}
