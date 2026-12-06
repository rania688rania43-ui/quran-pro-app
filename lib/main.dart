import 'package:flutter/material.dart';
import 'core/constants/app_theme.dart';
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
  // 0 = Terang, 1 = Sepia (Kertas Mushaf), 2 = Gelap OLED
  int _themeIndex = 0;

  void _cycleTheme() {
    setState(() {
      _themeIndex = (_themeIndex + 1) % 3;
    });
  }

  ThemeData get _currentTheme {
    switch (_themeIndex) {
      case 1:
        return AppTheme.sepiaTheme;
      case 2:
        return AppTheme.darkTheme;
      default:
        return AppTheme.lightTheme;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Al-Qur\'an Digital',
      debugShowCheckedModeBanner: false,
      theme: _currentTheme,
      home: SurahListPage(onToggleTheme: _cycleTheme),
    );
  }
}
