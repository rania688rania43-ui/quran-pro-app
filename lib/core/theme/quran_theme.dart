import 'package:flutter/material.dart';

class QuranTheme {
  static final ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFAF8F5),
    primaryColor: const Color(0xFF1B5E20),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFFAF8F5),
      foregroundColor: Color(0xFF1A1A1A),
      elevation: 0,
    ),
  );

  static final ThemeData sepiaTheme = ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF4ECD8),
    primaryColor: const Color(0xFF5D4037),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF4ECD8),
      foregroundColor: Color(0xFF3E2723),
      elevation: 0,
    ),
  );

  static final ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF000000),
    primaryColor: const Color(0xFF4CAF50),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF000000),
      foregroundColor: Color(0xFFE0E0E0),
      elevation: 0,
    ),
  );
}
