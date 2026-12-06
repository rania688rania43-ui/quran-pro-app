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
      final dot = String.fromCharCode(46);
      final host = 'cdn${dot}islamic${dot}network';
      await _adhanPlayer.play(UrlSource('https://$host/adhan/128/makkah.mp3'));
      setState(() => _isPlayingAdhan = true);
    }
  }

  String _fmt(DateTime dt) => '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  void _openQiblaDialog(Color primary) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Kompas Arah Kiblat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('Sudut Ka\'bah dari Utara: ${_qiblaAngle.toStringAsFixed(1)}°', style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 20),
            StreamBuilder<CompassEvent>(
              stream: FlutterCompass.events,
              builder: (_, snapshot) {
                final heading = snapshot.data?.heading ?? 0;
                final angle = (_qiblaAngle - heading) * (math.pi / 180);
                return Transform.rotate(
                  angle: angle,
                  child: Icon(Icons.explore_rounded, size: 150, color: primary),
                );
              },
            ),
            const SizedBox(height: 16),
            const Text('Pegang HP mendatar dan putar hingga ujung panah mengarah lurus ke atas.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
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
                    gradient: const LinearGradient(colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)]),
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
