import 'package:flutter/material.dart';

class AppTheme {
  // Warna Utama (Hijau Zamrud Klasik)
  static const Color primaryGreen = Color(0xFF1B5E20);
  static const Color accentGold = Color(0xFFC59B27);

  // 1. Tema Terang (Light Mode)
  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFAFAFA),
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryGreen,
      brightness: Brightness.light,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFFAFAFA),
      foregroundColor: Color(0xFF1C1C1C),
      elevation: 0,
    ),
  );

  // 2. Tema Gelap OLED (Nyaman dibaca malam hari & hemat baterai iPhone)
  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF000000),
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryGreen,
      brightness: Brightness.dark,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF000000),
      foregroundColor: Color(0xFFEAEAEA),
      elevation: 0,
    ),
  );

  // 3. Tema Sepia (Menyerupai kertas mushaf cetak agar mata tidak cepat lelah)
  static ThemeData sepiaTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF4ECD8),
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF5D4037),
      brightness: Brightness.light,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF4ECD8),
      foregroundColor: Color(0xFF3E2723),
      elevation: 0,
    ),
  );
}
