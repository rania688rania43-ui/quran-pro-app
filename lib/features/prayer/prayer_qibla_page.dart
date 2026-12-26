import 'dart:async';
import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/localization/app_lang.dart';
import '../../core/services/adhan_scheduler.dart';

class PrayerQiblaPage extends StatefulWidget {
  final bool embedded;
  const PrayerQiblaPage({super.key, this.embedded = false});

  @override
  State<PrayerQiblaPage> createState() => _PrayerQiblaPageState();
}

class _PrayerQiblaPageState extends State<PrayerQiblaPage> with WidgetsBindingObserver {
  double _lat = -6.2446;
  double _lng = 106.7835;
  String _cityName = '';
  bool _isSyncing = false;
  bool _isPlayingTest = false;
  bool _hasPinnedWidget = false;
  double _adhanVolume = 0.7;
  late Timer _ticker;
  DateTime _now = DateTime.now();

  Map<String, String> _modes = {
    'Subuh': 'silent',
    'Dzuhur': 'silent',
    'Ashar': 'silent',
    'Maghrib': 'silent',
    'Isya': 'silent',
  };

  static const Color _darkGreen = Color(0xFF1E5641);
  static const MethodChannel _nativeAdhanCh = MethodChannel('com.quranpro.app/adhan');

  bool _pendingPinConfirm = false;

