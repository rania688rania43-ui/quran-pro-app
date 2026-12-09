import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:adhan/adhan.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

@pragma('vm:entry-point')
Future<void> adhanAlarmCallback(int alarmId) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  final names = {1: 'Subuh', 2: 'Dzuhur', 3: 'Ashar', 4: 'Maghrib', 5: 'Isya'};
  final prayerName = names[alarmId] ?? 'Sholat';
  final prefs = await SharedPreferences.getInstance();
  final mode = prefs.getString('prayer_mode_$prayerName') ?? 'adzan';
  if (mode == 'off') return;

  final plugin = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  await plugin.initialize(
    const InitializationSettings(android: androidInit),
    onDidReceiveNotificationResponse: (resp) async {
      if (resp.actionId == 'stop_adhan') {
        await AdhanScheduler.stopBackgroundAdhan();
      }
    },
  );

  final isAdzan = mode == 'adzan';
  final isSilent = mode == 'silent';
  final channelId = isSilent ? 'prayer_alert_silent_v3' : (isAdzan ? 'prayer_alert_adzan_v3' : 'prayer_alert_alarm_v3');

  final details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      'Pengingat Waktu Sholat',
      channelDescription: 'Notifikasi dan alarm waktu sholat otomatis',
      importance: Importance.max,
      priority: Priority.max,
      playSound: mode == 'alarm',
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      fullScreenIntent: true,
      actions: isAdzan ? [const AndroidNotificationAction('stop_adhan', 'Stop Adzan', cancelNotification: true)] : [],
    ),
  );

  await plugin.show(
    100 + alarmId,
    'Waktu Sholat $prayerName Telah Tiba',
    'Mari tunaikan sholat $prayerName tepat waktu.',
    details,
  );

  if (isAdzan) {
    final track = (prayerName == 'Subuh') ? 'audio/adzan_subuh.mp3' : 'audio/adzan_reguler.mp3';
    await AdhanScheduler.playBackgroundAdhan(track);
  }

  await AdhanScheduler.rescheduleFromSavedLocation();
}
class AdhanScheduler {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static AudioPlayer? _bgPlayer;
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    await AndroidAlarmManager.initialize();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      const InitializationSettings(android: androidInit),
      onDidReceiveNotificationResponse: (resp) async {
        if (resp.actionId == 'stop_adhan') await stopBackgroundAdhan();
      },
    );
    _initialized = true;
  }

  static Future<void> playBackgroundAdhan(String assetSubPath) async {
    try {
      await _bgPlayer?.stop();
      _bgPlayer = AudioPlayer();
      await _bgPlayer!.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: true,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.gainTransient,
        ),
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
      ));
      await _bgPlayer!.setVolume(1.0);
      await _bgPlayer!.play(AssetSource(assetSubPath));
    } catch (_) {}
  }

  static Future<void> stopBackgroundAdhan() async {
    try {
      await _bgPlayer?.stop();
    } catch (_) {}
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

  static PrayerTimes computePrayerTimes(double lat, double lng) {
    final coords = Coordinates(lat, lng);
    final params = CalculationMethod.singapore.getParameters();
    params.madhab = Madhab.shafi;
    return PrayerTimes.today(coords, params);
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

  static Future<void> rescheduleFromSavedLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    await scheduleAllPrayers(computePrayerTimes(lat, lng));
  }

  static NotificationDetails _buildNotificationDetails(String prayerName, String mode) {
    final isAdzan = mode == 'adzan';
    final isSilent = mode == 'silent';
    final rawSound = (prayerName == 'Subuh') ? 'adzan_subuh' : 'adzan_reguler';
    final channelId = isSilent
        ? 'prayer_alert_silent_v5'
        : (isAdzan ? 'prayer_alert_${rawSound}_v5' : 'prayer_alert_alarm_v5');
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        isAdzan ? 'Suara Adzan ($prayerName)' : 'Pengingat Waktu Sholat',
        channelDescription: 'Notifikasi dan alarm waktu sholat otomatis',
        importance: Importance.max,
        priority: Priority.max,
        playSound: !isSilent,
        sound: isAdzan ? RawResourceAndroidNotificationSound(rawSound) : null,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        visibility: NotificationVisibility.public,
      ),
    );
  }

  static Future<AndroidScheduleMode> _bestScheduleMode() async {
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidImpl?.canScheduleExactNotifications() ?? false;
    return canExact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  static Future<void> scheduleTestAdhanIn5Seconds() async {
    await init();
    tz.initializeTimeZones();
    final mode = await _bestScheduleMode();
    final target = tz.TZDateTime.from(DateTime.now().add(const Duration(seconds: 5)).toUtc(), tz.UTC);
    await _plugin.zonedSchedule(
      999,
      'Tes Notifikasi Adzan Berhasil',
      'Suara adzan otomatis siap berbunyi tepat pada waktu sholat.',
      target,
      _buildNotificationDetails('Dzuhur', 'adzan'),
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
    Future.delayed(const Duration(seconds: 5), () async {
      await _plugin.show(
        998,
        'Waktu Sholat Dzuhur Telah Tiba (Tes)',
        'Mari tunaikan sholat tepat waktu.',
        _buildNotificationDetails('Dzuhur', 'adzan'),
      );
      await playBackgroundAdhan('audio/adzan_reguler.mp3');
    });
  }

  static Future<void> scheduleAllPrayers(PrayerTimes times) async {
    await init();
    tz.initializeTimeZones();
    final schedMode = await _bestScheduleMode();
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
      await AndroidAlarmManager.cancel(e.key);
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
          _buildNotificationDetails(e.value.key, mode),
          androidScheduleMode: schedMode,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } catch (_) {}
      try {
        await AndroidAlarmManager.oneShotAt(
          target,
          e.key,
          adhanAlarmCallback,
          exact: schedMode == AndroidScheduleMode.exactAllowWhileIdle,
          wakeup: true,
          rescheduleOnReboot: true,
        );
      } catch (_) {}
    }
  }
}
