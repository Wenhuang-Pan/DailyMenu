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