  void _showWidgetInstalledDialog() {
    if (!mounted) return;
    final brand = Theme.of(context).primaryColor;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          Icon(Icons.check_circle_rounded, color: brand, size: 22),
          const SizedBox(width: 8),
          const Expanded(child: Text('Widget Terpasang', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5))),
        ]),
        content: const Text('Widget Jadwal Shalat berhasil dipasang ke layar utama HP Anda.', style: TextStyle(height: 1.45)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('OK', style: TextStyle(color: brand, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _syncPlayingState() async {
    try {
      final active = await _nativeAdhanCh.invokeMethod<bool>('isPlayingNow') ?? false;
      final pinned = await _nativeAdhanCh.invokeMethod<bool>('hasPinnedWidget') ?? false;
      if (!mounted) return;
      final justInstalled = !_hasPinnedWidget && pinned && _pendingPinConfirm;
      if (active != _isPlayingTest || pinned != _hasPinnedWidget) {
        setState(() {
          _isPlayingTest = active;
          _hasPinnedWidget = pinned;
        });
      }
      if (justInstalled) {
        _pendingPinConfirm = false;
        _showWidgetInstalledDialog();
      }
    } catch (_) {}
  }

  Future<void> _requestPinHomeWidget() async {
    try {
      _pendingPinConfirm = true;
      await _nativeAdhanCh.invokeMethod('requestPinWidget');
      await Future.delayed(const Duration(seconds: 1));
      await _syncPlayingState();
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedDataAndMaybeAskLocation();
    _syncPlayingState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
      _syncPlayingState();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndSyncLocation(askIfDenied: false);
      _syncPlayingState();
    }
  }
  Future<void> _loadSavedDataAndMaybeAskLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final savedVol = await AdhanScheduler.getAdhanVolume();
    if (!mounted) return;
    setState(() {
      _lat = prefs.getDouble('saved_lat') ?? -6.2446;
      _lng = prefs.getDouble('saved_lng') ?? 106.7835;
      _cityName = prefs.getString('saved_city_name') ?? '';
      _adhanVolume = savedVol;
      for (final k in _modes.keys) {
        _modes[k] = prefs.getString('prayer_mode_$k') ?? 'silent';
      }
    });
    await _checkAndSyncLocation(askIfDenied: true);
  }

  Future<void> _checkAndSyncLocation({required bool askIfDenied}) async {
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
      await _refreshGps(forceGps: false);
    } else if (askIfDenied && mounted) {
      _showLocationDisclosureDialog(isForever: perm == LocationPermission.deniedForever);
    }
  }

  void _showLocationDisclosureDialog({bool isForever = false}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Informasi Lokasi', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'Aplikasi ini membutuhkan izin Lokasi agar dapat menghitung jadwal shalat dengan tepat sesuai wilayah Anda berada.',
          style: TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (isForever) {
                await Geolocator.openAppSettings();
              } else {
                final res = await Geolocator.requestPermission();
                if (res == LocationPermission.whileInUse || res == LocationPermission.always) {
                  await _refreshGps(forceGps: true);
                }
              }
            },
            child: Text(
              isForever ? 'Buka Pengaturan' : AppLang.t('continue_read'),
              style: const TextStyle(fontWeight: FontWeight.bold, color: _darkGreen),
            ),
          ),
        ],
      ),
    );
  }
  void _showNotificationPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Izin Notifikasi', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'Izin Notifikasi masih nonaktif. Aktifkan izin notifikasi di pengaturan aplikasi agar pengingat dan suara adzan dapat muncul tepat waktu.',
          style: TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              AdhanScheduler.openBatteryAndAlarmSettings();
            },
            child: const Text('Buka Pengaturan', style: TextStyle(fontWeight: FontWeight.bold, color: _darkGreen)),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshGps({bool forceGps = true}) async {
    if (_isSyncing) return;
    if (forceGps) {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) _showLocationDisclosureDialog(isForever: perm == LocationPermission.deniedForever);
        return;
      }
    }
    setState(() => _isSyncing = true);
    try {
      await AdhanScheduler.syncLocationAndSchedule(forceGps: forceGps, context: context)
          .timeout(const Duration(seconds: 7));
    } catch (_) {
    } finally {
      final prefs = await SharedPreferences.getInstance();
      final newLat = prefs.getDouble('saved_lat') ?? _lat;
      final newLng = prefs.getDouble('saved_lng') ?? _lng;
      final newCity = prefs.getString('saved_city_name') ?? _cityName;
      await _pushWidgetData(prefs, newLat, newLng, newCity);
      if (mounted) {
        setState(() {
          _lat = newLat;
          _lng = newLng;
          _cityName = newCity;
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _pushWidgetData(SharedPreferences prefs, double lat, double lng, String city) async {
    final now = DateTime.now();
    final pt = AdhanScheduler.computePrayerTimes(lat, lng, date: now);
    final yesterdayPt = AdhanScheduler.computePrayerTimes(lat, lng, date: now.subtract(const Duration(days: 1)));
    final tomorrowPt = AdhanScheduler.computePrayerTimes(lat, lng, date: now.add(const Duration(days: 1)));

    final anyNotifOn = _modes.values.any((m) => m != 'off');
    await prefs.setBool('widget_notif_enabled', anyNotifOn);
    await prefs.setString('widget_city', city.isNotEmpty ? city : AppLang.t('city'));
    await prefs.setString('widget_hijri', _formatHijriDate(now));
    await prefs.setString('widget_subuh', _fmtTime(pt.fajr));
    await prefs.setString('widget_dzuhur', _fmtTime(pt.dhuhr));
    await prefs.setString('widget_ashar', _fmtTime(pt.asr));
    await prefs.setString('widget_maghrib', _fmtTime(pt.maghrib));
    await prefs.setString('widget_isya', _fmtTime(pt.isha));

    await prefs.setInt('widget_ms_y_isya', yesterdayPt.isha.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_subuh', pt.fajr.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_terbit', pt.sunrise.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_dzuhur', pt.dhuhr.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_ashar', pt.asr.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_maghrib', pt.maghrib.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_isya', pt.isha.millisecondsSinceEpoch);
    await prefs.setInt('widget_ms_t_subuh', tomorrowPt.fajr.millisecondsSinceEpoch);
    try {
      await _nativeAdhanCh.invokeMethod('updateHomeWidget');
    } catch (_) {}
  }
  void _showExactAlarmPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Perizinan Alarm', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        content: const Text(
          'Anda perlu mengizinkan alarm untuk aplikasi ini, agar dapat mengaktifkan pemberitahuan waktu shalat.',
          style: TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tidak', style: TextStyle(color: _darkGreen, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await AdhanScheduler.openExactAlarmSettings();
            },
            child: const Text('OK', style: TextStyle(color: _darkGreen, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _setPrayerMode(String prayerKey, String mode) async {
    if (mode != 'off') {
      final granted = await AdhanScheduler.requestNotificationAndAlarmPermissions();
      final enabled = await AdhanScheduler.areNotificationsEnabled();
      if ((!granted || !enabled) && mounted) {
        _showNotificationPermissionDialog();
      } else {
        final canExact = await AdhanScheduler.canScheduleExactAlarms();
        if (!canExact && mounted) {
          _showExactAlarmPermissionDialog();
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('prayer_mode_$prayerKey', mode);
    if (!mounted) return;
    setState(() => _modes[prayerKey] = mode);
    final pt = AdhanScheduler.computePrayerTimes(_lat, _lng);
    await AdhanScheduler.scheduleAllPrayers(pt);
    await _pushWidgetData(prefs, _lat, _lng, _cityName);
  }


  void _showModeSelector(String prayerKey, String prayerLabel) {
    final current = _modes[prayerKey] ?? 'silent';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeAccent = isDark ? const Color(0xFFA5BD9B) : _darkGreen;
    final opts = [
      {'val': 'adzan', 'label': AppLang.t('mode_adzan')},
      {'val': 'alarm', 'label': AppLang.t('mode_alarm')},
      {'val': 'silent', 'label': AppLang.t('mode_silent')},
      {'val': 'off', 'label': AppLang.t('mode_off')},
    ];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(prayerLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: opts.map((o) => RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            activeColor: activeAccent,
            title: Text(o['label']!),
            value: o['val']!,
            groupValue: current,
            onChanged: (v) {
              Navigator.pop(ctx);
              if (v != null) _setPrayerMode(prayerKey, v);
            },
          )).toList(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
        ],
      ),
    );
  }
  String _fmtTime(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _formatCountdown(Duration d) {
    final abs = d.isNegative ? d.abs() : d;
    final h = abs.inHours;
    final m = abs.inMinutes % 60;
    final s = abs.inSeconds % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatElapsedText(Duration elapsed) {
    final code = AppLang.currentCode.value;
    final totalMin = elapsed.inMinutes;
    if (totalMin <= 0) {
      if (code == 'id' || code == 'ms') return 'Baru saja masuk';
      if (code == 'ar') return 'دخل الوقت للتو';
      return 'Just started';
    }
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    if (code == 'id' || code == 'ms') {
      if (h > 0 && m > 0) return '$h jam $m menit yang lalu';
      if (h > 0) return '$h jam yang lalu';
      return '$totalMin menit yang lalu';
    }
    if (code == 'ar') {
      if (h > 0 && m > 0) return 'مضت $h ساعة و $m دقيقة';
      if (h > 0) return 'مضت $h ساعة';
      return 'مضت $totalMin دقيقة';
    }
    if (h > 0 && m > 0) return '${h}h ${m}m ago';
    if (h > 0) return '${h}h ago';
    return '${totalMin}m ago';
  }

  String _formatPassedTitle(String prayerLabel) {
    final code = AppLang.currentCode.value;
    if (code == 'id' || code == 'ms') return 'Waktu $prayerLabel sudah lewat';
    if (code == 'ar') return 'مضى وقت $prayerLabel';
    return '$prayerLabel has passed';
  }

  String _formatNextTitle(String prayerLabel) {
    final code = AppLang.currentCode.value;
    if (code == 'id' || code == 'ms') return 'Menuju waktu $prayerLabel';
    if (code == 'ar') return 'الوقت المتبقي لصلاة $prayerLabel';
    return 'Next: $prayerLabel';
  }

  String _formatHijriDate(DateTime dt) {
    final h = HijriCalendar.fromDate(dt);
    const months = [
      'Muharram', 'Safar', 'Rabiul Awal', 'Rabiul Akhir',
      'Jumadil Awal', 'Jumadil Akhir', 'Rajab', 'Syaban',
      'Ramadhan', 'Syawal', 'Dzulqaidah', 'Dzulhijjah'
    ];
    final mName = (h.hMonth >= 1 && h.hMonth <= 12) ? months[h.hMonth - 1] : '';
    return '${h.hDay} $mName ${h.hYear} H';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.cancel();
    super.dispose();
  }

  IconData _modeIcon(String mode) {
    switch (mode) {
      case 'adzan':
        return Icons.volume_up_rounded;
      case 'alarm':
        return Icons.alarm_rounded;
      case 'silent':
        return Icons.vibration_rounded;
      default:
        return Icons.notifications_off_outlined;
    }
  }

  String _modeLabel(String mode) {
    switch (mode) {
      case 'adzan':
        return AppLang.t('mode_adzan');
      case 'alarm':
        return AppLang.t('mode_alarm');
      case 'silent':
        return AppLang.t('mode_silent');
      default:
        return AppLang.t('mode_off');
    }
  }
  Widget _buildBody() {
    final pt = AdhanScheduler.computePrayerTimes(_lat, _lng, date: _now);
    final yesterdayPt = AdhanScheduler.computePrayerTimes(_lat, _lng, date: _now.subtract(const Duration(days: 1)));
    final tomorrowPt = AdhanScheduler.computePrayerTimes(_lat, _lng, date: _now.add(const Duration(days: 1)));
    final imsakTime = pt.fajr.subtract(const Duration(minutes: 10));

    final list = [
      {'key': 'Imsak', 'label': AppLang.t('p_imsak'), 'time': imsakTime, 'hasBell': false},
      {'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': pt.fajr, 'hasBell': true},
      {'key': 'Terbit', 'label': AppLang.t('p_terbit'), 'time': pt.sunrise, 'hasBell': false},
      {'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': pt.dhuhr, 'hasBell': true},
      {'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': pt.asr, 'hasBell': true},
      {'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': pt.maghrib, 'hasBell': true},
      {'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': pt.isha, 'hasBell': true},
    ];

    final fivePrayers = [
      {'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': pt.fajr},
      {'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': pt.dhuhr},
      {'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': pt.asr},
      {'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': pt.maghrib},
      {'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': pt.isha},
    ];

    Map<String, dynamic> activePrayer = {'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': yesterdayPt.isha};
    Map<String, dynamic> nextPrayer = {'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': tomorrowPt.fajr};

    for (int i = 0; i < fivePrayers.length; i++) {
      final t = fivePrayers[i]['time'] as DateTime;
      if (_now.isBefore(t)) {
        nextPrayer = fivePrayers[i];
        activePrayer = i == 0
            ? {'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': yesterdayPt.isha}
            : fivePrayers[i - 1];
        break;
      }
      if (i == fivePrayers.length - 1) {
        activePrayer = fivePrayers[i];
        nextPrayer = {'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': tomorrowPt.fajr};
      }
    }

    final activeStart = activePrayer['time'] as DateTime;
    final nextStart = nextPrayer['time'] as DateTime;
    final totalSpan = nextStart.difference(activeStart);
    final elapsed = _now.difference(activeStart);
    final remaining = nextStart.difference(_now);
    final isFirstHalf = elapsed.inSeconds < (totalSpan.inSeconds ~/ 2);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final brand = Theme.of(context).primaryColor;
    final bannerBg = isDark ? const Color(0xFF1C1C1C) : brand;
    final darkBtnFg = isDark ? const Color(0xFF111111) : brand;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarColor: isDark ? const Color(0xFF141414) : brand,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF0A0A0A), Color(0xFF121212)]
                    : [brand, Color.lerp(brand, Colors.black, 0.28)!],
              ),
            ),
          ),
          Positioned.fill(
            child: Image.asset(
              'assets/banners/bg_prayer.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              Container(
                width: double.infinity,
                height: 122,
                decoration: BoxDecoration(
                  color: bannerBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(children: [
                              const Icon(Icons.location_on_rounded, color: Colors.white70, size: 16),
                              const SizedBox(width: 5),
                              Expanded(
                                child: _RunningCityText(
                                  text: _cityName.isNotEmpty ? _cityName : AppLang.t('city'),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () => _refreshGps(forceGps: true),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: _isSyncing
                                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                      : const Icon(Icons.my_location_rounded, color: Colors.white, size: 18),
                                ),
                              ),
                            ]),
                            const SizedBox(height: 2),
                            Text(_formatHijriDate(_now), style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                            const SizedBox(height: 11),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (isFirstHalf) ...[
                                        Text(
                                          _formatPassedTitle(activePrayer['label'] as String),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5),
                                        ),
                                        Text(
                                          _formatElapsedText(elapsed),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ] else ...[
                                        Text(
                                          _formatNextTitle(nextPrayer['label'] as String),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5),
                                        ),
                                        Text(
                                          _formatCountdown(remaining),
                                          style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 14, letterSpacing: 0.8),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (_isPlayingTest) ...[
                                  const SizedBox(width: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () async {
                                      await AdhanScheduler.stopFullAdhanAudio();
                                      if (mounted) setState(() => _isPlayingTest = false);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _AdhanWaveBars(color: brand),
                                          const SizedBox(width: 5),
                                          Icon(Icons.stop_rounded, size: 15, color: brand),
                                          const SizedBox(width: 2),
                                          Text(
                                            AppLang.t('stop'),
                                            style: TextStyle(color: brand, fontWeight: FontWeight.bold, fontSize: 11.5),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ...list.map((item) {
                final key = item['key'] as String;
                final label = item['label'] as String;
                final time = item['time'] as DateTime;
                final hasBell = item['hasBell'] as bool;
                final mode = _modes[key] ?? 'silent';
                final isNextRow = nextPrayer['key'] == key;
                final isAdzan = mode == 'adzan';

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: isNextRow ? FontWeight.bold : FontWeight.w600,
                                      fontSize: 14.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                if (isNextRow) ...[
                                  const SizedBox(width: 7),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      AppLang.t('next_prayer'),
                                      style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            child: Text(
                              _fmtTime(time),
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (hasBell)
                            SizedBox(
                              width: 84,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => _showModeSelector(key, label),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isAdzan ? Colors.white : Colors.white.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    Icon(_modeIcon(mode), size: 14, color: isAdzan ? darkBtnFg : Colors.white70),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _modeLabel(mode),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isAdzan ? darkBtnFg : Colors.white70),
                                      ),
                                    ),
                                  ]),
                                ),
                              ),
                            )
                          else
                            const SizedBox(width: 84),
                        ],
                      ),
                    ),
                    const Divider(color: Colors.white12, height: 1),
                ],
              );
            }),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  Icon(
                    _adhanVolume <= 0.01 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.white70,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: const Color(0xFFE0E0E0),
                        overlayColor: Colors.white.withOpacity(0.16),
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                        trackHeight: 2.5,
                      ),
                      child: Slider(
                        value: _adhanVolume,
                        min: 0.0,
                        max: 1.0,
                        divisions: 20,
                        onChanged: (val) {
                          setState(() => _adhanVolume = val);
                          AdhanScheduler.setAdhanVolume(val);
                        },
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${(_adhanVolume * 100).round()}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                  ),
                  onPressed: () async {
                    if (_isPlayingTest) {
                      await AdhanScheduler.stopFullAdhanAudio();
                      setState(() => _isPlayingTest = false);
                    } else {
                      setState(() => _isPlayingTest = true);
                      await AdhanScheduler.playFullAdhanAudio(isSubuh: false);
                    }
                  },
                  icon: Icon(_isPlayingTest ? Icons.stop_rounded : Icons.volume_up_rounded, size: 18),
                  label: Text(_isPlayingTest ? AppLang.t('stop') : AppLang.t('test_adhan'), style: const TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                  ),
                  onPressed: () async {
                    final msg = await AdhanScheduler.scheduleTestAdhanIn5Seconds();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 4), content: Text('$msg (5s)')));
                    }
                  },
                  icon: const Icon(Icons.notifications_active_outlined, size: 18),
                  label: Text(AppLang.t('test_notif'), style: const TextStyle(fontSize: 12)),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _openGlobalAdhanWaveSheet(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.amberAccent.withOpacity(0.20),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.public_rounded, color: Colors.amberAccent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Flexible(
                                child: Text(
                                  'Gelombang Adzan Dunia',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: Colors.greenAccent.withOpacity(0.25),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text('LIVE 24J', style: TextStyle(color: Colors.greenAccent, fontSize: 9.5, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _getLiveGlobalAdhanSummary(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 22),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 62),
          ],
        ),
        if (!_hasPinnedWidget)
          Positioned(
            left: 16,
            bottom: 26,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _requestPinHomeWidget,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white38),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.widgets_rounded, color: Colors.white, size: 15),
                    SizedBox(width: 6),
                    Text('+ Widget', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) return _buildBody();
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('tab_prayer'))),
      body: _buildBody(),
    );
  }
}
class _RunningCityText extends StatefulWidget {
  final String text;
  final TextStyle style;
  const _RunningCityText({required this.text, required this.style});

