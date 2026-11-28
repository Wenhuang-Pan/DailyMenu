import 'package:flutter/material.dart';

import 'app_palette.dart';

/// 主题构建：把 [AppPalette] 翻译成 Material 3 的 [ThemeData]。
class AppTheme {
  const AppTheme._();

  /// 日间主题（方案 A · 暖陶土）
  static ThemeData light() => _build(AppPalette.light, Brightness.light);

  /// 夜间主题（方案 C · 深焙夜）
  static ThemeData dark() => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      secondary: p.accent,
      onSecondary: p.onAccent,
      error: p.danger,
      onError: brightness == Brightness.light ? Colors.white : const Color(0xFF1E1E2E),
      surface: p.surface,
      onSurface: p.text,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      extensions: <ThemeExtension<dynamic>>[p],
      textTheme: TextTheme(
        headlineSmall: TextStyle(
          fontFamily: 'Noto Serif SC',
          fontFamilyFallback: const <String>['Songti SC', 'Source Han Serif SC', 'serif'],
          fontSize: 24,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: p.text,
        ),
        titleMedium: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600, color: p.text),
        titleSmall: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: p.text),
        bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: p.text),
        bodySmall: TextStyle(fontSize: 12, height: 1.5, color: p.sub),
        labelSmall: TextStyle(fontSize: 11, height: 1.4, color: p.sub),
      ),
      dividerColor: p.border,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.text,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.primarySoft,
        height: 64,
        labelTextStyle: WidgetStatePropertyAll<TextStyle>(TextStyle(fontSize: 11, color: p.sub)),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
          (Set<WidgetState> states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? p.primary : p.sub,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) => states.contains(WidgetState.selected) ? p.primary : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll<Color>(p.onPrimary),
        side: BorderSide(color: p.border, width: 1.4),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.text,
        contentTextStyle: TextStyle(color: p.bg, fontSize: 13),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// 便捷读取当前色板。
extension PaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
