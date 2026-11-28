import 'package:flutter/material.dart';

/// 应用色板。
///
/// WHY: 全站颜色收敛到一处，便于对照《06 - 配色方案存档》切换方案，
/// 也保证日间 A / 夜间 C 的语义角色一一对应（primary 对 primary、accent 对 accent）。
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.border,
    required this.text,
    required this.sub,
    required this.primary,
    required this.primaryHover,
    required this.primarySoft,
    required this.onPrimary,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.chip,
    required this.success,
    required this.warning,
    required this.danger,
  });

  /// 页面背景
  final Color bg;

  /// 卡片表面
  final Color surface;

  /// 描边 / 分割线
  final Color border;

  /// 主文字
  final Color text;

  /// 次级文字
  final Color sub;

  /// 主色（按钮、强调）
  final Color primary;

  /// 主色按下态
  final Color primaryHover;

  /// 主色浅底
  final Color primarySoft;

  /// 主色之上的文字
  final Color onPrimary;

  /// AI / 辅助色
  final Color accent;

  /// AI 浅底
  final Color accentSoft;

  /// AI 色之上的文字
  final Color onAccent;

  /// 标签底色
  final Color chip;

  final Color success;
  final Color warning;
  final Color danger;

  /// 方案 A · 暖陶土（日间）
  static const AppPalette light = AppPalette(
    bg: Color(0xFFFFFBF3),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFEFE2D2),
    text: Color(0xFF1F1F1F),
    sub: Color(0xFF8A7B68),
    primary: Color(0xFFC1502E),
    primaryHover: Color(0xFFA6421F),
    primarySoft: Color(0xFFF9E9DF),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFF2F5D50),
    accentSoft: Color(0xFFE7F0EB),
    onAccent: Color(0xFFFFFFFF),
    chip: Color(0xFFF6EFE4),
    success: Color(0xFF3E7C4F),
    warning: Color(0xFFC98A1B),
    danger: Color(0xFFC2402F),
  );

  /// 方案 C · 深焙夜（夜间）
  static const AppPalette dark = AppPalette(
    bg: Color(0xFF1E1E2E),
    surface: Color(0xFF313244),
    border: Color(0xFF45475A),
    text: Color(0xFFCDD6F4),
    sub: Color(0xFFA6ADC8),
    primary: Color(0xFFFAB387),
    primaryHover: Color(0xFFF5A97F),
    primarySoft: Color(0x29FAB387),
    onPrimary: Color(0xFF1E1E2E),
    accent: Color(0xFF94E2D5),
    accentSoft: Color(0x2494E2D5),
    onAccent: Color(0xFF1E1E2E),
    chip: Color(0xFF45475A),
    success: Color(0xFFA6E3A1),
    warning: Color(0xFFF9E2AF),
    danger: Color(0xFFF38BA8),
  );

  @override
  AppPalette copyWith({
    Color? bg,
    Color? surface,
    Color? border,
    Color? text,
    Color? sub,
    Color? primary,
    Color? primaryHover,
    Color? primarySoft,
    Color? onPrimary,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? chip,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return AppPalette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      border: border ?? this.border,
      text: text ?? this.text,
      sub: sub ?? this.sub,
      primary: primary ?? this.primary,
      primaryHover: primaryHover ?? this.primaryHover,
      primarySoft: primarySoft ?? this.primarySoft,
      onPrimary: onPrimary ?? this.onPrimary,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      chip: chip ?? this.chip,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) {
      return this;
    }
    return AppPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      sub: Color.lerp(sub, other.sub, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryHover: Color.lerp(primaryHover, other.primaryHover, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      chip: Color.lerp(chip, other.chip, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}
