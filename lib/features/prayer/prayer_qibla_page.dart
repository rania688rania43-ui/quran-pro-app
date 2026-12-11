import 'dart:async';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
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

class _PrayerQiblaPageState extends State<PrayerQiblaPage> {
  double _lat = -6.2446;
  double _lng = 106.7835;
  String _cityName = '';
  bool _isSyncing = false;
  bool _isPlayingTest = false;
  late Timer _ticker;
  DateTime _now = DateTime.now();

  Map<String, String> _modes = {
    'Subuh': 'adzan',
    'Dzuhur': 'adzan',
    'Ashar': 'adzan',
    'Maghrib': 'adzan',
    'Isya': 'adzan',
  };

  static const Color _darkGreen = Color(0xFF1E5641);

  @override
  void initState() {
    super.initState();
    _loadSavedDataAndMaybeAskLocation();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  Future<void> _loadSavedDataAndMaybeAskLocation() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _lat = prefs.getDouble('saved_lat') ?? -6.2446;
      _lng = prefs.getDouble('saved_lng') ?? 106.7835;
      _cityName = prefs.getString('saved_city_name') ?? '';
      for (final k in _modes.keys) {
        _modes[k] = prefs.getString('prayer_mode_$k') ?? 'adzan';
      }
    });

    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
      await _refreshGps(forceGps: false);
    } else if (perm == LocationPermission.denied && mounted) {
      _showLocationDisclosureDialog();
    }
  }

  void _showLocationDisclosureDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Informasi', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'Aplikasi ini membutuhkan izin Lokasi agar dapat menghitung jadwal shalat dengan tepat sesuai lokasi Anda berada.',
          style: TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _refreshGps(forceGps: true);
            },
            child: Text(AppLang.t('continue_read'), style: const TextStyle(fontWeight: FontWeight.bold, color: _darkGreen)),
          ),
        ],
      ),
    );
  }
  Future<void> _refreshGps({bool forceGps = true}) async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    await AdhanScheduler.syncLocationAndSchedule(forceGps: forceGps, context: context);
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _lat = prefs.getDouble('saved_lat') ?? _lat;
      _lng = prefs.getDouble('saved_lng') ?? _lng;
      _cityName = prefs.getString('saved_city_name') ?? _cityName;
      _isSyncing = false;
    });
  }

  Future<void> _setPrayerMode(String prayerKey, String mode) async {
    if (mode == 'adzan' || mode == 'alarm') {
      await AdhanScheduler.requestNotificationAndAlarmPermissions();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('prayer_mode_$prayerKey', mode);
    if (!mounted) return;
    setState(() => _modes[prayerKey] = mode);
    final pt = AdhanScheduler.computePrayerTimes(_lat, _lng);
    await AdhanScheduler.scheduleAllPrayers(pt);
  }

  void _showModeSelector(String prayerKey, String prayerLabel) {
    final current = _modes[prayerKey] ?? 'adzan';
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
            activeColor: _darkGreen,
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

  Widget _buildBody(Color primary) {
    final pt = AdhanScheduler.computePrayerTimes(_lat, _lng, date: _now);
    final list = [
      {'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'time': pt.fajr, 'hasBell': true},
      {'key': 'Terbit', 'label': AppLang.t('p_terbit'), 'time': pt.sunrise, 'hasBell': false},
      {'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'time': pt.dhuhr, 'hasBell': true},
      {'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'time': pt.asr, 'hasBell': true},
      {'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'time': pt.maghrib, 'hasBell': true},
      {'key': 'Isya', 'label': AppLang.t('p_isya'), 'time': pt.isha, 'hasBell': true},
    ];

    Map<String, dynamic> nextPrayer = list.first;
    DateTime nextTime = (list.first['time'] as DateTime).add(const Duration(days: 1));
    for (final item in list) {
      final t = item['time'] as DateTime;
      if (t.isAfter(_now)) {
        nextPrayer = item;
        nextTime = t;
        break;
      }
    }
    final diff = nextTime.difference(_now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_darkGreen, Color(0xFF2E7D5B)]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.location_on_rounded, color: Colors.white70, size: 16),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _cityName.isNotEmpty ? _cityName : AppLang.t('city'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                ),
                InkWell(
                  onTap: () => _refreshGps(forceGps: true),
                  child: _isSyncing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.my_location_rounded, color: Colors.white, size: 18),
                ),
              ]),
              const SizedBox(height: 4),
              Text(_formatHijriDate(_now), style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
              const Divider(color: Colors.white24, height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(AppLang.t('next_prayer'), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    Text(
                      '${nextPrayer['label']} • ${_fmtTime(nextTime)}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ]),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.16), borderRadius: BorderRadius.circular(12)),
                    child: Text(
                      '-${_formatCountdown(diff)}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            onPressed: () => AdhanScheduler.openBatteryAndAlarmSettings(),
            icon: const Icon(Icons.settings_suggest_outlined, size: 16, color: _darkGreen),
            label: const Text(
              'Adzan / Notifikasi tidak muncul? Atur Baterai & Alarm',
              style: TextStyle(fontSize: 12, color: _darkGreen, decoration: TextDecoration.underline),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ...list.map((item) {
          final key = item['key'] as String;
          final label = item['label'] as String;
          final time = item['time'] as DateTime;
          final hasBell = item['hasBell'] as bool;
          final mode = _modes[key] ?? 'adzan';
          final isNext = nextPrayer['key'] == key;

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: isNext ? const BorderSide(color: _darkGreen, width: 1.4) : BorderSide.none,
            ),
            child: ListTile(
              dense: true,
              title: Text(label, style: TextStyle(fontWeight: isNext ? FontWeight.bold : FontWeight.w600, fontSize: 14.5)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_fmtTime(time), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isNext ? _darkGreen : null)),
                  if (hasBell) ...[
                    const SizedBox(width: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _showModeSelector(key, label),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: mode == 'off' ? Colors.grey.withOpacity(0.12) : _darkGreen.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(_modeIcon(mode), size: 16, color: mode == 'off' ? Colors.grey : _darkGreen),
                          const SizedBox(width: 4),
                          Text(_modeLabel(mode), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: mode == 'off' ? Colors.grey : _darkGreen)),
                        ]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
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
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _darkGreen, foregroundColor: Colors.white),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    if (widget.embedded) return _buildBody(primary);
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('tab_prayer'))),
      body: _buildBody(primary),
    );
  }
}
