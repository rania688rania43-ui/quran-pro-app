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
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:adhan/adhan.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../localization/app_lang.dart';

@pragma('vm:entry-point')
Future<void> backgroundAdhanAlarmCallback(int id) async {
  WidgetsFlutterBinding.ensureInitialized();
  final isSubuh = (id % 10) == 1;
  final prefs = await SharedPreferences.getInstance();
  final keyName = switch (id % 10) {
    1 => 'Subuh',
    2 => 'Dzuhur',
    3 => 'Ashar',
    4 => 'Maghrib',
    _ => 'Isya',
  };
  final mode = prefs.getString('prayer_mode_$keyName') ?? 'adzan';
  if (mode == 'adzan') {
    await AdhanScheduler.playFullAdhanAudio(isSubuh: isSubuh);
  }
}

class AdhanScheduler {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static final AudioPlayer _bgAdhanPlayer = AudioPlayer();
  static Timer? _alarmWatchdogTimer;
  static String _lastTriggeredKey = '';

  static const String _chAdzanReg = 'adhan_v9_reguler';
  static const String _chAdzanSubuh = 'adhan_v9_subuh';
  static const String _chAlarm = 'adhan_v9_alarm';
  static const String _chSilent = 'adhan_v9_silent';

  static String _detectLocalTzName() {
    final offsetHours = DateTime.now().timeZoneOffset.inHours;
    if (offsetHours == 8) return 'Asia/Makassar';
    if (offsetHours == 9) return 'Asia/Jayapura';
    return 'Asia/Jakarta';
  }

