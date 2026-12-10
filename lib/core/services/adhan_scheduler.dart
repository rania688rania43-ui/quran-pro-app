import 'dart:convert';
import 'dart:io';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class AdhanScheduler {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: androidInit));
    _initialized = true;
  }

  static Future<void> ensurePermissions({BuildContext? context}) async {
    await init();
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return;
    if (!(await androidImpl.areNotificationsEnabled() ?? false)) {
      await androidImpl.requestNotificationsPermission();
    }
    if (!(await androidImpl.canScheduleExactNotifications() ?? false)) {
      await androidImpl.requestExactAlarmsPermission();
    }
  }

  static PrayerTimes computePrayerTimes(double lat, double lng, [DateTime? date]) {
    final targetDate = date ?? DateTime.now();
    final coords = Coordinates(lat, lng);
    final params = CalculationMethod.singapore.getParameters();
    params.madhab = Madhab.shafi;
    return PrayerTimes(coords, DateComponents.from(targetDate), params);
  }

  static Future<void> syncLocationAndSchedule({bool forceGps = false, BuildContext? context}) async {
    await ensurePermissions(context: context);
    final prefs = await SharedPreferences.getInstance();
    double lat = prefs.getDouble('saved_lat') ?? -6.2446;
    double lng = prefs.getDouble('saved_lng') ?? 106.7835;
    String cityName = prefs.getString('saved_city_name') ?? 'Lokasi Otomatis (GPS)';
    final hasSaved = prefs.containsKey('saved_lat');
    final needsPreciseName = cityName.contains('Daerah Khusus');
    final lastCheckMs = prefs.getInt('last_gps_check_ms') ?? 0;
    final stale = DateTime.now().millisecondsSinceEpoch - lastCheckMs > 3 * 3600 * 1000;

    if (forceGps || !hasSaved || needsPreciseName || stale) {
      try {
        LocationPermission perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
          final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.medium);
          final movedMeters = Geolocator.distanceBetween(lat, lng, pos.latitude, pos.longitude);
          if (forceGps || !hasSaved || needsPreciseName || movedMeters > 3000) {
            lat = pos.latitude;
            lng = pos.longitude;
            cityName = await _reverseGeocode(lat, lng);
            await prefs.setDouble('saved_lat', lat);
            await prefs.setDouble('saved_lng', lng);
            await prefs.setString('saved_city_name', cityName);
          }
          await prefs.setInt('last_gps_check_ms', DateTime.now().millisecondsSinceEpoch);
        }
      } catch (_) {}
    }

    final times = computePrayerTimes(lat, lng);
    await scheduleAllPrayers(times);
  }

  static Future<String> _reverseGeocode(double lat, double lng) async {
    try {
      final dot = String.fromCharCode(46);
      final uri = Uri.parse('https://nominatim${dot}openstreetmap${dot}org/reverse?format=json&lat=$lat&lon=$lng&zoom=14');
      final req = await HttpClient().getUrl(uri);
      req.headers.set('User-Agent', 'QuranDigitalApp/1.0');
      final res = await req.close();
      if (res.statusCode == 200) {
        final data = jsonDecode(await res.transform(utf8.decoder).join());
        final addr = data['address'] ?? {};
        final sub = (addr['suburb'] ?? addr['village'] ?? addr['neighbourhood'] ?? addr['city_district'] ?? '').toString();
        final city = (addr['city'] ?? addr['municipality'] ?? addr['county'] ?? addr['state'] ?? '').toString();
        final parts = [sub, city].where((s) => s.isNotEmpty).toList();
        if (parts.isNotEmpty) return parts.join(', ');
      }
    } catch (_) {}
    return 'Titik GPS (${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)})';
  }
  static NotificationDetails _buildNotificationDetails(String prayerName, String mode, {bool useCustomRaw = true}) {
    final isAdzan = mode == 'adzan' && useCustomRaw;
    final isSilent = mode == 'silent';
    final rawSound = (prayerName == 'Subuh') ? 'adzan_subuh' : 'adzan_reguler';
    final channelId = isSilent
        ? 'prayer_alarm_silent_v12'
        : (isAdzan ? 'prayer_alarm_${rawSound}_v12' : 'prayer_alarm_sys_v12');
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        isAdzan ? 'Alarm Adzan ($prayerName)' : 'Pengingat Waktu Sholat',
        channelDescription: 'Alarm dan notifikasi waktu sholat otomatis',
        importance: Importance.max,
        priority: Priority.max,
        playSound: !isSilent,
        sound: isAdzan ? RawResourceAndroidNotificationSound(rawSound) : null,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.alarm,
      ),
    );
  }

  static Future<String> scheduleTestAdhanIn5Seconds() async {
    await init();
    await ensurePermissions();
    final target = tz.TZDateTime.from(DateTime.now().add(const Duration(seconds: 5)).toUtc(), tz.UTC);
    try {
      await _plugin.zonedSchedule(
        999,
        'Waktu Sholat Dzuhur Telah Tiba (Tes)',
        'Alarm adzan otomatis berbunyi tepat pada waktu sholat.',
        target,
        _buildNotificationDetails('Dzuhur', 'adzan', useCustomRaw: true),
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
      return 'OK (AlarmClock Suara Adzan Aktif)';
    } catch (e) {
      await _plugin.zonedSchedule(
        999,
        'Waktu Sholat Dzuhur Telah Tiba (Tes)',
        'Pengingat waktu sholat otomatis aktif.',
        target,
        _buildNotificationDetails('Dzuhur', 'adzan', useCustomRaw: false),
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
      return 'OK (AlarmClock Fallback: $e)';
    }
  }

  static Future<void> scheduleAllPrayers(PrayerTimes times) async {
    await init();
    final prefs = await SharedPreferences.getInstance();
    final entries = <int, MapEntry<String, DateTime>>{
      1: MapEntry('Subuh', times.fajr),
      2: MapEntry('Dzuhur', times.dhuhr),
      3: MapEntry('Ashar', times.asr),
      4: MapEntry('Maghrib', times.maghrib),
      5: MapEntry('Isya', times.isha),
    };
    final now = DateTime.now();
    for (final e in entries.entries) {
      await _plugin.cancel(200 + e.key);
      final mode = prefs.getString('prayer_mode_${e.value.key}') ?? 'adzan';
      if (mode == 'off') continue;
      var target = e.value.value;
      if (target.isBefore(now)) target = target.add(const Duration(days: 1));
      final tzTarget = tz.TZDateTime.from(target.toUtc(), tz.UTC);
      try {
        await _plugin.zonedSchedule(
          200 + e.key,
          'Waktu Sholat ${e.value.key} Telah Tiba',
          'Mari tunaikan sholat ${e.value.key} tepat waktu.',
          tzTarget,
          _buildNotificationDetails(e.value.key, mode, useCustomRaw: true),
          androidScheduleMode: AndroidScheduleMode.alarmClock,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {
        try {
          await _plugin.zonedSchedule(
            200 + e.key,
            'Waktu Sholat ${e.value.key} Telah Tiba',
            'Mari tunaikan sholat ${e.value.key} tepat waktu.',
            tzTarget,
            _buildNotificationDetails(e.value.key, mode, useCustomRaw: false),
            androidScheduleMode: AndroidScheduleMode.alarmClock,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          );
        } catch (_) {}
      }
    }
  }
}
