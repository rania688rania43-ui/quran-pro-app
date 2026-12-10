import 'dart:async';
import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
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

class _PrayerQiblaPageState extends State<PrayerQiblaPage> with SingleTickerProviderStateMixin {
  String _locationName = 'Jakarta Selatan, Indonesia';
  PrayerTimes? _prayerTimes;
  final AudioPlayer _adhanPlayer = AudioPlayer();
  bool _isPlayingAdhan = false;
  String _playingTrack = '';
  Timer? _minuteTimer;
  late AnimationController _blinkController;

  static const Color _darkGreen = Color(0xFF1E5641);

  final Map<String, String> _prayerModes = {
    'Subuh': 'adzan',
    'Dzuhur': 'adzan',
    'Ashar': 'adzan',
    'Maghrib': 'adzan',
    'Isya': 'adzan',
  };

  @override
  void initState() {
    super.initState();
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);

    _adhanPlayer.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: true,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gain,
      ),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
    ));
    _adhanPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() { _isPlayingAdhan = false; _playingTrack = ''; });
    });
    _loadInstantFromSaved();
    _minuteTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadInstantFromSaved() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in _prayerModes.keys) {
      _prayerModes[k] = prefs.getString('prayer_mode_$k') ?? 'adzan';
    }
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final name = prefs.getString('saved_city_name') ?? 'Jakarta Selatan, Indonesia';
    if (!mounted) return;
    setState(() {
      _locationName = name;
      _prayerTimes = AdhanScheduler.computePrayerTimes(lat, lng);
    });
  }
  void _showLocationPicker() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(children: [
          Icon(Icons.my_location_rounded, color: _darkGreen, size: 22),
          SizedBox(width: 8),
          Expanded(child: Text('Perbarui Lokasi GPS', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        content: Text(
          'Lokasi saat ini:\n$_locationName\n\nPerbarui titik koordinat GPS sekarang agar jadwal shalat menyesuaikan posisi terbaru Anda?',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: _darkGreen, foregroundColor: Colors.white),
            icon: const Icon(Icons.gps_fixed_rounded, size: 16),
            label: const Text('Perbarui Sekarang'),
            onPressed: () async {
              Navigator.pop(ctx);
              await AdhanScheduler.syncLocationAndSchedule(forceGps: true, context: context);
              await _loadInstantFromSaved();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Lokasi diperbarui: $_locationName')),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAdhanSound(String fileName) async {
    await AdhanScheduler.stopFullAdhanAudio();
    if (_isPlayingAdhan && _playingTrack == fileName) {
      await _adhanPlayer.stop();
      setState(() { _isPlayingAdhan = false; _playingTrack = ''; });
      return;
    }
    try {
      await _adhanPlayer.stop();
      await _adhanPlayer.setReleaseMode(ReleaseMode.stop);
      await _adhanPlayer.setVolume(1.0);
      await _adhanPlayer.play(AssetSource('audio/$fileName'));
      setState(() { _isPlayingAdhan = true; _playingTrack = fileName; });
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal memutar adzan: $err')));
    }
  }

  void _showBellModeSheet(String prayerKey, String displayPrayerName, Color primary) {
    String selectedMode = _prayerModes[prayerKey] ?? 'adzan';
    final options = [
      {'mode': 'adzan', 'title': AppLang.t('mode_adzan'), 'sub': prayerKey == 'Subuh' ? 'Full Fajr Adhan' : 'Full Adhan audio', 'icon': Icons.volume_up_rounded},
      {'mode': 'alarm', 'title': AppLang.t('mode_alarm'), 'sub': 'Default device alarm tone', 'icon': Icons.notifications_active_rounded},
      {'mode': 'silent', 'title': AppLang.t('mode_silent'), 'sub': 'Vibrate only without sound', 'icon': Icons.vibration_rounded},
      {'mode': 'off', 'title': AppLang.t('mode_off'), 'sub': 'Disable alert for this prayer', 'icon': Icons.notifications_off_outlined},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(displayPrayerName, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
              const Divider(),
              ...options.map((o) {
                final m = o['mode'] as String;
                final isSel = m == selectedMode;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    setModalState(() => selectedMode = m);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('prayer_mode_$prayerKey', m);
                    if (mounted) setState(() => _prayerModes[prayerKey] = m);
                    if (_prayerTimes != null) await AdhanScheduler.scheduleAllPrayers(_prayerTimes!);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Row(children: [
                      Icon(o['icon'] as IconData, color: isSel ? primary : Colors.grey, size: 22),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o['title'] as String, style: TextStyle(fontSize: 14, fontWeight: isSel ? FontWeight.bold : FontWeight.w500)),
                        Text(o['sub'] as String, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                      ])),
                      if (isSel) Icon(Icons.check_circle_rounded, color: primary, size: 20),
                    ]),
                  ),
                );
              }),
              const Divider(),
              OutlinedButton.icon(
                icon: const Icon(Icons.done_all_rounded, size: 17),
                label: const Text('Apply to All Prayers', style: TextStyle(fontSize: 12.5)),
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  for (final k in _prayerModes.keys) {
                    _prayerModes[k] = selectedMode;
                    await prefs.setString('prayer_mode_$k', selectedMode);
                  }
                  if (mounted) setState(() {});
                  if (_prayerTimes != null) await AdhanScheduler.scheduleAllPrayers(_prayerTimes!);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  IconData _iconForMode(String mode) {
    if (mode == 'adzan') return Icons.volume_up_rounded;
    if (mode == 'alarm') return Icons.notifications_active_rounded;
    if (mode == 'silent') return Icons.vibration_rounded;
    return Icons.notifications_off_outlined;
  }

  String _labelForMode(String mode) {
    if (mode == 'adzan') return AppLang.t('mode_adzan');
    if (mode == 'alarm') return AppLang.t('mode_alarm');
    if (mode == 'silent') return AppLang.t('mode_silent');
    return AppLang.t('mode_off');
  }

  String _formatDurationText(Duration diff, {required bool isPast}) {
    final totalMins = diff.inMinutes.abs();
    final suffix = isPast ? AppLang.t('ago') : AppLang.t('left');
    if (totalMins == 0) return '0 ${AppLang.t('min_short')} $suffix';
    final hours = totalMins ~/ 60;
    final mins = totalMins % 60;
    if (hours > 0 && mins > 0) return '$hours ${AppLang.t('hour_short')} $mins ${AppLang.t('min_short')} $suffix';
    if (hours > 0) return '$hours ${AppLang.t('hour_short')} $suffix';
    return '$mins ${AppLang.t('min_short')} $suffix';
  }

  String _nextPrayerBannerText(PrayerTimes t) {
    final next = t.nextPrayer();
    if (next == Prayer.fajr) return '${AppLang.t('p_subuh')} (${_fmt(t.fajr)})';
    if (next == Prayer.sunrise) return '${AppLang.t('p_terbit')} (${_fmt(t.sunrise)})';
    if (next == Prayer.dhuhr) return '${AppLang.t('p_dzuhur')} (${_fmt(t.dhuhr)})';
    if (next == Prayer.asr) return '${AppLang.t('p_ashar')} (${_fmt(t.asr)})';
    if (next == Prayer.maghrib) return '${AppLang.t('p_maghrib')} (${_fmt(t.maghrib)})';
    if (next == Prayer.isha) return '${AppLang.t('p_isya')} (${_fmt(t.isha)})';
    return '${AppLang.t('p_subuh')} (${_fmt(t.fajr)})';
  }

  static const List<String> _indoHijriMonths = [
    'Muharram', 'Safar', 'Rabiul Awal', 'Rabiul Akhir',
    'Jumadil Awal', 'Jumadil Akhir', 'Rajab', 'Syaban',
    'Ramadhan', 'Syawal', 'Zulkaidah', 'Zulhijjah',
  ];

  String _hijriMonthIndo(int month) => (month >= 1 && month <= 12) ? _indoHijriMonths[month - 1] : '';

  String _fmt(DateTime dt) => '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _blinkController.dispose();
    _minuteTimer?.cancel();
    _adhanPlayer.dispose();
    super.dispose();
  }
  Widget _buildBody(Color primary) {
    final hijri = HijriCalendar.now();
    final now = DateTime.now();
    final t = _prayerTimes;

    if (t == null) return const Center(child: CircularProgressIndicator());

    final imsakTime = t.fajr.subtract(const Duration(minutes: 10));
    final rawSchedule = <Map<String, dynamic>>[
      {'key': 'Imsak', 'label': AppLang.t('p_imsak'), 'dt': imsakTime, 'endDt': t.fajr, 'isPrayer': false},
      {'key': 'Subuh', 'label': AppLang.t('p_subuh'), 'dt': t.fajr, 'endDt': t.sunrise, 'isPrayer': true},
      {'key': 'Terbit', 'label': AppLang.t('p_terbit'), 'dt': t.sunrise, 'endDt': t.dhuhr, 'isPrayer': false},
      {'key': 'Dzuhur', 'label': AppLang.t('p_dzuhur'), 'dt': t.dhuhr, 'endDt': t.asr, 'isPrayer': true},
      {'key': 'Ashar', 'label': AppLang.t('p_ashar'), 'dt': t.asr, 'endDt': t.maghrib, 'isPrayer': true},
      {'key': 'Maghrib', 'label': AppLang.t('p_maghrib'), 'dt': t.maghrib, 'endDt': t.isha, 'isPrayer': true},
      {'key': 'Isya', 'label': AppLang.t('p_isya'), 'dt': t.isha, 'endDt': t.fajr.add(const Duration(days: 1)), 'isPrayer': true},
    ];

    int nextIndex = -1;
    for (int i = 0; i < rawSchedule.length; i++) {
      final dt = rawSchedule[i]['dt'] as DateTime;
      if (dt.isAfter(now)) {
        nextIndex = i;
        break;
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Column(children: [
        Container(
          width: double.infinity,
          height: 84,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_darkGreen, Color(0xFF2E7D5B)]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _PrayerPatternPainter())),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('${hijri.hDay} ${_hijriMonthIndo(hijri.hMonth)} ${hijri.hYear} H • ${now.day}/${now.month}/${now.year}', style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                          const SizedBox(height: 2),
                          Text('${AppLang.t('next_prayer')}: ${_nextPrayerBannerText(t)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5)),
                          const SizedBox(height: 2),
                          Text(_locationName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: _showLocationPicker,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.location_on_rounded, color: _darkGreen, size: 14),
                          const SizedBox(width: 3),
                          Text(AppLang.t('city'), style: const TextStyle(color: _darkGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 34,
          child: Row(children: [
            Expanded(child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () => _toggleAdhanSound('adzan_reguler.mp3'),
              icon: Icon((_isPlayingAdhan && _playingTrack == 'adzan_reguler.mp3') ? Icons.stop_circle_outlined : Icons.volume_up_rounded, size: 16),
              label: Text((_isPlayingAdhan && _playingTrack == 'adzan_reguler.mp3') ? AppLang.t('stop') : AppLang.t('test_adhan'), style: const TextStyle(fontSize: 11.5)),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () async {
                try {
                  final info = await AdhanScheduler.scheduleTestAdhanIn5Seconds();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$info — tutup/kunci HP sekarang!')));
                } catch (err) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $err')));
                }
              },
              icon: const Icon(Icons.notifications_active_outlined, size: 16),
              label: Text(AppLang.t('test_notif'), style: const TextStyle(fontSize: 11.5)),
            )),
          ]),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: AnimatedBuilder(
            animation: _blinkController,
            builder: (context, _) {
              final pulseAlpha = 0.08 + (_blinkController.value * 0.16);
              return Column(
                children: List.generate(rawSchedule.length, (idx) {
                  final item = rawSchedule[idx];
                  final prayerKey = item['key'] as String;
                  final displayName = item['label'] as String;
                  final dt = item['dt'] as DateTime;
                  final endDt = item['endDt'] as DateTime;
                  final isPrayer = item['isPrayer'] as bool;
                  final hasBell = _prayerModes.containsKey(prayerKey);
                  final mode = _prayerModes[prayerKey] ?? 'off';

                  final isOngoing = isPrayer && !now.isBefore(dt) && now.isBefore(endDt);
                  final isNext = idx == nextIndex;

                  String statusLabel;
                  Color statusColor;
                  if (isOngoing) {
                    statusLabel = '${AppLang.t('ongoing')} • ${_formatDurationText(now.difference(dt), isPast: true)}';
                    statusColor = _darkGreen;
                  } else if (isNext) {
                    statusLabel = _formatDurationText(dt.difference(now), isPast: false);
                    statusColor = const Color(0xFF2E7D5B);
                  } else if (now.isAfter(dt)) {
                    statusLabel = AppLang.t('passed');
                    statusColor = Colors.grey;
                  } else {
                    statusLabel = _formatDurationText(dt.difference(now), isPast: false);
                    statusColor = Colors.grey[600]!;
                  }

                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 1.5),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isOngoing ? _darkGreen.withOpacity(pulseAlpha) : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: isOngoing
                            ? Border.all(color: _darkGreen.withOpacity(0.35 + _blinkController.value * 0.45), width: 1.3)
                            : Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.18), width: 0.8)),
                      ),
                      child: Row(children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                displayName,
                                style: TextStyle(
                                  fontWeight: isOngoing ? FontWeight.bold : FontWeight.w600,
                                  fontSize: 13.5,
                                  color: isOngoing ? _darkGreen : null,
                                ),
                              ),
                              Text(
                                statusLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: (isOngoing || isNext) ? FontWeight.w600 : FontWeight.normal,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _fmt(dt),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isOngoing ? _darkGreen : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (hasBell)
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _showBellModeSheet(prayerKey, displayName, primary),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Icon(_iconForMode(mode), color: mode == 'off' ? Colors.grey : (isOngoing ? _darkGreen : primary), size: 17),
                                Text(_labelForMode(mode), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: mode == 'off' ? Colors.grey : (isOngoing ? _darkGreen : primary))),
                              ]),
                            ),
                          )
                        else
                          const SizedBox(width: 40),
                      ]),
                    ),
                  );
                }),
              );
            },
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    if (widget.embedded) {
      return _buildBody(primary);
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        backgroundColor: _darkGreen,
        foregroundColor: Colors.white,
        title: Text(AppLang.t('tab_prayer'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          TextButton.icon(
            onPressed: _showLocationPicker,
            icon: const Icon(Icons.location_on_outlined, color: Colors.white, size: 16),
            label: Text(_locationName.split(',').first, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
        ],
      ),
      body: _buildBody(primary),
    );
  }
}

class _PrayerPatternPainter extends CustomPainter {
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
  bool shouldRepaint(covariant _PrayerPatternPainter oldDelegate) => false;
}
