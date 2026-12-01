/// 购物清单分类。
///
/// WHY: 菜市场是按品类分区的，清单按类别分组后可以一个摊位买齐，
/// 少走回头路；分类因此必须由食材名稳定推导，不能依赖菜谱上的分类字段
/// （同一个「番茄」会出现在荤菜、汤羹里）。
enum ShoppingCategory {
  vegetable('蔬菜'),
  meat('肉禽'),
  seafood('水产'),
  eggDairy('蛋奶豆'),
  staple('主食米面'),
  seasoning('调料干货'),
  other('其他');

  const ShoppingCategory(this.label);

  /// 分组标题使用的中文名。
  final String label;
}

/// 分类关键词表：食材名「包含」任一关键词即归入该分类。
///
/// WHY: 关键词全部写在一处，新增食材只需补一行，不用改匹配逻辑；
/// 末尾的「其他」不配关键词，作为兜底分类由 [categorizeShopping] 返回。
const Map<ShoppingCategory, List<String>> shoppingCategoryKeywords =
    <ShoppingCategory, List<String>>{
  ShoppingCategory.vegetable: <String>[
    '白菜',
    '娃娃菜',
    '菠菜',
    '生菜',
    '青菜',
    '芹菜',
    '韭菜',
    '香菜',
    '花菜',
    '西兰花',
    '菜心',
    '油麦菜',
    '空心菜',
    '土豆',
    '番茄',
    '西红柿',
    '胡萝卜',
    '白萝卜',
    '萝卜',
    '茄子',
    '黄瓜',
    '冬瓜',
    '南瓜',
    '苦瓜',
    '丝瓜',
    '西葫芦',
    '辣椒',
    // WHY: 「小米辣」「玉米」都含「米」，必须比主食的「米」「小米」更长才会优先命中蔬菜
    '小米辣',
    '玉米',
    '青椒',
    '彩椒',
    '尖椒',
    '洋葱',
    '蒜',
    '姜',
    '葱',
    '豆芽',
    '豆角',
    '四季豆',
    '荷兰豆',
    '豌豆',
    '香菇',
    '蘑菇',
    '木耳',
    '山药',
    '莲藕',
    '藕',
    '竹笋',
    '莴笋',
    '秋葵',
  ],
  ShoppingCategory.meat: <String>[
    '猪肉',
    '五花肉',
    '肉末',
    '肉丝',
    '肉片',
    '牛肉',
    '牛腩',
    '牛排',
    '羊肉',
    '鸡肉',
    '鸡翅',
    '鸡腿',
    '鸡胸',
    '鸡爪',
    '排骨',
    '猪蹄',
    '猪肝',
    '火腿',
    '培根',
    '香肠',
    '腊肉',
    '里脊',
    '鸡',
    '鸭',
  ],
  ShoppingCategory.seafood: <String>[
    '鱼',
    '虾',
    '蟹',
    '贝',
    '海带',
    // WHY: 「紫菜」比「菜」类关键词长，按最长优先归到水产而不是蔬菜
    '紫菜',
    '蛤蜊',
    '海参',
    '海米',
  ],
  ShoppingCategory.eggDairy: <String>[
    '鸡蛋',
    '鸭蛋',
    '鹅蛋',
    '鹌鹑蛋',
    '牛奶',
    '酸奶',
    '奶酪',
    '黄油',
    '淡奶油',
    '豆腐',
    '豆干',
    '豆皮',
    '腐竹',
    '豆浆',
    '黄豆',
    '蛋',
  ],
  ShoppingCategory.staple: <String>[
    '大米',
    '小米',
    '糯米',
    '米',
    '面粉',
    '挂面',
    '面条',
    '意面',
    '面包',
    '粉丝',
    '米粉',
    '馒头',
    '年糕',
    '饺子皮',
    '馄饨皮',
    '面',
  ],
  ShoppingCategory.seasoning: <String>[
    '盐',
    '糖',
    '白糖',
    '红糖',
    '冰糖',
    '酱油',
    '生抽',
    '老抽',
    '醋',
    '料酒',
    '黄酒',
    '蚝油',
    '花椒',
    '八角',
    '桂皮',
    '香叶',
    '淀粉',
    '食用油',
    '橄榄油',
    '香油',
    '色拉油',
    // WHY: 「辣椒面」「番茄酱」比蔬菜的「辣椒」「番茄」更长，按最长优先归到调料
    '辣椒面',
    '辣椒粉',
    '番茄酱',
    '胡椒粉',
    '花椒粉',
    '五香粉',
    '孜然',
    '咖喱',
    '味精',
    '鸡精',
    '豆瓣酱',
    '甜面酱',
    '芝麻',
    '蜂蜜',
  ],
};

/// 关键词与分类的配对。
class _ShoppingKeyword {
  const _ShoppingKeyword(this.keyword, this.category);

  final String keyword;
  final ShoppingCategory category;
}

/// 扁平化的关键词索引，按关键词长度倒序（懒加载，只构建一次）。
///
/// WHY: 每次采购要判断上百个食材，把长关键词排前面做一次顺序扫描，
/// 比在每个分类里重复扫描更快，也天然实现「最长关键词优先」。
final List<_ShoppingKeyword> _keywordIndex = _buildKeywordIndex();

List<_ShoppingKeyword> _buildKeywordIndex() {
  final List<_ShoppingKeyword> rules = <_ShoppingKeyword>[];
  for (final MapEntry<ShoppingCategory, List<String>> entry
      in shoppingCategoryKeywords.entries) {
    for (final String keyword in entry.value) {
      rules.add(_ShoppingKeyword(keyword, entry.key));
    }
  }
  rules.sort((_ShoppingKeyword a, _ShoppingKeyword b) {
    final int byLength = b.keyword.length.compareTo(a.keyword.length);
    // WHY: sort 不保证稳定，长度相同时用关键词字典序兜底，保证同一输入永远归同一类
    return byLength != 0 ? byLength : a.keyword.compareTo(b.keyword);
  });
  return List<_ShoppingKeyword>.unmodifiable(rules);
}

/// 根据食材名推断购物分类。
///
/// 采用「包含」匹配，且最长关键词优先：例如「鸡蛋」命中的是长度为 2 的
/// 「鸡蛋」，归入蛋奶豆，而不会被长度为 1 的「鸡」抢先归到肉禽。
/// 关键词索引只构建一次，调用时复杂度 O(k * n)，k 为关键词数、n 为名称长度。
///
/// @param name 食材名或用户手动输入的物品名，允许首尾空格
/// @return 命中的分类；未命中任何关键词时返回 [ShoppingCategory.other]
ShoppingCategory categorizeShopping(String name) {
  final String text = name.trim();
  if (text.isEmpty) {
    return ShoppingCategory.other;
  }
  for (final _ShoppingKeyword rule in _keywordIndex) {
    if (text.contains(rule.keyword)) {
      return rule.category;
    }
  }
  return ShoppingCategory.other;
}
