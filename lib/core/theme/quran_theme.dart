import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QuranTheme {
  static const Color defaultBrandColor = Color(0xFF6D7D68);

  static final ValueNotifier<Color> primaryNotifier = ValueNotifier<Color>(defaultBrandColor);

  static Color darkerFrame(Color brand) => Color.lerp(brand, Colors.black, 0.18)!;

  static Future<void> init() async {
    primaryNotifier.value = defaultBrandColor;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('app_primary_color');
  }

  static ThemeData buildLightTheme(Color brand) => ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFAF8F5),
    primaryColor: brand,
    colorScheme: ColorScheme.light(primary: brand, secondary: brand),
    appBarTheme: AppBarTheme(
      backgroundColor: darkerFrame(brand),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );

  static ThemeData buildSepiaTheme(Color brand) => ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF4ECD8),
    primaryColor: brand,
    colorScheme: ColorScheme.light(primary: brand, secondary: brand),
    appBarTheme: AppBarTheme(
      backgroundColor: darkerFrame(brand),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );

  static ThemeData buildDarkTheme(Color brand) => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF0A0A0A),
    primaryColor: const Color(0xFFEAEAEA),
    cardColor: const Color(0xFF171717),
    dialogBackgroundColor: const Color(0xFF1C1C1C),
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFFEAEAEA),
      onPrimary: Color(0xFF111111),
      secondary: Color(0xFFBDBDBD),
      surface: Color(0xFF171717),
      onSurface: Color(0xFFF5F5F5),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: const Color(0xFFEAEAEA)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF2E2E2E),
        foregroundColor: Colors.white,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF141414),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );
}
