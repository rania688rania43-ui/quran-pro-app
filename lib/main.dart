import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/localization/app_lang.dart';
import 'core/services/adhan_scheduler.dart';
import 'core/theme/quran_theme.dart';
import 'core/utils/tajwid_helper.dart';
import 'features/audio_player/audio_service.dart';
import 'features/mushaf/surah_list_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AndroidAlarmManager.initialize();
  } catch (_) {}
  await AppLang.init();
  await AdhanScheduler.init();
  await TajwidHelper.loadRulePrefs();
  try {
    await AudioService.init(
      builder: () => QuranAudioService.instance,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.quranpro.app.channel.audio',
        androidNotificationChannelName: 'Pemutar Murottal Al-Quran',
        androidNotificationOngoing: true,
      ),
    );
  } catch (_) {}
  runApp(const QuranProApp());
}

class QuranProApp extends StatefulWidget {
  const QuranProApp({super.key});

  @override
  State<QuranProApp> createState() => _QuranProAppState();
}

class _QuranProAppState extends State<QuranProApp> with WidgetsBindingObserver {
  int _themeModeIndex = 0; // 0 = Terang Krem, 1 = Sepia, 2 = Gelap

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedTheme();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AdhanScheduler.rescheduleFromSavedLocation();
    }
  }

  Future<void> _loadSavedTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _themeModeIndex = prefs.getInt('theme_mode_index') ?? 0;
    });
  }

  Future<void> _cycleTheme() async {
    final nextIndex = (_themeModeIndex + 1) % 3;
    setState(() => _themeModeIndex = nextIndex);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode_index', nextIndex);
  }

  ThemeData get _activeTheme {
    if (_themeModeIndex == 1) return QuranTheme.sepiaTheme;
    if (_themeModeIndex == 2) return QuranTheme.darkTheme;
    return QuranTheme.lightTheme;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.currentCode,
      builder: (_, langCode, __) {
        return MaterialApp(
          key: ValueKey('app_$langCode'),
          title: AppLang.t('app_title'),
          debugShowCheckedModeBanner: false,
          theme: _activeTheme,
          home: SurahListPage(onToggleTheme: _cycleTheme),
        );
      },
    );
  }
}