  @override
  State<_RunningCityText> createState() => _RunningCityTextState();
}

class _RunningCityTextState extends State<_RunningCityText> {
  final ScrollController _ctrl = ScrollController();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startMarquee());
  }

  @override
  void didUpdateWidget(covariant _RunningCityText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _timer?.cancel();
      if (_ctrl.hasClients) _ctrl.jumpTo(0.0);
      WidgetsBinding.instance.addPostFrameCallback((_) => _startMarquee());
    }
  }

  void _startMarquee() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 45), (_) {
      if (!mounted || !_ctrl.hasClients) return;
      final max = _ctrl.position.maxScrollExtent;
      if (max <= 0) return;
      final next = _ctrl.offset + 1.0;
      if (next >= max) {
        _ctrl.jumpTo(0.0);
      } else {
        _ctrl.jumpTo(next);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _ctrl,
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Text('${widget.text}      ', maxLines: 1, style: widget.style),
    );
  }
}

class _PrayerBannerPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withOpacity(0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    const spacing = 36.0;
    for (double x = size.width * 0.42; x < size.width + spacing; x += spacing) {
      for (double y = 0; y < size.height + spacing; y += spacing) {
        final c = Offset(x, y);
        canvas.drawCircle(c, 13, p);
        final path = Path();
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final r = i.isEven ? 15.0 : 7.0;
          final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AdhanWaveBars extends StatefulWidget {
  final Color color;
  const _AdhanWaveBars({required this.color});

  @override
  State<_AdhanWaveBars> createState() => _AdhanWaveBarsState();
}

class _AdhanWaveBarsState extends State<_AdhanWaveBars> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final v = _ctrl.value;
        final h1 = 5.0 + (8.0 * v);
        final h2 = 13.0 - (7.0 * v);
        final h3 = 6.0 + (7.0 * (1.0 - v));
        return SizedBox(
          width: 13,
          height: 14,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(width: 3, height: h1, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 3, height: h2, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 3, height: h3, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
            ],
          ),
        );
      },
    );
  }
}
class _WorldCityNode {
  final String name;
  final double lat;
  final double lng;
  final double tzOffsetHours;
  const _WorldCityNode(this.name, this.lat, this.lng, this.tzOffsetHours);
}

