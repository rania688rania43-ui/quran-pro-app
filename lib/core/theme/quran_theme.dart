import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QuranTheme {
  static const Color defaultBrandColor = Color(0xFF6D7D68);

  static const List<Map<String, dynamic>> paletteOptions = [
    {'id': 'olive_sage', 'name': 'Olive Sage', 'color': Color(0xFF6D7D68)},
    {'id': 'verdant', 'name': 'Verdant Olive', 'color': Color(0xFF54583E)},
    {'id': 'emerald', 'name': 'Emerald Klasik', 'color': Color(0xFF1E5641)},
    {'id': 'royal_teal', 'name': 'Royal Teal', 'color': Color(0xFF0F6E6E)},
    {'id': 'deep_moss', 'name': 'Deep Moss', 'color': Color(0xFF4A5946)},
    {'id': 'deep_olive', 'name': 'Deep Olive', 'color': Color(0xFF4A5228)},
    {'id': 'olive_green', 'name': 'Olive Green', 'color': Color(0xFF6B7340)},
    {'id': 'tree_bark', 'name': 'Tree Bark', 'color': Color(0xFF343524)},
  ];

  static final ValueNotifier<Color> primaryNotifier = ValueNotifier<Color>(defaultBrandColor);

  static Color darkerFrame(Color brand) => Color.lerp(brand, Colors.black, 0.18)!;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedVal = prefs.getInt('app_primary_color');
    if (savedVal != null) {
      primaryNotifier.value = Color(savedVal);
    }
  }

  static Future<void> setPrimaryColor(Color color) async {
    primaryNotifier.value = color;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('app_primary_color', color.value);
  }

  static Future<void> resetPrimaryColor() async {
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
