import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PrayerQiblaPage extends StatefulWidget {
  const PrayerQiblaPage({super.key});

  @override
  State<PrayerQiblaPage> createState() => _PrayerQiblaPageState();
}

class _PrayerQiblaPageState extends State<PrayerQiblaPage> {
  String _locationName = 'Mendeteksi lokasi GPS...';
  PrayerTimes? _prayerTimes;
  double _qiblaAngle = 295.15;
  final AudioPlayer _adhanPlayer = AudioPlayer();
  bool _isPlayingAdhan = false;
  Map<String, bool> _adhanAlerts = {
    'Subuh': true,
    'Dzuhur': true,
    'Ashar': true,
    'Maghrib': true,
    'Isya': true,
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
      if (mounted) setState(() => _isPlayingAdhan = false);
    });
    _loadPrefsAndLocation();
  }

  Future<String> _resolveCityName(double lat, double lng) async {
    try {
      final dot = String.fromCharCode(46);
      final host = 'nominatim${dot}openstreetmap${dot}org';
      final uri = Uri.parse('https://$host/reverse?format=json&lat=$lat&lon=$lng&zoom=14');
      final client = HttpClient();
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'QuranDigitalApp/1.0');
      final res = await req.close();
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final data = jsonDecode(body);
        final addr = data['address'] ?? {};
        final sub = addr['suburb'] ?? addr['village'] ?? addr['town'] ?? addr['city_district'] ?? '';
        final city = addr['city'] ?? addr['county'] ?? addr['state'] ?? 'Indonesia';
        final label = '$sub, $city'.replaceAll(RegExp(r'^,\s*'), '').trim();
        if (label.isNotEmpty) return label;
      }
    } catch (_) {}
    return 'Lokasi GPS (${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)})';
  }
  Future<void> _loadPrefsAndLocation() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in _adhanAlerts.keys) {
      _adhanAlerts[k] = prefs.getBool('adhan_$k') ?? true;
    }

    double lat = -6.2446;
    double lng = 106.7835;
    String cityLabel = 'Jakarta Selatan, Indonesia';

    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.medium);
        lat = pos.latitude;
        lng = pos.longitude;
        cityLabel = await _resolveCityName(lat, lng);
      }
    } catch (_) {}

    final coords = Coordinates(lat, lng);
    final params = CalculationMethod.singapore.getParameters();
    params.madhab = Madhab.shafi;
    final times = PrayerTimes.today(coords, params);

    if (!mounted) return;
    setState(() {
      _locationName = cityLabel;
      _prayerTimes = times;
      _qiblaAngle = Qibla(coords).direction;
    });
  }

  Future<void> _toggleAdhanSound() async {
    if (_isPlayingAdhan) {
      await _adhanPlayer.stop();
      setState(() => _isPlayingAdhan = false);
    } else {
      await _adhanPlayer.play(AssetSource('audio/adzan.mp3'));
      setState(() => _isPlayingAdhan = true);
    }
  }

  String _fmt(DateTime dt) => '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  void _openQiblaDialog(Color primary) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Kompas Arah Kiblat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Arah Ka\'bah: ${_qiblaAngle.toStringAsFixed(1)}° dari Utara', style: const TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 16),
            StreamBuilder<CompassEvent>(
              stream: FlutterCompass.events,
              builder: (_, snapshot) {
                final heading = snapshot.data?.heading;
                final accuracy = snapshot.data?.accuracy;
                final needsCalibration = heading == null || (accuracy != null && accuracy < 15);
                final currentHeading = heading ?? 0;
                final diff = ((_qiblaAngle - currentHeading + 540) % 360) - 180;
                final isAligned = heading != null && diff.abs() <= 5;
                final angleRad = (_qiblaAngle - currentHeading) * (math.pi / 180);

                return Column(
                  children: [
                    if (needsCalibration)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.orange.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                        child: Row(
                          children: const [
                            Icon(Icons.all_inclusive_rounded, color: Colors.orange, size: 28),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text('Sensor belum sinkron. Gerakkan HP membentuk angka 8 (∞) beberapa kali untuk kalibrasi.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(color: isAligned ? Colors.green.withOpacity(0.15) : primary.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                      child: Text(isAligned ? '✓ Sudah Menghadap Kiblat' : 'Putar HP hingga ikon Ka\'bah lurus ke atas', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isAligned ? Colors.green[800] : primary)),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: 200,
                      height: 200,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(width: 185, height: 185, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: isAligned ? Colors.green : primary, width: 4), color: primary.withOpacity(0.05))),
                          const Positioned(top: 0, child: Icon(Icons.arrow_drop_up_rounded, size: 36, color: Colors.red)),
                          Transform.rotate(
                            angle: angleRad,
                            child: SizedBox(
                              width: 185,
                              height: 185,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Positioned(
                                    top: 12,
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.amber, width: 1.5)),
                                      child: const Icon(Icons.mosque, color: Colors.amber, size: 20),
                                    ),
                                  ),
                                  Icon(Icons.navigation_rounded, size: 60, color: isAligned ? Colors.green : primary),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            const Text('Tips: Gerakkan HP membentuk angka 8 (∞) jika jarum kompas belum sinkron.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
  @override
  void dispose() {
    _adhanPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final hijri = HijriCalendar.now();
    final now = DateTime.now();
    final t = _prayerTimes;

    final schedule = t == null
        ? <Map<String, String>>[]
        : [
            {'name': 'Imsak', 'time': _fmt(t.fajr.subtract(const Duration(minutes: 10)))},
            {'name': 'Subuh', 'time': _fmt(t.fajr)},
            {'name': 'Terbit', 'time': _fmt(t.sunrise)},
            {'name': 'Dzuhur', 'time': _fmt(t.dhuhr)},
            {'name': 'Ashar', 'time': _fmt(t.asr)},
            {'name': 'Maghrib', 'time': _fmt(t.maghrib)},
            {'name': 'Isya', 'time': _fmt(t.isha)},
          ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_locationName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.my_location_rounded), tooltip: 'Perbarui GPS', onPressed: _loadPrefsAndLocation),
        ],
      ),
      body: t == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${hijri.hDay} ${hijri.longMonthName} ${hijri.hYear} H', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Text('${now.day}/${now.month}/${now.year}', style: const TextStyle(color: Colors.grey, fontSize: 14)),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF1E5641), Color(0xFF2E7D5B)]),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Sholat Berikutnya: ${t.nextPrayer().name.toUpperCase()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                            const SizedBox(height: 4),
                            Text(_locationName, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.black87, foregroundColor: Colors.white),
                        onPressed: () => _openQiblaDialog(primary),
                        icon: const Icon(Icons.explore, size: 16),
                        label: const Text('QIBLAT'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _toggleAdhanSound,
                  icon: Icon(_isPlayingAdhan ? Icons.stop_circle_outlined : Icons.volume_up_rounded),
                  label: Text(_isPlayingAdhan ? 'Hentikan Suara Adzan' : 'Dengarkan Suara Adzan'),
                ),
                const SizedBox(height: 8),
                ...schedule.map((item) {
                  final name = item['name']!;
                  final hasBell = _adhanAlerts.containsKey(name);
                  final active = _adhanAlerts[name] ?? false;
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(item['time']!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 12),
                          if (hasBell)
                            IconButton(
                              icon: Icon(active ? Icons.alarm_on_rounded : Icons.alarm_off_rounded, color: active ? primary : Colors.grey),
                              onPressed: () async {
                                final prefs = await SharedPreferences.getInstance();
                                setState(() => _adhanAlerts[name] = !active);
                                await prefs.setBool('adhan_$name', _adhanAlerts[name]!);
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
