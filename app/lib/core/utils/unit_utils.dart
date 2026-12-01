/// 单位归一。
///
/// WHY: 购物清单按「食材 + 单位」合并时，`500克` 与 `0.5kg` 会被当成两项；
/// 先统一别名与可换算单位，才能正确累加。不同量纲（个 / g）不做臆测换算，
/// 由调用方并列展示，避免给出错误采购量。
({double amount, String unit}) normalizeQuantity(double amount, String unit) {
  final String u = unit.trim().toLowerCase();

  switch (u) {
    case '克':
    case 'g':
      return (amount: amount, unit: 'g');
    case '千克':
    case '公斤':
    case 'kg':
      return (amount: amount * 1000, unit: 'g');
    case '斤':
      return (amount: amount * 500, unit: 'g');
    case '毫升':
    case 'ml':
      return (amount: amount, unit: 'ml');
    case '升':
    case 'l':
      return (amount: amount * 1000, unit: 'ml');
    case '汤匙':
    case '大勺':
      return (amount: amount, unit: '勺');
    case '只':
    case '颗':
    case '棵':
      return (amount: amount, unit: '个');
    default:
      return (amount: amount, unit: unit.trim());
  }
}

/// 菜谱食材用量的基准人数。
///
/// WHY: 购物清单按 `servings / 3` 放大，详情页换算必须用同一基准，
/// 否则同一道菜在菜谱页与购物清单上会给出两个数量。
const int kDishBaseServings = 3;

/// 菜谱食材可选人数下限。
const int kDishMinServings = 1;

/// 菜谱食材可选人数上限。
const int kDishMaxServings = 8;

/// 按人数换算菜谱食材用量（纯函数，3 人份为基准）。
///
/// WHY: 菜谱录入的用量固定按 3 人份记，烹饪前要按实际吃饭人数折算；
/// 与购物清单的 `servings / 3` 系数保持完全一致。
///
/// @param amount 原始用量，以 3 人份为基准
/// @param servings 目标人数；小于 1 时按基准 3 人份返回，大于上限时收敛到上限
/// @return 换算后的用量，未做四舍五入，展示时再由格式化函数保留一位小数
double scaleDishAmount(double amount, int servings) {
  final int target = servings < kDishMinServings
      ? kDishBaseServings
      : (servings > kDishMaxServings ? kDishMaxServings : servings);
  return amount * target / kDishBaseServings;
}
