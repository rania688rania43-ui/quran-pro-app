import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/localization/app_lang.dart';
import 'core/services/adhan_scheduler.dart';
import 'core/theme/quran_theme.dart';
import 'core/utils/tajwid_helper.dart';
import 'features/audio_player/audio_service.dart';
import 'features/info/app_info_page.dart';
import 'features/mushaf/surah_list_page.dart';

@pragma('vm:entry-point')
Future<void> playAdhanFromNotification(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final isSubuh = args.isNotEmpty && args.first == 'subuh';
  await AdhanScheduler.playFullAdhanAudio(isSubuh: isSubuh);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await QuranTheme.init();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    systemNavigationBarColor: QuranTheme.darkerFrame(QuranTheme.primaryNotifier.value),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await AppLang.init();
  await TajwidHelper.loadRulePrefs();
  final prefs = await SharedPreferences.getInstance();
  final accepted = prefs.getBool('privacy_accepted_v1') ?? false;
  runApp(QuranProApp(initialAccepted: accepted));
}

class QuranProApp extends StatefulWidget {
  final bool initialAccepted;
  const QuranProApp({super.key, required this.initialAccepted});

  @override
  State<QuranProApp> createState() => _QuranProAppState();
}

class _QuranProAppState extends State<QuranProApp> with WidgetsBindingObserver {
  int _themeModeIndex = 1;
  late bool _privacyAccepted;

  @override
  void initState() {
    super.initState();
    _privacyAccepted = widget.initialAccepted;
    WidgetsBinding.instance.addObserver(this);
    _loadSavedTheme();
    _initBackgroundServices();
  }

  Future<void> _initBackgroundServices() async {
    try {
      await AdhanScheduler.init();
    } catch (_) {}
    try {
      await AudioService.init(
        builder: () => QuranAudioService.instance,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.quranpro.app.channel.audio',
          androidNotificationChannelName: 'Pemutar Murottal Al-Quran',
          androidNotificationOngoing: true,
        ),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AdhanScheduler.rescheduleFromSavedLocation();
    }
  }

  Future<void> _loadSavedTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _themeModeIndex = prefs.getInt('theme_mode_index') ?? 1;
    });
  }

  Future<void> _cycleTheme() async {
    final nextIndex = _themeModeIndex == 1 ? 0 : (_themeModeIndex == 0 ? 2 : 1);
    setState(() => _themeModeIndex = nextIndex);
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      systemNavigationBarColor: nextIndex == 2 ? const Color(0xFF141414) : QuranTheme.darkerFrame(QuranTheme.primaryNotifier.value),
      systemNavigationBarIconBrightness: Brightness.light,
    ));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode_index', nextIndex);
  }

  ThemeData _buildActiveTheme(Color brand) {
    if (_themeModeIndex == 1) return QuranTheme.buildSepiaTheme(brand);
    if (_themeModeIndex == 2) return QuranTheme.buildDarkTheme(brand);
    return QuranTheme.buildLightTheme(brand);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: QuranTheme.primaryNotifier,
      builder: (_, brandColor, __) {
        return ValueListenableBuilder<String>(
          valueListenable: AppLang.currentCode,
          builder: (_, langCode, __) {
            return MaterialApp(
              key: ValueKey('app_$langCode'),
              title: AppLang.t('app_title'),
              debugShowCheckedModeBanner: false,
              theme: _buildActiveTheme(brandColor),
              home: _privacyAccepted
                  ? SurahListPage(onToggleTheme: _cycleTheme)
                  : _WelcomePrivacyScreen(
                      onAccepted: () async {
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool('privacy_accepted_v1', true);
                        if (mounted) setState(() => _privacyAccepted = true);
                      },
                    ),
            );
          },
        );
      },
    );
  }
}

class _WelcomePrivacyScreen extends StatelessWidget {
  final VoidCallback onAccepted;
  const _WelcomePrivacyScreen({required this.onAccepted});

  @override
  Widget build(BuildContext context) {
    const darkGreen = Color(0xFF1E5641);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 16),
              const Text(
                'Selamat Datang',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: 0.3),
              ),
              Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      'assets/app_icon.png',
                      width: 112,
                      height: 112,
                      errorBuilder: (_, __, ___) => Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(color: darkGreen, borderRadius: BorderRadius.circular(24)),
                        child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 54),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Icon(Icons.lock_rounded, color: Colors.grey, size: 28),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Dengan menggunakan aplikasi ini Anda setuju dengan ',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13.5, height: 1.5, color: Colors.black54),
                      ),
                      InkWell(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppInfoPage())),
                        child: const Text(
                          'Kebijakan Privasi',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: darkGreen),
                        ),
                      ),
                      const Text(
                        ' aplikasi Quran Pintar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13.5, height: 1.5, color: Colors.black54),
                      ),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF233240),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                  ),
                  onPressed: onAccepted,
                  icon: const SizedBox.shrink(),
                  label: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('SETUJU & LANJUT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, letterSpacing: 0.8)),
                      SizedBox(width: 10),
                      Icon(Icons.arrow_forward_rounded, size: 19),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
