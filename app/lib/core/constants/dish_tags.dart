/// 菜谱标签的统一定义。
///
/// WHY: 标签若完全自由输入，会出现「快手 / 快手的 / 简单快做」等近义分裂，
/// 导致筛选失效；因此编辑页以这些预置标签为主，自定义标签为辅。
const List<String> presetDishTags = <String>[
  '快手',
  '下饭',
  '清淡',
  '孩子爱吃',
  '高蛋白',
  '周末菜',
  '凉菜',
  '微辣',
  '早餐',
  '主食',
];

/// 历史数据里可能出现、但应归并到预置标签的说法。
///
/// WHY: 只做最小必要归并，不猜测用户意图过深的同义词。
const Map<String, String> dishTagAliases = <String, String>{
  '快手菜': '快手',
  '快手的': '快手',
  '简单快做': '快手',
  '下饭菜': '下饭',
  '下饭神器': '下饭',
  '清淡少油': '清淡',
  '孩子喜欢': '孩子爱吃',
};

/// 把任意标签规范化为预置名称（无别名时原样返回并去空白）。
String normalizeDishTag(String tag) {
  final String text = tag.trim();
  return dishTagAliases[text] ?? text;
}