  static Future<void> playFullAdhanAudio({bool isSubuh = false}) async {
    try {
      await _bgAdhanPlayer.stop();
      await _bgAdhanPlayer.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: true,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.alarm,
          audioFocus: AndroidAudioFocus.gain,
        ),
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
      ));
      await _bgAdhanPlayer.setReleaseMode(ReleaseMode.stop);
      await _bgAdhanPlayer.setVolume(1.0);
      final file = isSubuh ? 'audio/adzan_subuh.mp3' : 'audio/adzan_reguler.mp3';
      await _bgAdhanPlayer.play(AssetSource(file));
    } catch (_) {}
  }

  static Future<void> stopFullAdhanAudio() async {
    try {
      await _bgAdhanPlayer.stop();
    } catch (_) {}
  }
  static Future<void> init() async {
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(_detectLocalTzName()));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _notifications.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
      onDidReceiveNotificationResponse: (details) async {
        await stopFullAdhanAudio();
      },
    );

    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.requestNotificationsPermission();
      await Future.delayed(const Duration(milliseconds: 500));
      await androidPlugin.requestExactAlarmsPermission();

      await androidPlugin.createNotificationChannel(const AndroidNotificationChannel(
        _chAdzanReg,
        'Adzan Waktu Shalat',
        description: 'Suara adzan otomatis saat masuk waktu shalat',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('adzan_reguler'),
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ));
      await androidPlugin.createNotificationChannel(const AndroidNotificationChannel(
        _chAdzanSubuh,
        'Adzan Shalat Subuh',
        description: 'Suara adzan Subuh otomatis saat masuk waktu Subuh',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('adzan_subuh'),
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ));
      await androidPlugin.createNotificationChannel(const AndroidNotificationChannel(
        _chAlarm,
        'Alarm Pengingat Shalat',
        description: 'Nada alarm standar HP saat masuk waktu shalat',
        importance: Importance.max,
        playSound: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ));
      await androidPlugin.createNotificationChannel(const AndroidNotificationChannel(
        _chSilent,
        'Pengingat Shalat Hening',
        description: 'Notifikasi getar tanpa suara saat masuk waktu shalat',
        importance: Importance.high,
        playSound: false,
        enableVibration: true,
      ));
    }

    await rescheduleFromSavedLocation();
    _startPrayerTimeWatchdog();
  }

  static Future<void> rescheduleFromSavedLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final pt = computePrayerTimes(lat, lng);
    await scheduleAllPrayers(pt);
  }
  static void _startPrayerTimeWatchdog() {
    _alarmWatchdogTimer?.cancel();
    _alarmWatchdogTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble('saved_lat') ?? -6.2446;
      final lng = prefs.getDouble('saved_lng') ?? 106.7835;
      final now = DateTime.now();
      final pt = computePrayerTimes(lat, lng, date: now);
      final map = {
        'Subuh': pt.fajr,
        'Dzuhur': pt.dhuhr,
        'Ashar': pt.asr,
        'Maghrib': pt.maghrib,
        'Isya': pt.isha,
      };
      for (final entry in map.entries) {
        final name = entry.key;
        final t = entry.value;
        final diffSec = now.difference(t).inSeconds;
        final key = '${now.year}-${now.month}-${now.day}-$name';
        if (diffSec >= 0 && diffSec <= 10 && _lastTriggeredKey != key) {
          _lastTriggeredKey = key;
          final mode = prefs.getString('prayer_mode_$name') ?? 'adzan';
          if (mode == 'adzan') {
            await playFullAdhanAudio(isSubuh: name == 'Subuh');
          }
        }
      }
    });
  }

  static PrayerTimes computePrayerTimes(double lat, double lng, {DateTime? date}) {
    final coords = Coordinates(lat, lng);
    final params = CalculationMethod.singapore.getParameters();
    params.madhab = Madhab.shafi;
    params.adjustments.fajr = 3;
    params.adjustments.sunrise = -3;
    params.adjustments.dhuhr = 2;
    params.adjustments.asr = 3;
    params.adjustments.maghrib = 2;
    params.adjustments.isha = 2;
    final target = date ?? DateTime.now();
    return PrayerTimes(coords, DateComponents.from(target), params);
  }

  static Future<String?> _reverseGeocode(double lat, double lng) async {
    try {
      final dot = String.fromCharCode(46);
      final host = 'nominatim' + dot + 'openstreetmap' + dot + 'org';
      final uri = Uri.parse(
        'https://$host/reverse?format=jsonv2&lat=$lat&lon=$lng&accept-language=${AppLang.currentCode.value}',
      );
      final resp = await http.get(uri, headers: {'User-Agent': 'QuranFlowApp/1.0'}).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final addr = data['address'] as Map<String, dynamic>? ?? {};
        final sub = (addr['suburb'] ?? addr['village'] ?? addr['town'] ?? addr['city_district'] ?? '').toString();
        final city = (addr['city'] ?? addr['county'] ?? addr['state'] ?? '').toString();
        final joined = [sub, city].where((e) => e.isNotEmpty).join(', ');
        if (joined.isNotEmpty) return joined;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> syncLocationAndSchedule({bool forceGps = false, BuildContext? context}) async {
    final prefs = await SharedPreferences.getInstance();
    double lat = prefs.getDouble('saved_lat') ?? -6.2446;
    double lng = prefs.getDouble('saved_lng') ?? 106.7835;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always) {
          Position? pos;
          if (!forceGps) {
            pos = await Geolocator.getLastKnownPosition();
          }
          pos ??= await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 8),
            ),
          );
          lat = pos.latitude;
          lng = pos.longitude;
          await prefs.setDouble('saved_lat', lat);
          await prefs.setDouble('saved_lng', lng);

          final cityName = await _reverseGeocode(lat, lng);
          if (cityName != null && cityName.isNotEmpty) {
            await prefs.setString('saved_city_name', cityName);
          }
        }
      }
    } catch (_) {}

    final pt = computePrayerTimes(lat, lng);
    await scheduleAllPrayers(pt);
  }
  static NotificationDetails _detailsForMode(String prayerName, String mode, {bool fallbackSystemSound = false}) {
    if (mode == 'silent') {
      return const NotificationDetails(
        android: AndroidNotificationDetails(
          _chSilent,
          'Pengingat Shalat Hening',
          importance: Importance.high,
          priority: Priority.high,
          playSound: false,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(presentSound: false),
      );
    }
    if (mode == 'alarm' || fallbackSystemSound) {
      return const NotificationDetails(
        android: AndroidNotificationDetails(
          _chAlarm,
          'Alarm Pengingat Shalat',
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          fullScreenIntent: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: DarwinNotificationDetails(presentSound: true),
      );
    }
    final isSubuh = prayerName == 'Subuh';
    return NotificationDetails(
      android: AndroidNotificationDetails(
        isSubuh ? _chAdzanSubuh : _chAdzanReg,
        isSubuh ? 'Adzan Shalat Subuh' : 'Adzan Waktu Shalat',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        fullScreenIntent: true,
        sound: RawResourceAndroidNotificationSound(isSubuh ? 'adzan_subuh' : 'adzan_reguler'),
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ),
      iOS: DarwinNotificationDetails(
        presentSound: true,
        sound: isSubuh ? 'adzan_subuh.mp3' : 'adzan_reguler.mp3',
      ),
    );
  }

  static Future<void> _zonedScheduleSafe({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String prayerName,
    required String mode,
  }) async {
    try {
      await _notifications.zonedSchedule(
        id,
        title,
        body,
        scheduledDate,
        _detailsForMode(prayerName, mode),
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      await _notifications.zonedSchedule(
        id,
        title,
        body,
        scheduledDate,
        _detailsForMode(prayerName, mode, fallbackSystemSound: true),
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  static Future<void> scheduleAllPrayers(PrayerTimes todayTimes) async {
    await _notifications.cancelAll();
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final now = DateTime.now();

    for (int dayOffset = 0; dayOffset <= 1; dayOffset++) {
      final targetDate = now.add(Duration(days: dayOffset));
      final pt = dayOffset == 0 ? todayTimes : computePrayerTimes(lat, lng, date: targetDate);
      final items = [
        {'id': 101 + dayOffset * 10, 'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': pt.fajr},
        {'id': 102 + dayOffset * 10, 'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': pt.dhuhr},
        {'id': 103 + dayOffset * 10, 'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': pt.asr},
        {'id': 104 + dayOffset * 10, 'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': pt.maghrib},
        {'id': 105 + dayOffset * 10, 'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': pt.isha},
      ];

      for (final item in items) {
        final alarmId = item['id'] as int;
        final keyName = item['key'] as String;
        final labelName = item['label'] as String;
        final mode = prefs.getString('prayer_mode_$keyName') ?? 'adzan';
        try {
          await AndroidAlarmManager.cancel(alarmId);
        } catch (_) {}
        if (mode == 'off') continue;

        final time = item['time'] as DateTime;
        if (time.isAfter(now)) {
          await _zonedScheduleSafe(
            id: alarmId,
            title: '${AppLang.t('notif_title')}: $labelName',
            body: AppLang.t('notif_body'),
            scheduledDate: tz.TZDateTime.from(time, tz.local),
            prayerName: keyName,
            mode: mode,
          );
          if (mode == 'adzan') {
            try {
              await AndroidAlarmManager.oneShotAt(
                time,
                alarmId,
                backgroundAdhanAlarmCallback,
                exact: true,
                wakeup: true,
                alarmClock: true,
                rescheduleOnReboot: true,
              );
            } catch (_) {}
          }
        }
      }
    }
  }

  static Future<String> scheduleTestAdhanIn5Seconds() async {
    final targetDate = DateTime.now().add(const Duration(seconds: 5));
    final target = tz.TZDateTime.from(targetDate, tz.local);
    if (Platform.isAndroid) {
      final androidPlugin = _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await Future.delayed(const Duration(milliseconds: 400));
      await androidPlugin?.requestExactAlarmsPermission();
    }
    await _zonedScheduleSafe(
      id: 999,
      title: AppLang.t('test_notif'),
      body: AppLang.t('notif_body'),
      scheduledDate: target,
      prayerName: 'Dzuhur',
      mode: 'adzan',
    );
    try {
      await AndroidAlarmManager.oneShotAt(
        targetDate,
        992,
        backgroundAdhanAlarmCallback,
        exact: true,
        wakeup: true,
        alarmClock: true,
      );
    } catch (_) {}
    return AppLang.t('test_notif');
  }
}
