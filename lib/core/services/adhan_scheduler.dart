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

/// Penjadwal adzan.
///
/// Prinsip versi ini:
/// - Satu-satunya pemicu adzan adalah AlarmManager native (via MethodChannel).
///   Tidak ada lagi timer/watchdog Dart yang memicu adzan kedua kalinya.
/// - Jadwal dibuat untuk [_daysAhead] hari ke depan, dan dibuat ulang setiap
///   aplikasi dibuka / kembali ke foreground.
/// - Hanya waktu yang BELUM lewat yang dijadwalkan, sehingga membuka aplikasi
///   tepat setelah waktu shalat tidak membunyikan adzan lagi.
/// - Semua error dicatat (debugPrint -> terlihat di `adb logcat`), tidak ditelan.
class AdhanScheduler {
  static const MethodChannel _nativeChannel = MethodChannel('com.quranpro.app/adhan');
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static final AudioPlayer _bgAdhanPlayer = AudioPlayer();

  static const int _daysAhead = 14;
  static const double _defaultLat = -6.2446;
  static const double _defaultLng = 106.7835;

  static void _log(String msg, Object e) {
    debugPrint('[AdhanScheduler] $msg: $e');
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
      } catch (e) {
        _log('playNow native gagal, pakai pemutar Dart', e);
      }
    }
    try {
      await _bgAdhanPlayer.stop();
      await _bgAdhanPlayer.setReleaseMode(ReleaseMode.stop);
      await _bgAdhanPlayer.setVolume(1.0);
      final file = isSubuh ? 'audio/adzan_subuh.mp3' : 'audio/adzan_reguler.mp3';
      await _bgAdhanPlayer.play(AssetSource(file));
    } catch (e) {
      _log('pemutar Dart gagal', e);
    }
  }
  static Future<void> stopFullAdhanAudio() async {
    try {
      await _bgAdhanPlayer.stop();
    } catch (e) {
      _log('stop pemutar Dart gagal', e);
    }
    try {
      if (Platform.isAndroid) {
        await _nativeChannel.invokeMethod('stopNow');
      }
    } catch (e) {
      _log('stopNow native gagal', e);
    }
  }

  static Future<double> getAdhanVolume() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getDouble('adhan_volume') ?? 0.7).clamp(0.0, 1.0);
  }

  static Future<void> setAdhanVolume(double volume) async {
    final v = volume.clamp(0.0, 1.0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('adhan_volume', v);
    if (Platform.isAndroid) {
      try {
        await _nativeChannel.invokeMethod('setAdhanVolume', {'volume': v});
      } catch (e) {
        _log('setAdhanVolume gagal', e);
      }
    }
  }

  static Future<void> init() async {
    try {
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
      // Bersihkan sisa jadwal notifikasi dari versi aplikasi yang lama.
      await _notifications.cancelAll();
    } catch (e) {
      _log('inisialisasi notifikasi gagal', e);
    }

    // 1) Jadwalkan dulu, supaya tidak tergantung hasil dialog izin.
    await rescheduleFromSavedLocation();

    // 2) Minta izin (bisa memunculkan dialog / membuka pengaturan).
    try {
      await requestNotificationAndAlarmPermissions();
    } catch (e) {
      _log('permintaan izin gagal', e);
    }

    // 3) Jadwalkan lagi, karena izin alarm mungkin baru saja diberikan.
    await rescheduleFromSavedLocation();
  }

  static Future<bool> areNotificationsEnabled() async {
    if (!Platform.isAndroid) return true;
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    return await androidPlugin.areNotificationsEnabled() ?? true;
  }

  static Future<bool> canScheduleExactAlarms() async {
    if (!Platform.isAndroid) return true;
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    return await androidPlugin.canScheduleExactNotifications() ?? true;
  }

  static Future<void> openExactAlarmSettings() async {
    if (!Platform.isAndroid) return;
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.requestExactAlarmsPermission();
    }
  }

  static Future<bool> requestNotificationAndAlarmPermissions() async {
    if (!Platform.isAndroid) return true;
    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    return await androidPlugin.requestNotificationsPermission() ?? true;
  }


  static Future<void> openBatteryAndAlarmSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _nativeChannel.invokeMethod('openAppSettings');
    } catch (e) {
      _log('openAppSettings gagal', e);
    }
  }

  static Future<void> rescheduleFromSavedLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble('saved_lat') ?? _defaultLat;
      final lng = prefs.getDouble('saved_lng') ?? _defaultLng;
      final pt = computePrayerTimes(lat, lng);
      await scheduleAllPrayers(pt);
    } catch (e) {
      _log('rescheduleFromSavedLocation gagal', e);
    }
  }

  static PrayerTimes computePrayerTimes(double lat, double lng, {DateTime? date}) {
    // Kaidah Aqrab al-Bilad untuk wilayah dalam Lingkar Kutub ekstrem (>= 66.5° LU/LS)
    // agar tetap memiliki siklus siang-malam normal tanpa error/NaN sepanjang tahun.
    final effectiveLat = lat.abs() >= 66.5 ? (lat.isNegative ? -65.0 : 65.0) : lat;
    final coords = Coordinates(effectiveLat, lng);

    late final CalculationParameters params;
    final isIndonesiaSea = lat >= -11.5 && lat <= 8.0 && lng >= 94.0 && lng <= 142.0;
    final isArabianGulf = lat >= 12.0 && lat <= 33.0 && lng >= 34.0 && lng <= 60.0;
    final isSouthAsia = lat >= 6.0 && lat <= 37.5 && lng > 60.0 && lng < 94.0;
    final isEgyptAfrica = lat >= 15.0 && lat <= 37.0 && lng >= -17.0 && lng <= 38.0;
    final isNorthAmerica = lat >= 15.0 && lat <= 72.0 && lng >= -170.0 && lng <= -50.0;
    final isFrance = lat >= 41.3 && lat <= 51.1 && lng >= -5.2 && lng <= 9.6;

    if (isIndonesiaSea) {
      // Standar resmi Kemenag RI: Subuh -20°, Isya -18°, Mazhab Syafi'i, Ikhtiyat +2 menit
      params = CalculationMethod.singapore.getParameters();
      params.madhab = Madhab.shafi;
      params.adjustments.fajr = 2;
      params.adjustments.sunrise = -2;
      params.adjustments.dhuhr = 2;
      params.adjustments.asr = 2;
      params.adjustments.maghrib = 2;
      params.adjustments.isha = 2;
    } else if (isArabianGulf) {
      // Kalender resmi Universitas Umm al-Qura, Makkah
      params = CalculationMethod.umm_al_qura.getParameters();
      params.madhab = Madhab.shafi;
    } else if (isSouthAsia) {
      // Standar University of Islamic Sciences, Karachi (Pakistan, India, Bangladesh)
      params = CalculationMethod.karachi.getParameters();
      params.madhab = Madhab.shafi;
    } else if (isEgyptAfrica) {
      // Egyptian General Authority of Survey
      params = CalculationMethod.egyptian.getParameters();
      params.madhab = Madhab.shafi;
    } else if (isNorthAmerica) {
      // Islamic Society of North America (ISNA)
      params = CalculationMethod.north_america.getParameters();
      params.madhab = Madhab.shafi;
    } else if (isFrance) {
      // Standar resmi UOIF Prancis (Subuh 12°, Isya 12°)
      params = CalculationParameters(fajrAngle: 12.0, ishaAngle: 12.0);
      params.madhab = Madhab.shafi;
    } else {
      // Muslim World League (MWL) untuk Eropa dan wilayah dunia lainnya
      params = CalculationMethod.muslim_world_league.getParameters();
      params.madhab = Madhab.shafi;
    }

    // Aturan lintang tinggi (48° - 66.5° LU/LS) agar Subuh & Isya akurat saat musim panas/dingin
    if (effectiveLat.abs() > 48.0) {
      params.highLatitudeRule = HighLatitudeRule.seventh_of_the_night;
    }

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
      final resp = await http
          .get(uri, headers: {'User-Agent': 'QuranFlowApp/1.0'})
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final addr = data['address'] as Map<String, dynamic>? ?? {};
        final sub = (addr['suburb'] ?? addr['village'] ?? addr['town'] ?? addr['city_district'] ?? '').toString();
        final city = (addr['city'] ?? addr['county'] ?? addr['state'] ?? '').toString();
        final joined = [sub, city].where((e) => e.isNotEmpty).join(', ');
        if (joined.isNotEmpty) return joined;
      }
    } catch (e) {
      _log('reverse geocode gagal', e);
    }
    return null;
  }

  static Future<void> syncLocationAndSchedule({bool forceGps = false, BuildContext? context}) async {
    final prefs = await SharedPreferences.getInstance();
    double lat = prefs.getDouble('saved_lat') ?? _defaultLat;
    double lng = prefs.getDouble('saved_lng') ?? _defaultLng;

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
    } catch (e) {
      _log('ambil lokasi GPS gagal, pakai lokasi tersimpan', e);
    }

    final pt = computePrayerTimes(lat, lng);
    await scheduleAllPrayers(pt);
  }

  /// Menjadwalkan semua waktu shalat untuk [_daysAhead] hari ke depan.
  /// Hanya waktu yang belum lewat yang dikirim ke native.
  static Future<void> scheduleAllPrayers(PrayerTimes todayTimes) async {
    if (!Platform.isAndroid) return;

    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? _defaultLat;
    final lng = prefs.getDouble('saved_lng') ?? _defaultLng;
    final now = DateTime.now();

    final List<Map<String, dynamic>> alarmPayloads = [];

    for (int dayOffset = 0; dayOffset < _daysAhead; dayOffset++) {
      final targetDate = now.add(Duration(days: dayOffset));
      final pt = dayOffset == 0 ? todayTimes : computePrayerTimes(lat, lng, date: targetDate);

      // ID unik per hari & per waktu shalat: 101..105, 111..115, 121..125, dst.
      final items = [
        {'id': 101 + dayOffset * 10, 'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': _syncWithDeviceClock(pt.fajr, targetDate)},
        {'id': 102 + dayOffset * 10, 'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': _syncWithDeviceClock(pt.dhuhr, targetDate)},
        {'id': 103 + dayOffset * 10, 'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': _syncWithDeviceClock(pt.asr, targetDate)},
        {'id': 104 + dayOffset * 10, 'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': _syncWithDeviceClock(pt.maghrib, targetDate)},
        {'id': 105 + dayOffset * 10, 'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': _syncWithDeviceClock(pt.isha, targetDate)},
      ];

      for (final item in items) {
        final key = item['key'] as String;
        final mode = prefs.getString('prayer_mode_$key') ?? 'silent';

        final time = item['time'] as DateTime;
        if (!time.isAfter(now)) continue; // sudah lewat: jangan bunyikan lagi

        alarmPayloads.add({
          'id': item['id'] as int,
          'triggerAtMillis': time.millisecondsSinceEpoch,
          'title': '${AppLang.t('notif_title')}: ${item['label']}',
          'body': AppLang.t('notif_body'),
          'isSubuh': key == 'Subuh',
          'mode': mode,
        });
      }
    }

    try {
      await _nativeChannel.invokeMethod('syncAllAlarms', {'alarms': alarmPayloads});
      debugPrint('[AdhanScheduler] ${alarmPayloads.length} alarm dijadwalkan');
    } catch (e) {
      _log('syncAllAlarms gagal', e);
    }
  }

  /// Menjadwalkan adzan uji coba 5 detik lagi.
  /// String yang dikembalikan memuat pesan error/peringatan bila ada,
  /// jadi kalau ditampilkan di SnackBar, penyebab masalah langsung terlihat.
  static Future<String> scheduleTestAdhanIn5Seconds() async {
    String status = AppLang.t('test_notif');
    try {
      await requestNotificationAndAlarmPermissions();
    } catch (e) {
      _log('izin untuk tes gagal', e);
    }
    if (Platform.isAndroid) {
      try {
        final enabled = await areNotificationsEnabled();
        final targetDate = DateTime.now().add(const Duration(seconds: 5));
        await _nativeChannel.invokeMethod('scheduleTest5s', {
          'id': 999,
          'triggerAtMillis': targetDate.millisecondsSinceEpoch,
          'title': AppLang.t('test_notif'),
          'body': AppLang.t('notif_body'),
          'isSubuh': false,
          'mode': 'adzan',
        });
        if (!enabled) {
          status += ' (PERINGATAN: notifikasi aplikasi diblokir di pengaturan HP)';
        }
      } catch (e) {
        _log('scheduleTest5s gagal', e);
        status += ' (GAGAL: $e)';
      }
    }
    return status;
  }
}