const List<_WorldCityNode> _worldCities = [
  _WorldCityNode('Merauke', -8.4932, 140.4018, 9.0),
  _WorldCityNode('Jayapura', -2.5916, 140.6690, 9.0),
  _WorldCityNode('Sorong', -0.8762, 131.2558, 9.0),
  _WorldCityNode('Ambon', -3.6954, 128.1814, 9.0),
  _WorldCityNode('Manado', 1.4748, 124.8421, 8.0),
  _WorldCityNode('Makassar', -5.1477, 119.4327, 8.0),
  _WorldCityNode('Balikpapan', -1.2379, 116.8529, 8.0),
  _WorldCityNode('Denpasar', -8.6705, 115.2126, 8.0),
  _WorldCityNode('Surabaya', -7.2575, 112.7521, 7.0),
  _WorldCityNode('Semarang', -6.9667, 110.4167, 7.0),
  _WorldCityNode('Jakarta', -6.2088, 106.8456, 7.0),
  _WorldCityNode('Palembang', -2.9761, 104.7754, 7.0),
  _WorldCityNode('Padang', -0.9471, 100.4172, 7.0),
  _WorldCityNode('Medan', 3.5952, 98.6722, 7.0),
  _WorldCityNode('Banda Aceh', 5.5483, 95.3238, 7.0),
  _WorldCityNode('Kuala Lumpur', 3.1390, 101.6869, 8.0),
  _WorldCityNode('Singapura', 1.3521, 103.8198, 8.0),
  _WorldCityNode('Brunei', 4.9031, 114.9398, 8.0),
  _WorldCityNode('Manila', 14.5995, 120.9842, 8.0),
  _WorldCityNode('Hong Kong', 22.3193, 114.1694, 8.0),
  _WorldCityNode('Taipei', 25.0330, 121.5654, 8.0),
  _WorldCityNode('Seoul', 37.5665, 126.9780, 9.0),
  _WorldCityNode('Tokyo', 35.6762, 139.6503, 9.0),
  _WorldCityNode('Sydney', -33.8688, 151.2093, 10.0),
  _WorldCityNode('Melbourne', -37.8136, 144.9631, 10.0),
  _WorldCityNode('Perth', -31.9505, 115.8605, 8.0),
  _WorldCityNode('Auckland', -36.8485, 174.7633, 12.0),
  _WorldCityNode('Suva Fiji', -18.1416, 178.4419, 12.0),
  _WorldCityNode('Bangkok', 13.7563, 100.5018, 7.0),
  _WorldCityNode('Yangon', 16.8409, 96.1735, 6.5),
  _WorldCityNode('Dhaka', 23.8103, 90.4125, 6.0),
  _WorldCityNode('Kolkata', 22.5726, 88.3639, 5.5),
  _WorldCityNode('New Delhi', 28.6139, 77.2090, 5.5),
  _WorldCityNode('Mumbai', 19.0760, 72.8777, 5.5),
  _WorldCityNode('Karachi', 24.8607, 67.0011, 5.0),
  _WorldCityNode('Lahore', 31.5204, 74.3587, 5.0),
  _WorldCityNode('Kabul', 34.5553, 69.2075, 4.5),
  _WorldCityNode('Tashkent', 41.2995, 69.2401, 5.0),
  _WorldCityNode('Almaty', 43.2220, 76.8512, 6.0),
  _WorldCityNode('Muscat', 23.5880, 58.3829, 4.0),
  _WorldCityNode('Dubai', 25.2048, 55.2708, 4.0),
  _WorldCityNode('Doha', 25.2854, 51.5310, 3.0),
  _WorldCityNode('Riyadh', 24.7136, 46.6753, 3.0),
  _WorldCityNode('Kuwait', 29.3759, 47.9774, 3.0),
  _WorldCityNode('Baghdad', 33.3152, 44.3661, 3.0),
  _WorldCityNode('Teheran', 35.6892, 51.3890, 3.5),
  _WorldCityNode('Makkah', 21.4225, 39.8262, 3.0),
  _WorldCityNode('Madinah', 24.4672, 39.6024, 3.0),
  _WorldCityNode('Sanaa', 15.3694, 44.1910, 3.0),
  _WorldCityNode('Yerusalem', 31.7683, 35.2137, 2.0),
  _WorldCityNode('Amman', 31.9454, 35.9284, 3.0),
  _WorldCityNode('Damaskus', 33.5138, 36.2765, 3.0),
  _WorldCityNode('Beirut', 33.8938, 35.5018, 2.0),
  _WorldCityNode('Kairo', 30.0444, 31.2357, 2.0),
  _WorldCityNode('Khartoum', 15.5007, 32.5599, 2.0),
  _WorldCityNode('Nairobi', -1.2921, 36.8219, 3.0),
  _WorldCityNode('Cape Town', -33.9249, 18.4241, 2.0),
  _WorldCityNode('Istanbul', 41.0082, 28.9784, 3.0),
  _WorldCityNode('Ankara', 39.9334, 32.8597, 3.0),
  _WorldCityNode('Moskow', 55.7558, 37.6173, 3.0),
  _WorldCityNode('Athena', 37.9838, 23.7275, 2.0),
  _WorldCityNode('Roma', 41.9028, 12.4964, 1.0),
  _WorldCityNode('Berlin', 52.5200, 13.4050, 1.0),
  _WorldCityNode('Paris', 48.8566, 2.3522, 1.0),
  _WorldCityNode('Madrid', 40.4168, -3.7038, 1.0),
  _WorldCityNode('London', 51.5074, -0.1278, 0.0),
  _WorldCityNode('Aljir', 36.7538, 3.0588, 1.0),
  _WorldCityNode('Tunis', 36.8065, 10.1815, 1.0),
  _WorldCityNode('Tripoli', 32.8872, 13.1913, 1.0),
  _WorldCityNode('Casablanca', 33.5731, -7.5898, 1.0),
  _WorldCityNode('Lagos', 6.5244, 3.3792, 1.0),
  _WorldCityNode('Accra', 5.6037, -0.1870, 0.0),
  _WorldCityNode('Dakar', 14.7167, -17.4677, 0.0),
  _WorldCityNode('Reykjavik', 64.1466, -21.9426, 0.0),
  _WorldCityNode('Sao Paulo', -23.5505, -46.6333, -3.0),
  _WorldCityNode('Buenos Aires', -34.6037, -58.3816, -3.0),
  _WorldCityNode('Santiago', -33.4489, -70.6693, -4.0),
  _WorldCityNode('Bogota', 4.7110, -74.0721, -5.0),
  _WorldCityNode('New York', 40.7128, -74.0060, -5.0),
  _WorldCityNode('Toronto', 43.6532, -79.3832, -5.0),
  _WorldCityNode('Chicago', 41.8781, -87.6298, -6.0),
  _WorldCityNode('Mexico City', 19.4326, -99.1332, -6.0),
  _WorldCityNode('Los Angeles', 34.0522, -118.2437, -8.0),
  _WorldCityNode('Honolulu', 21.3069, -157.8583, -10.0),
];

