import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    _initialized = true;
  }

  static Future<bool> ensurePermissionsWithPrompt(BuildContext context) async {
    await init();
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return true;

    bool notifOk = await androidImpl.areNotificationsEnabled() ?? false;
    if (!notifOk) notifOk = await androidImpl.requestNotificationsPermission() ?? false;

    bool alarmOk = await androidImpl.canScheduleExactNotifications() ?? false;
    if (!alarmOk && context.mounted) {
      final goSettings = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Aktifkan Alarm & Suara Adzan', style: TextStyle(fontWeight: FontWeight.bold)),
          content: const Text('Agar adzan otomatis berbunyi tepat waktu meskipun aplikasi ditutup, izinkan Notifikasi & Alarm Presisi di pengaturan HP Anda.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nanti')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Buka Pengaturan')),
          ],
        ),
      );
      if (goSettings == true) await androidImpl.requestExactAlarmsPermission();
    }
    return notifOk;
  }

  static Future<bool> _assetExists(String assetPath) async {
    try {
      await rootBundle.load(assetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> scheduleDailyAdhan(PrayerTimes times, Map<String, bool> enabledMap, {BuildContext? context}) async {
    if (context != null) {
      await ensurePermissionsWithPrompt(context);
    } else {
      await init();
    }
    await _plugin.cancelAll();
    final prefs = await SharedPreferences.getInstance();
    final baseVoice = prefs.getString('selected_adhan_base') ?? '';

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

      final rawName = baseVoice.isEmpty ? '' : '${baseVoice}_${name == 'Subuh' ? 'subuh' : 'reguler'}';
      final hasCustomSound = rawName.isNotEmpty && await _assetExists('assets/audio/$rawName.mp3');
      final scheduled = tz.TZDateTime.from(target, tz.local);

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          hasCustomSound ? 'adhan_channel_$rawName' : 'adhan_channel_default',
          'Notifikasi Adzan $name',
          channelDescription: 'Pengingat waktu sholat $name',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          sound: hasCustomSound ? RawResourceAndroidNotificationSound(rawName) : null,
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
