import 'package:flutter/material.dart';
import 'core/theme/quran_theme.dart';
import 'features/mushaf/surah_list_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QuranProApp());
}

class QuranProApp extends StatefulWidget {
  const QuranProApp({super.key});

  @override
  State<QuranProApp> createState() => _QuranProAppState();
}

class _QuranProAppState extends State<QuranProApp> {
  int _themeIndex = 0;

  void _cycleTheme() {
    setState(() {
      _themeIndex = (_themeIndex + 1) % 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themes = [
      QuranTheme.lightTheme,
      QuranTheme.sepiaTheme,
      QuranTheme.darkTheme,
    ];

    return MaterialApp(
      title: 'Al-Qur\'an Digital',
      debugShowCheckedModeBanner: false,
      theme: themes[_themeIndex],
      home: SurahListPage(onToggleTheme: _cycleTheme),
    );
  }
}
