import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/adhan_scheduler.dart';

class PrayerQiblaPage extends StatefulWidget {
  final bool embedded;
  const PrayerQiblaPage({super.key, this.embedded = false});

  @override
  State<PrayerQiblaPage> createState() => _PrayerQiblaPageState();
}

class _PrayerQiblaPageState extends State<PrayerQiblaPage> {
  String _locationName = 'Jakarta Selatan, Indonesia';
  double _lat = -6.2446;
  double _lng = 106.7835;
  PrayerTimes? _prayerTimes;
  final AudioPlayer _adhanPlayer = AudioPlayer();
  bool _isPlayingAdhan = false;
  String _playingTrack = '';

  static const Color _darkGreen = Color(0xFF1E5641);

  static const List<Map<String, dynamic>> _presetCities = [
    {'name': 'Jakarta Selatan, Indonesia', 'lat': -6.2446, 'lng': 106.7835},
    {'name': 'Bandung, Jawa Barat', 'lat': -6.9175, 'lng': 107.6191},
    {'name': 'Surabaya, Jawa Timur', 'lat': -7.2575, 'lng': 112.7521},
    {'name': 'Yogyakarta, DIY', 'lat': -7.7956, 'lng': 110.3695},
    {'name': 'Medan, Sumatera Utara', 'lat': 3.5952, 'lng': 98.6722},
    {'name': 'Makassar, Sulawesi Selatan', 'lat': -5.1477, 'lng': 119.4327},
    {'name': 'Makkah, Arab Saudi', 'lat': 21.4225, 'lng': 39.8262},
  ];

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
    _adhanPlayer.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: true,
        stayAwake: true,
        contentType: AndroidContentType.speech,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gain,
      ),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
    ));
    _adhanPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() { _isPlayingAdhan = false; _playingTrack = ''; });
    });
    _loadInstantFromSaved();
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
      _lat = lat;
      _lng = lng;
      _locationName = name;
      _prayerTimes = AdhanScheduler.computePrayerTimes(lat, lng);
    });
  }

  Future<String> _resolveCityName(double lat, double lng) async {
    try {
      final dot = String.fromCharCode(46);
      final uri = Uri.parse('https://nominatim${dot}openstreetmap${dot}org/reverse?format=json&lat=$lat&lon=$lng&zoom=14');
      final req = await HttpClient().getUrl(uri);
      req.headers.set('User-Agent', 'QuranDigitalApp/1.0');
      final res = await req.close();
      if (res.statusCode == 200) {
        final data = jsonDecode(await res.transform(utf8.decoder).join());
        final addr = data['address'] ?? {};
        final sub = addr['suburb'] ?? addr['village'] ?? addr['town'] ?? addr['city_district'] ?? '';
        final city = addr['city'] ?? addr['county'] ?? addr['state'] ?? '';
        final label = '$sub, $city'.replaceAll(RegExp(r'^,\s*'), '').trim();
        if (label.isNotEmpty) return label;
      }
    } catch (_) {}
    return 'Titik Peta (${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)})';
  }

  Future<void> _applyLocation(double lat, double lng, String label) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('saved_lat', lat);
    await prefs.setDouble('saved_lng', lng);
    await prefs.setString('saved_city_name', label);
    final times = AdhanScheduler.computePrayerTimes(lat, lng);
    if (!mounted) return;
    setState(() {
      _lat = lat;
      _lng = lng;
      _locationName = label;
      _prayerTimes = times;
    });
    await AdhanScheduler.scheduleAllPrayers(times);
  }

  void _showLocationPicker() {
    double pickLat = _lat;
    double pickLng = _lng;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Pilih Lokasi Jadwal Sholat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.my_location_rounded, color: Colors.green),
                title: const Text('Perbarui Lokasi GPS Sekarang', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Gunakan saat berpindah kota / mudik', style: TextStyle(fontSize: 12)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await AdhanScheduler.syncLocationAndSchedule(forceGps: true, context: context);
                  await _loadInstantFromSaved();
                },
              ),
              const Divider(),
              DropdownButton<String>(
                isExpanded: true,
                hint: const Text('Pilih Kota Populer...'),
                items: _presetCities.map((c) => DropdownMenuItem<String>(value: c['name'], child: Text(c['name']))).toList(),
                onChanged: (val) async {
                  final city = _presetCities.firstWhere((c) => c['name'] == val);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _applyLocation(city['lat'], city['lng'], city['name']);
                },
              ),
              const SizedBox(height: 8),
              Text('Peta Koordinat Manual: Lat ${pickLat.toStringAsFixed(2)}, Lng ${pickLng.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12)),
              Slider(value: pickLat.clamp(-11.0, 6.0), min: -11.0, max: 6.0, onChanged: (v) => setModalState(() => pickLat = v)),
              Slider(value: pickLng.clamp(95.0, 141.0), min: 95.0, max: 141.0, onChanged: (v) => setModalState(() => pickLng = v)),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final name = await _resolveCityName(pickLat, pickLng);
                  await _applyLocation(pickLat, pickLng, name);
                },
                child: const Text('Terapkan Titik Peta'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleAdhanSound(String fileName) async {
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

  void _showBellModeSheet(String prayerName, Color primary) {
    String selectedMode = _prayerModes[prayerName] ?? 'adzan';
    final options = [
      {'mode': 'adzan', 'title': 'Suara Adzan', 'sub': prayerName == 'Subuh' ? 'Memutar adzan Subuh penuh' : 'Memutar adzan penuh', 'icon': Icons.volume_up_rounded},
      {'mode': 'alarm', 'title': 'Alarm / Nada Standar HP', 'sub': 'Mengikuti nada alarm/notifikasi bawaan HP', 'icon': Icons.notifications_active_rounded},
      {'mode': 'silent', 'title': 'Hening / Getar Saja', 'sub': 'Menampilkan pengingat dengan getar tanpa suara', 'icon': Icons.vibration_rounded},
      {'mode': 'off', 'title': 'Nonaktif', 'sub': 'Tidak ada peringatan untuk waktu sholat ini', 'icon': Icons.notifications_off_outlined},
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
              Text('Pengingat Sholat $prayerName', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
              const Divider(),
              ...options.map((o) {
                final m = o['mode'] as String;
                final isSel = m == selectedMode;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    setModalState(() => selectedMode = m);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('prayer_mode_$prayerName', m);
                    if (mounted) setState(() => _prayerModes[prayerName] = m);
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
                label: const Text('Terapkan ke Semua Waktu Sholat', style: TextStyle(fontSize: 12.5)),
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
    if (mode == 'adzan') return 'Adzan';
    if (mode == 'alarm') return 'Alarm';
    if (mode == 'silent') return 'Hening';
    return 'Mati';
  }

  String _nextPrayerBannerText(PrayerTimes t) {
    final next = t.nextPrayer();
    if (next == Prayer.fajr) return 'Subuh (${_fmt(t.fajr)})';
    if (next == Prayer.sunrise) return 'Terbit (${_fmt(t.sunrise)})';
    if (next == Prayer.dhuhr) return 'Dzuhur (${_fmt(t.dhuhr)})';
    if (next == Prayer.asr) return 'Ashar (${_fmt(t.asr)})';
    if (next == Prayer.maghrib) return 'Maghrib (${_fmt(t.maghrib)})';
    if (next == Prayer.isha) return 'Isya (${_fmt(t.isha)})';
    return 'Subuh (${_fmt(t.fajr)})';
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
    _adhanPlayer.dispose();
    super.dispose();
  }

  Widget _buildBody(Color primary) {
    final hijri = HijriCalendar.now();
    final now = DateTime.now();
    final t = _prayerTimes;
    final schedule = t == null ? <Map<String, String>>[] : [
      {'name': 'Imsak', 'time': _fmt(t.fajr.subtract(const Duration(minutes: 10)))},
      {'name': 'Subuh', 'time': _fmt(t.fajr)},
      {'name': 'Terbit', 'time': _fmt(t.sunrise)},
      {'name': 'Dzuhur', 'time': _fmt(t.dhuhr)},
      {'name': 'Ashar', 'time': _fmt(t.asr)},
      {'name': 'Maghrib', 'time': _fmt(t.maghrib)},
      {'name': 'Isya', 'time': _fmt(t.isha)},
    ];

    if (t == null) return const Center(child: CircularProgressIndicator());

    return ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 16), children: [
      Container(
        width: double.infinity,
        height: 92,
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${hijri.hDay} ${_hijriMonthIndo(hijri.hMonth)} ${hijri.hYear} H • ${now.day}/${now.month}/${now.year}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        const SizedBox(height: 2),
                        Text('Berikutnya: ${_nextPrayerBannerText(t)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text(_locationName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: _showLocationPicker,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.location_on_rounded, color: _darkGreen, size: 14),
                        SizedBox(width: 3),
                        Text('Kota', style: TextStyle(color: _darkGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: OutlinedButton.icon(
          onPressed: () => _toggleAdhanSound('adzan_reguler.mp3'),
          icon: Icon((_isPlayingAdhan && _playingTrack == 'adzan_reguler.mp3') ? Icons.stop_circle_outlined : Icons.volume_up_rounded, size: 18),
          label: Text((_isPlayingAdhan && _playingTrack == 'adzan_reguler.mp3') ? 'Stop' : 'Tes Adzan', style: const TextStyle(fontSize: 12)),
        )),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton.icon(
          onPressed: () => _toggleAdhanSound('adzan_subuh.mp3'),
          icon: Icon((_isPlayingAdhan && _playingTrack == 'adzan_subuh.mp3') ? Icons.stop_circle_outlined : Icons.wb_twilight_rounded, size: 18),
          label: Text((_isPlayingAdhan && _playingTrack == 'adzan_subuh.mp3') ? 'Stop' : 'Tes Subuh', style: const TextStyle(fontSize: 12)),
        )),
      ]),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: () async {
          try {
            final info = await AdhanScheduler.scheduleTestAdhanIn5Seconds();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$info — tutup/kunci HP sekarang!')));
          } catch (err) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal menjadwalkan: $err')));
          }
        },
        icon: const Icon(Icons.notifications_active_outlined, size: 18),
        label: const Text('Tes Notifikasi & Suara Adzan (5 Detik)', style: TextStyle(fontSize: 12)),
      ),
      const SizedBox(height: 8),
      ...schedule.map((item) {
        final name = item['name']!;
        final hasBell = _prayerModes.containsKey(name);
        final mode = _prayerModes[name] ?? 'off';
        return Column(children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(item['time']!, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold)),
              const SizedBox(width: 14),
              if (hasBell)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _showBellModeSheet(name, primary),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_iconForMode(mode), color: mode == 'off' ? Colors.grey : primary, size: 20),
                      const SizedBox(height: 1),
                      Text(_labelForMode(mode), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: mode == 'off' ? Colors.grey : primary)),
                    ]),
                  ),
                )
              else
                const SizedBox(width: 44),
            ]),
          ),
          const Divider(height: 1),
        ]);
      }),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    if (widget.embedded) {
      return _buildBody(primary);
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        backgroundColor: _darkGreen,
        foregroundColor: Colors.white,
        title: const Text('Jadwal Shalat & Adzan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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

