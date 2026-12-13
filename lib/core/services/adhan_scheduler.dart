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
import 'package:shared_preferences/shared_preferences.dart';
import '../localization/app_lang.dart';

class AdhanScheduler {
  static const MethodChannel _nativeChannel = MethodChannel('com.quranpro.app/adhan');
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static final AudioPlayer _bgAdhanPlayer = AudioPlayer();
  static Timer? _alarmWatchdogTimer;
  static String _lastTriggeredKey = '';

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

  static Future<void> playFullAdhanAudio({bool isSubuh = false}) async {
    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('playNow', {
          'isSubuh': isSubuh,
          'mode': 'adzan',
          'title': isSubuh ? AppLang.t('p_subuh') : AppLang.t('notif_title'),
          'body': AppLang.t('notif_body'),
        });
        return;
      } catch (_) {}
    }
    try {
      await _bgAdhanPlayer.stop();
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
    try {
      if (Platform.isAndroid) {
        await _nativeChannel.invokeMethod('stopNow');
      }
    } catch (_) {}
  }

  static Future<void> init() async {
    _startPrayerTimeWatchdog();
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _notifications.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
      onDidReceiveNotificationResponse: (_) async {
        await stopFullAdhanAudio();
      },
    );
    await requestNotificationAndAlarmPermissions();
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
    await Future.delayed(const Duration(milliseconds: 250));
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

        if (isSameMinute && _lastTriggeredKey != key) {
          _lastTriggeredKey = key;
          final mode = prefs.getString('prayer_mode_$name') ?? 'silent';
          if (mode == 'off') continue;
          if (Platform.isAndroid) {
            try {
              await _nativeChannel.invokeMethod('playNow', {
                'id': entry['id'] as int,
                'isSubuh': name == 'Subuh',
                'mode': mode,
                'title': '${AppLang.t('notif_title')}: $label',
                'body': AppLang.t('notif_body'),
              });
            } catch (_) {}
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

  static Future<void> scheduleAllPrayers(PrayerTimes todayTimes) async {
    await _notifications.cancelAll();
    if (!Platform.isAndroid) return;

    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final now = DateTime.now();

    final List<Map<String, dynamic>> alarmPayloads = [];

    for (int dayOffset = 0; dayOffset <= 2; dayOffset++) {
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
        final mode = prefs.getString('prayer_mode_${item['key']}') ?? 'silent';
        if (mode == 'off') continue;

        final time = item['time'] as DateTime;
        final diffSeconds = time.difference(now).inSeconds;
        if (diffSeconds >= -55) {
          final triggerTime = diffSeconds <= 0 ? now.add(const Duration(seconds: 2)) : time;
          alarmPayloads.add({
            'id': item['id'] as int,
            'triggerAtMillis': triggerTime.millisecondsSinceEpoch,
            'title': '${AppLang.t('notif_title')}: ${item['label']}',
            'body': AppLang.t('notif_body'),
            'isSubuh': item['key'] == 'Subuh',
            'mode': mode,
          });
        }
      }
    }

    try {
      await _nativeChannel.invokeMethod('syncAllAlarms', {'alarms': alarmPayloads});
    } catch (_) {}
  }

  static Future<String> scheduleTestAdhanIn5Seconds() async {
    await requestNotificationAndAlarmPermissions();
    final targetDate = DateTime.now().add(const Duration(seconds: 5));
    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('scheduleTest5s', {
          'id': 999,
          'triggerAtMillis': targetDate.millisecondsSinceEpoch,
          'title': AppLang.t('test_notif'),
          'body': AppLang.t('notif_body'),
          'isSubuh': false,
          'mode': 'adzan',
        });
      } catch (_) {}
    }
    return AppLang.t('test_notif');
  }
}
