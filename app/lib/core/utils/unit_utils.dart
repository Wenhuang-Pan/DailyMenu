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