class _CityAdhanStatus {
  final _WorldCityNode city;
  final String prayerName;
  final int diffMinutes;
  final String localTimeText;
  const _CityAdhanStatus({
    required this.city,
    required this.prayerName,
    required this.diffMinutes,
    required this.localTimeText,
  });
}

extension _GlobalAdhanWaveExt on _PrayerQiblaPageState {
  List<_CityAdhanStatus> _evaluateGlobalAdhanWaves(DateTime nowUtc) {
    final results = <_CityAdhanStatus>[];
    final allNodes = <_WorldCityNode>[
      _WorldCityNode(_cityName.isNotEmpty ? _cityName : 'Lokasi Anda', _lat, _lng, _now.timeZoneOffset.inMinutes / 60.0),
      ..._worldCities,
    ];

    for (final node in allNodes) {
      final offsetMins = (node.tzOffsetHours * 60).round();
      final cityLocalNow = nowUtc.add(Duration(minutes: offsetMins));
      final pt = AdhanScheduler.computePrayerTimes(node.lat, node.lng, date: cityLocalNow);

      DateTime alignLocal(DateTime raw) {
        final u = raw.toUtc().add(Duration(minutes: offsetMins));
        return DateTime.utc(cityLocalNow.year, cityLocalNow.month, cityLocalNow.day, u.hour, u.minute);
      }

      final prayers = <String, DateTime>{
        'Subuh': alignLocal(pt.fajr),
        'Dzuhur': alignLocal(pt.dhuhr),
        'Ashar': alignLocal(pt.asr),
        'Maghrib': alignLocal(pt.maghrib),
        'Isya': alignLocal(pt.isha),
      };

      for (final entry in prayers.entries) {
        final diff = cityLocalNow.difference(entry.value).inMinutes;
        if (diff >= 0 && diff <= 12) {
          final hh = entry.value.hour.toString().padLeft(2, '0');
          final mm = entry.value.minute.toString().padLeft(2, '0');
          results.add(_CityAdhanStatus(
            city: node,
            prayerName: entry.key,
            diffMinutes: diff,
            localTimeText: '$hh:$mm',
          ));
          break;
        }
      }
    }
    results.sort((a, b) => a.diffMinutes.compareTo(b.diffMinutes));
    return results;
  }

