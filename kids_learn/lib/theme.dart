import 'package:flutter/material.dart';

/// 护眼配色：米白背景 + 柔和主色，圆角卡片，适合儿童阅读。
class AppTheme {
  static const bg = Color(0xFFF7F5EF);        // 米白护眼背景
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFF534AB7);   // 柔和紫
  static const primarySoft = Color(0xFFEEEDFE);
  static const accentGreen = Color(0xFF0F6E56);
  static const accentGreenSoft = Color(0xFFE1F5EE);
  static const accentCoral = Color(0xFF993C1D);
  static const accentCoralSoft = Color(0xFFFAECE7);
  static const textMain = Color(0xFF2C2C2A);
  static const textMuted = Color(0xFF5F5E5A);

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primary,
          surface: surface,
        ),
        scaffoldBackgroundColor: bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          foregroundColor: textMain,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w500, color: textMain),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: surface,
          indicatorColor: primarySoft,
        ),
      );

  /// 十六进制字符串转 Color（科目自定义色）
  static Color fromHex(String hex) {
    final v = hex.replaceAll('#', '');
    return Color(int.parse('FF$v', radix: 16));
  }
}
