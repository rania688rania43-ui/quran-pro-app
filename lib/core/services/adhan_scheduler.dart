import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../localization/app_lang.dart';

class AdhanScheduler {
  static const MethodChannel _nativeChannel = MethodChannel('com.quranpro.app/adhan');
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static final AudioPlayer _bgAdhanPlayer = AudioPlayer();
  static Timer? _alarmWatchdogTimer;
  static String _lastTriggeredKey = '';
  static String _regulerAudioPath = '';
  static String _subuhAudioPath = '';
  static bool _tzInitialized = false;
  static int _lastScheduledMinute = -1;

  static const String _chAlarm = 'adhan_v15_alarm_sync';
  static const String _chSilent = 'adhan_v15_silent_sync';

  static String _detectLocalTzName() {
    final offsetHours = DateTime.now().timeZoneOffset.inHours;
    if (offsetHours == 8) return 'Asia/Makassar';
    if (offsetHours == 9) return 'Asia/Jayapura';
    return 'Asia/Jakarta';
  }

  static void _ensureTzInitialized() {
    if (_tzInitialized) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(_detectLocalTzName()));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
    }
    _tzInitialized = true;
  }

  static DateTime _syncWithDeviceClock(DateTime rawTime, DateTime baseDate) {
    final local = rawTime.toLocal();
    return DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      local.hour,
      local.minute,
      0,
    );
  }

  static Future<void> _prepareAdhanAudioFiles() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final regFile = File('${dir.path}/adzan_reguler.mp3');
      final subFile = File('${dir.path}/adzan_subuh.mp3');

      if (!await regFile.exists() || await regFile.length() == 0) {
        final data = await rootBundle.load('assets/audio/adzan_reguler.mp3');
        await regFile.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }

      if (!await subFile.exists() || await subFile.length() == 0) {
        final data = await rootBundle.load('assets/audio/adzan_subuh.mp3');
        await subFile.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }

      _regulerAudioPath = regFile.path;
      _subuhAudioPath = subFile.path;
    } catch (_) {}
  }

  static Future<void> playFullAdhanAudio({bool isSubuh = false}) async {
    try {
      await _bgAdhanPlayer.stop();
      await _bgAdhanPlayer.setReleaseMode(ReleaseMode.stop);
      await _bgAdhanPlayer.setVolume(1.0);
      final file = isSubuh ? 'audio/adzan_subuh.mp3' : 'audio/adzan_reguler.mp3';
      await _bgAdhanPlayer.play(AssetSource(file));
    } catch (_) {
      if (Platform.isAndroid) {
        try {
          await _nativeChannel.invokeMethod('playNow', {'isSubuh': isSubuh});
        } catch (_) {}
      }
    }
  }
  static Future<void> stopFullAdhanAudio() async {
    try {
      await _bgAdhanPlayer.stop();
    } catch (_) {}
    try {
      if (Platform.isAndroid) {
        await _nativeChannel.invokeMethod('stopNow');
      }
    } catch (_) {}
  }

  static Future<void> init() async {
    _startPrayerTimeWatchdog();
    _ensureTzInitialized();
    await _prepareAdhanAudioFiles();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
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
  }

  static Future<bool> areNotificationsEnabled() async {
    if (!Platform.isAndroid) return true;
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    return await androidPlugin.areNotificationsEnabled() ?? true;
  }

  static Future<bool> requestNotificationAndAlarmPermissions() async {
    if (!Platform.isAndroid) return true;
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    final notifGranted = await androidPlugin.requestNotificationsPermission() ?? true;
    await Future.delayed(const Duration(milliseconds: 300));
    await androidPlugin.requestExactAlarmsPermission();
    return notifGranted;
  }

  static Future<void> openBatteryAndAlarmSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _nativeChannel.invokeMethod('openAppSettings');
    } catch (_) {}
  }

  static Future<void> rescheduleFromSavedLocation() async {
    _ensureTzInitialized();
    await _prepareAdhanAudioFiles();
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final pt = computePrayerTimes(lat, lng);
    await scheduleAllPrayers(pt);
  }
  static void _startPrayerTimeWatchdog() {
    _alarmWatchdogTimer?.cancel();
    _alarmWatchdogTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble('saved_lat') ?? -6.2446;
      final lng = prefs.getDouble('saved_lng') ?? 106.7835;
      final now = DateTime.now();

      if (_lastScheduledMinute != now.minute && now.second == 0) {
        _lastScheduledMinute = now.minute;
        final ptSync = computePrayerTimes(lat, lng, date: now);
        await scheduleAllPrayers(ptSync);
      }

      final pt = computePrayerTimes(lat, lng, date: now);
      final map = [
        {'id': 201, 'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': _syncWithDeviceClock(pt.fajr, now)},
        {'id': 202, 'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': _syncWithDeviceClock(pt.dhuhr, now)},
        {'id': 203, 'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': _syncWithDeviceClock(pt.asr, now)},
        {'id': 204, 'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': _syncWithDeviceClock(pt.maghrib, now)},
        {'id': 205, 'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': _syncWithDeviceClock(pt.isha, now)},
      ];

      for (final entry in map) {
        final name = entry['key'] as String;
        final label = entry['label'] as String;
        final t = entry['time'] as DateTime;
        final isSameMinute = now.hour == t.hour && now.minute == t.minute;
        final key = '${now.year}-${now.month}-${now.day}-$name-${t.hour}:${t.minute}';

        if (isSameMinute && now.second <= 15 && _lastTriggeredKey != key) {
          _lastTriggeredKey = key;
          final mode = prefs.getString('prayer_mode_$name') ?? 'silent';
          if (mode == 'off') continue;
          try {
            await _notifications.show(
              entry['id'] as int,
              '${AppLang.t('notif_title')}: $label',
              AppLang.t('notif_body'),
              _detailsForMode(mode == 'adzan' ? 'silent' : mode),
            );
          } catch (_) {}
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
        if (permission == LocationPermission.denied && forceGps) {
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

  static NotificationDetails _detailsForMode(String mode) {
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

  static Future<void> scheduleAllPrayers(PrayerTimes todayTimes) async {
    _ensureTzInitialized();
    await _prepareAdhanAudioFiles();
    await _notifications.cancelAll();

    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final now = DateTime.now();
    final List<Map<String, dynamic>> nativeAlarms = [];

    for (int dayOffset = 0; dayOffset <= 1; dayOffset++) {
      final targetDate = now.add(Duration(days: dayOffset));
      final pt = dayOffset == 0 ? todayTimes : computePrayerTimes(lat, lng, date: targetDate);

      final items = [
        {'id': 101 + dayOffset * 10, 'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': _syncWithDeviceClock(pt.fajr, targetDate)},
        {'id': 102 + dayOffset * 10, 'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': _syncWithDeviceClock(pt.dhuhr, targetDate)},
        {'id': 103 + dayOffset * 10, 'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': _syncWithDeviceClock(pt.asr, targetDate)},
        {'id': 104 + dayOffset * 10, 'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': _syncWithDeviceClock(pt.maghrib, targetDate)},
        {'id': 105 + dayOffset * 10, 'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': _syncWithDeviceClock(pt.isha, targetDate)},
      ];

      for (final item in items) {
        final alarmId = item['id'] as int;
        final keyName = item['key'] as String;
        final labelName = item['label'] as String;
        final mode = prefs.getString('prayer_mode_$keyName') ?? 'silent';
        if (mode == 'off') continue;

        final time = item['time'] as DateTime;
        if (time.isAfter(now)) {
          if (mode == 'adzan' && Platform.isAndroid) {
            nativeAlarms.add({
              'id': alarmId,
              'triggerAtMillis': time.millisecondsSinceEpoch,
              'title': '${AppLang.t('notif_title')}: $labelName',
              'body': AppLang.t('notif_body'),
              'isSubuh': keyName == 'Subuh',
            });
          } else {
            try {
              await _notifications.zonedSchedule(
                alarmId,
                '${AppLang.t('notif_title')}: $labelName',
                AppLang.t('notif_body'),
                tz.TZDateTime.from(time, tz.local),
                _detailsForMode(mode),
                androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
                uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
              );
            } catch (_) {}
          }
        }
      }
    }

    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('scheduleAlarms', {
          'alarms': nativeAlarms,
          'stopLabel': AppLang.t('stop'),
        });
      } catch (_) {}
    }
  }

  static Future<String> scheduleTestAdhanIn5Seconds() async {
    await _prepareAdhanAudioFiles();
    await requestNotificationAndAlarmPermissions();
    final targetDate = DateTime.now().add(const Duration(seconds: 5));
    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('scheduleTest5s', {
          'triggerAtMillis': targetDate.millisecondsSinceEpoch,
          'title': AppLang.t('test_notif'),
          'body': AppLang.t('notif_body'),
          'stopLabel': AppLang.t('stop'),
          'audioPath': _regulerAudioPath,
        });
      } catch (_) {}
    }
    return AppLang.t('test_notif');
  }
}