  String _getLiveGlobalAdhanSummary() {
    final active = _evaluateGlobalAdhanWaves(DateTime.now().toUtc());
    if (active.isEmpty) {
      return 'Ketuk untuk melihat gelombang adzan 24 jam di seluruh bumi';
    }
    final top = active.take(2).map((e) => '${e.prayerName} di ${e.city.name}').join(' • ');
    return 'Berkumandang: $top';
  }

  void _openGlobalAdhanWaveSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E1B16),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _GlobalAdhanWaveSheet(
        evaluateFn: _evaluateGlobalAdhanWaves,
        userLat: _lat,
        userLng: _lng,
        userCity: _cityName.isNotEmpty ? _cityName : 'Lokasi Anda',
      ),
    );
  }
}
class _GlobalAdhanWaveSheet extends StatefulWidget {
  final List<_CityAdhanStatus> Function(DateTime nowUtc) evaluateFn;
  final double userLat;
  final double userLng;
  final String userCity;
  const _GlobalAdhanWaveSheet({
    required this.evaluateFn,
    required this.userLat,
    required this.userLng,
    required this.userCity,
  });

  @override
  State<_GlobalAdhanWaveSheet> createState() => _GlobalAdhanWaveSheetState();
}

class _GlobalAdhanWaveSheetState extends State<_GlobalAdhanWaveSheet> with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late Timer _clockTimer;
  DateTime _nowUtc = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
    _clockTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() => _nowUtc = DateTime.now().toUtc());
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _clockTimer.cancel();
    super.dispose();
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeWaves = widget.evaluateFn(_nowUtc);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.public_rounded, color: Colors.amberAccent, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Gelombang Adzan Dunia (24 Jam)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16.5)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Colors.greenAccent.withOpacity(0.20), borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    '${_nowUtc.hour.toString().padLeft(2, '0')}:${_nowUtc.minute.toString().padLeft(2, '0')} UTC',
                    style: const TextStyle(color: Colors.greenAccent, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Bumi berotasi 1° setiap 4 menit — adzan 5 waktu terus menyapu dari timur ke barat tanpa henti sepanjang hari.',
              style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                height: 195,
                decoration: BoxDecoration(
                  color: const Color(0xFF091310),
                  border: Border.all(color: Colors.white12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (_, __) => CustomPaint(
                    painter: _WorldAdhanMapPainter(
                      nowUtc: _nowUtc,
                      pulse: _pulseCtrl.value,
                      activeWaves: activeWaves,
                      userLat: widget.userLat,
                      userLng: widget.userLng,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _legendDot(Colors.amberAccent, 'Adzan Berkumandang'),
                _legendDot(Colors.cyanAccent, 'Lokasi Anda'),
                _legendDot(Colors.white38, 'Kota Dunia'),
              ],
            ),
            const SizedBox(height: 12),
            if (activeWaves.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(12)),
                child: const Text(
                  'Gelombang adzan sedang bergerak melintasi samudera menuju kota berikutnya.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 165),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: activeWaves.length,
                  separatorBuilder: (_, __) => const Divider(color: Colors.white12, height: 1),
                  itemBuilder: (_, idx) {
                    final item = activeWaves[idx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.graphic_eq_rounded, color: Colors.amberAccent, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('${item.city.name} • Adzan ${item.prayerName}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                          ),
                          Text(
                            item.diffMinutes == 0 ? 'Baru masuk (${item.localTimeText})' : '${item.diffMinutes}m lalu (${item.localTimeText})',
                            style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
class _WorldAdhanMapPainter extends CustomPainter {
  final DateTime nowUtc;
  final double pulse;
  final List<_CityAdhanStatus> activeWaves;
  final double userLat;
  final double userLng;

  _WorldAdhanMapPainter({
    required this.nowUtc,
    required this.pulse,
    required this.activeWaves,
    required this.userLat,
    required this.userLng,
  });

  Offset _toCanvas(double lat, double lng, Size size) {
    final x = ((lng + 180.0) / 360.0) * size.width;
    final y = ((90.0 - lat) / 180.0) * size.height;
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = Colors.white.withOpacity(0.06)..strokeWidth = 0.7;
    for (int i = 1; i < 6; i++) {
      final y = size.height * (i / 6);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    for (int i = 1; i < 12; i++) {
      final x = size.width * (i / 12);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    final landPaint = Paint()..color = const Color(0xFF1D3B30);
    final continents = <List<Offset>>[
      [const Offset(-165, 65), const Offset(-60, 65), const Offset(-80, 15), const Offset(-120, 25)],
      [const Offset(-80, 10), const Offset(-35, -5), const Offset(-55, -55), const Offset(-75, -45)],
      [const Offset(-10, 60), const Offset(45, 65), const Offset(40, 36), const Offset(-8, 36)],
      [const Offset(-17, 34), const Offset(50, 12), const Offset(35, -34), const Offset(12, -34), const Offset(-15, 10)],
      [const Offset(35, 38), const Offset(145, 65), const Offset(140, 10), const Offset(95, 5), const Offset(60, 22), const Offset(35, 15)],
      [const Offset(95, 5), const Offset(141, 0), const Offset(141, -10), const Offset(95, -8)],
      [const Offset(113, -12), const Offset(153, -15), const Offset(148, -38), const Offset(115, -34)],
    ];
    for (final poly in continents) {
      final path = Path();
      for (int i = 0; i < poly.length; i++) {
        final pt = _toCanvas(poly[i].dy, poly[i].dx, size);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, landPaint);
    }

    final utcHours = nowUtc.hour + (nowUtc.minute / 60.0);
    final sunLng = (12.0 - utcHours) * 15.0;
    final nightPaint = Paint()..color = Colors.black.withOpacity(0.42);
    for (int col = 0; col < 72; col++) {
      final lng = -180.0 + (col * 5.0) + 2.5;
      double diff = (lng - sunLng).abs() % 360.0;
      if (diff > 180.0) diff = 360.0 - diff;
      if (diff > 90.0) {
        final x0 = (col / 72.0) * size.width;
        final w = (size.width / 72.0) + 0.5;
        canvas.drawRect(Rect.fromLTWH(x0, 0, w, size.height), nightPaint);
      }
    }

    final dotPaint = Paint()..color = Colors.white38;
    for (final c in _worldCities) {
      canvas.drawCircle(_toCanvas(c.lat, c.lng, size), 2.0, dotPaint);
    }

    final userPt = _toCanvas(userLat, userLng, size);
    canvas.drawCircle(userPt, 3.5, Paint()..color = Colors.cyanAccent);

    for (final w in activeWaves) {
      final pt = _toCanvas(w.city.lat, w.city.lng, size);
      final ringRadius = 4.0 + (16.0 * pulse);
      final ringPaint = Paint()
        ..color = Colors.amberAccent.withOpacity((1.0 - pulse) * 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(pt, ringRadius, ringPaint);
      canvas.drawCircle(pt, 3.6, Paint()..color = Colors.amberAccent);
    }
  }

  @override
  bool shouldRepaint(covariant _WorldAdhanMapPainter oldDelegate) => true;
}
