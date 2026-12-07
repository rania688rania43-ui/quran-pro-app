import 'package:adhan/adhan.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
    await androidImpl?.requestExactAlarmsPermission();
    _initialized = true;
  }

  static Future<void> scheduleDailyAdhan(PrayerTimes times, Map<String, bool> enabledMap) async {
    await init();
    await _plugin.cancelAll();
    final prefs = await SharedPreferences.getInstance();
    final voiceFile = prefs.getString('selected_adhan_voice') ?? 'adzan_tv_indonesia.mp3';
    final rawSoundName = voiceFile.replaceAll('.mp3', '');

    final entries = <int, MapEntry<String, DateTime>>{
      1: MapEntry('Subuh', times.fajr),
      2: MapEntry('Dzuhur', times.dhuhr),
      3: MapEntry('Ashar', times.asr),
      4: MapEntry('Maghrib', times.maghrib),
      5: MapEntry('Isya', times.isha),
    };

    final now = DateTime.now();
    for (final entry in entries.entries) {
      final id = entry.key;
      final name = entry.value.key;
      var target = entry.value.value;
      if (!(enabledMap[name] ?? true)) continue;
      if (target.isBefore(now)) target = target.add(const Duration(days: 1));

      final scheduled = tz.TZDateTime.from(target, tz.local);
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'adhan_channel_$rawSoundName',
          'Notifikasi Adzan Sholat',
          channelDescription: 'Pengingat waktu sholat dan suara adzan otomatis',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(rawSoundName),
          enableVibration: true,
        ),
      );

      await _plugin.zonedSchedule(
        id,
        'Waktu Sholat $name Telah Tiba',
        'Mari tunaikan sholat $name tepat waktu.',
        scheduled,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }
}
