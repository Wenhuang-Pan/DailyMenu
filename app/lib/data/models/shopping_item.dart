import 'package:flutter/foundation.dart';

/// 格式化数量：整数不显示小数点，其余保留一位。
String formatAmount(double value) {
  if (value == value.roundToDouble()) {
    return value.round().toString();
  }
  return value.toStringAsFixed(1);
}

/// 同一食材的一个数量片段，如「2 个」「300 g」。
@immutable
class ShoppingQuantity {
  const ShoppingQuantity({required this.amount, required this.unit});

  final double amount;
  final String unit;

  String get label => '${formatAmount(amount)}$unit';
}

/// 手动添加的购物项（纸巾、水果、垃圾袋这类不来自菜谱的东西）。
///
/// WHY: 手动项是用户按生活需要临时补的，和菜单份量无关，
/// 因此数量固定不乘「servings / 3」的换算系数，存档里也只记原始数量。
@immutable
class ManualShoppingItem {
  const ManualShoppingItem({
    required this.name,
    required this.amount,
    required this.unit,
  });

  /// 物品名（已 trim，非空）。
  final String name;

  /// 数量（已做单位归一，恒为正数）。
  final double amount;

  /// 单位（已做单位归一，如 g / ml / 个 / 包）。
  final String unit;

  /// 序列化为设置存档中的一条记录。
  ///
  /// @return 仅含 name / amount / unit 的 JSON 映射
  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'amount': amount,
        'unit': unit,
      };

  /// 从设置存档解析一条手动项，脏数据一律丢弃而不是抛异常。
  ///
  /// @param raw 存档里的一条记录，类型未知
  /// @return 合法记录；名称为空或数量非正时返回 null
  static ManualShoppingItem? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      return null;
    }
    final Object? rawName = raw['name'];
    final Object? rawAmount = raw['amount'];
    final Object? rawUnit = raw['unit'];
    if (rawName is! String || rawAmount is! num || rawUnit is! String) {
      return null;
    }
    final String name = rawName.trim();
    final double amount = rawAmount.toDouble();
    if (name.isEmpty || amount <= 0 || amount.isNaN) {
      return null;
    }
    return ManualShoppingItem(name: name, amount: amount, unit: rawUnit.trim());
  }
}

/// 购物清单条目：一个食材名对应一个或多个数量片段。
///
/// WHY: 番茄既可能按「个」买也可能按「g」买，两者无法安全换算，
/// 因此合并成一行并列展示（2个 + 300g），而不是拆成两行或臆造换算。
@immutable
class ShoppingItem {
  const ShoppingItem({
    required this.name,
    required this.parts,
    this.checked = false,
  });

  final String name;
  final List<ShoppingQuantity> parts;
  final bool checked;

  /// 以食材名作为唯一键，勾选状态随之迁移
  String get key => name;

  String get amountLabel => parts.map((ShoppingQuantity p) => p.label).join(' + ');
}
