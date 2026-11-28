import 'package:lpinyin/lpinyin.dart';

/// 拼音检索工具。
///
/// WHY: 中文用户习惯用首字母找东西（xhs → 西红柿鸡蛋面），
/// 因此搜索除了中文包含，还要支持全拼与首字母。
///
/// 转换结果按文本缓存，避免每次输入都重新转拼音（家庭规模数百条也需要）。
final Map<String, String> _fullPinyinCache = <String, String>{};
final Map<String, String> _initialsCache = <String, String>{};

String _fullPinyin(String text) {
  return _fullPinyinCache.putIfAbsent(
    text,
    () => PinyinHelper.getPinyinE(
      text,
      separator: '',
      defPinyin: '',
    ).toLowerCase(),
  );
}

String _initials(String text) {
  return _initialsCache.putIfAbsent(
    text,
    () => PinyinHelper.getShortPinyin(text).toLowerCase(),
  );
}

/// 判断 [text] 是否命中查询词。
///
/// 命中条件（满足其一即可）：中文包含、全拼包含、拼音首字母包含。
bool matchesPinyin(String text, String query) {
  final String q = query.trim().toLowerCase();
  if (q.isEmpty) {
    return true;
  }
  if (text.toLowerCase().contains(q)) {
    return true;
  }
  // WHY: 纯数字/符号查询没必要做拼音转换，直接判定未命中
  if (!RegExp(r'[a-z]').hasMatch(q)) {
    return false;
  }
  return _fullPinyin(text).contains(q) || _initials(text).contains(q);
}
