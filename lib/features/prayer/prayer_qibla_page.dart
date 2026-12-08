import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/adhan_scheduler.dart';

class PrayerQiblaPage extends StatefulWidget {
  const PrayerQiblaPage({super.key});

  @override
  State<PrayerQiblaPage> createState() => _PrayerQiblaPageState();
}

class _PrayerQiblaPageState extends State<PrayerQiblaPage> {
  String _locationName = 'Mendeteksi lokasi GPS...';
  double _lat = -6.2446;
  double _lng = 106.7835;
  PrayerTimes? _prayerTimes;
  double _qiblaAngle = 295.15;
  final AudioPlayer _adhanPlayer = AudioPlayer();
  bool _isPlayingAdhan = false;
  String _playingTrack = '';
  List<String> _availableAdhans = [];
  String _selectedBase = '';

  static const List<Map<String, dynamic>> _presetCities = [
    {'name': 'Jakarta, Indonesia', 'lat': -6.2088, 'lng': 106.8456},
    {'name': 'Bandung, Jawa Barat', 'lat': -6.9175, 'lng': 107.6191},
    {'name': 'Surabaya, Jawa Timur', 'lat': -7.2575, 'lng': 112.7521},
    {'name': 'Yogyakarta, DIY', 'lat': -7.7956, 'lng': 110.3695},
    {'name': 'Medan, Sumatera Utara', 'lat': 3.5952, 'lng': 98.6722},
    {'name': 'Makassar, Sulawesi Selatan', 'lat': -5.1477, 'lng': 119.4327},
    {'name': 'Makkah, Arab Saudi', 'lat': 21.4225, 'lng': 39.8262},
  ];

  Map<String, bool> _adhanAlerts = {'Subuh': true, 'Dzuhur': true, 'Ashar': true, 'Maghrib': true, 'Isya': true};

  @override
  void initState() {
    super.initState();
    _adhanPlayer.setAudioContext(AudioContext(
      android: const AudioContextAndroid(isSpeakerphoneOn: true, stayAwake: true, contentType: AndroidContentType.speech, usageType: AndroidUsageType.media, audioFocus: AndroidAudioFocus.gain),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
    ));
    _adhanPlayer.onPlayerComplete.listen((_) { if (mounted) setState(() { _isPlayingAdhan = false; _playingTrack = ''; }); });
    _initLocation();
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

  void _recalculateSchedule(double lat, double lng, String label) {
    final coords = Coordinates(lat, lng);
    final params = CalculationMethod.singapore.getParameters();
    params.madhab = Madhab.shafi;
    final times = PrayerTimes.today(coords, params);
    if (!mounted) return;
    setState(() {
      _lat = lat;
      _lng = lng;
      _locationName = label;
      _prayerTimes = times;
      _qiblaAngle = Qibla(coords).direction;
    });
    AdhanScheduler.scheduleDailyAdhan(times, _adhanAlerts, context: context);
  }

  Future<void> _initLocation() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in _adhanAlerts.keys) {
      _adhanAlerts[k] = prefs.getBool('adhan_$k') ?? true;
    }
    try {
      final rawJson = await rootBundle.loadString('assets/audio/adhan_list.json');
      _availableAdhans = List<String>.from(jsonDecode(rawJson));
    } catch (_) {
      _availableAdhans = [];
    }
    final saved = prefs.getString('selected_adhan_base') ?? '';
    _selectedBase = _availableAdhans.contains(saved) ? saved : (_availableAdhans.isNotEmpty ? _availableAdhans.first : '');
    if (_selectedBase.isNotEmpty) await prefs.setString('selected_adhan_base', _selectedBase);

    final savedLat = prefs.getDouble('custom_lat');
    final savedLng = prefs.getDouble('custom_lng');
    final savedName = prefs.getString('custom_loc_name');
    if (savedLat != null && savedLng != null && savedName != null) {
      _recalculateSchedule(savedLat, savedLng, savedName);
      return;
    }
    await _useCurrentGps();
  }

  Future<void> _useCurrentGps() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('custom_lat');
    await prefs.remove('custom_lng');
    await prefs.remove('custom_loc_name');

    double lat = -6.2446;
    double lng = 106.7835;
    String cityLabel = 'Jakarta Selatan, Indonesia';
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.medium);
        lat = pos.latitude;
        lng = pos.longitude;
        cityLabel = await _resolveCityName(lat, lng);
      }
    } catch (_) {}
    _recalculateSchedule(lat, lng, cityLabel);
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
                title: const Text('Gunakan Lokasi GPS Anda Saat Ini', style: TextStyle(fontWeight: FontWeight.bold)),
                onTap: () { Navigator.pop(ctx); _useCurrentGps(); },
              ),
              const Divider(),
              const Text('Pilih Kota atau Geser Koordinat Peta:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              DropdownButton<String>(
                isExpanded: true,
                hint: const Text('Pilih Kota Populer...'),
                items: _presetCities.map((c) => DropdownMenuItem<String>(value: c['name'], child: Text(c['name']))).toList(),
                onChanged: (val) async {
                  final city = _presetCities.firstWhere((c) => c['name'] == val);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setDouble('custom_lat', city['lat']);
                  await prefs.setDouble('custom_lng', city['lng']);
                  await prefs.setString('custom_loc_name', city['name']);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _recalculateSchedule(city['lat'], city['lng'], city['name']);
                },
              ),
              const SizedBox(height: 8),
              Text('Peta Koordinat Manual: Lat ${pickLat.toStringAsFixed(2)}, Lng ${pickLng.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12)),
              Slider(value: pickLat.clamp(-11.0, 6.0), min: -11.0, max: 6.0, label: 'Lintang', onChanged: (v) => setModalState(() => pickLat = v)),
              Slider(value: pickLng.clamp(95.0, 141.0), min: 95.0, max: 141.0, label: 'Bujur', onChanged: (v) => setModalState(() => pickLng = v)),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final name = await _resolveCityName(pickLat, pickLng);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setDouble('custom_lat', pickLat);
                  await prefs.setDouble('custom_lng', pickLng);
                  await prefs.setString('custom_loc_name', name);
                  _recalculateSchedule(pickLat, pickLng, name);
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

  String _fmt(DateTime dt) => '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  void _openQiblaDialog(Color primary) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Kompas Arah Kiblat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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

              return Column(children: [
                if (needsCalibration)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.orange.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                    child: Row(children: const [
                      Icon(Icons.all_inclusive_rounded, color: Colors.orange, size: 28),
                      SizedBox(width: 10),
                      Expanded(child: Text('Sensor belum sinkron. Gerakkan HP membentuk angka 8 (∞) beberapa kali untuk kalibrasi.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    ]),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: isAligned ? Colors.green.withOpacity(0.15) : primary.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                  child: Text(isAligned ? '✓ Sudah Menghadap Kiblat' : 'Putar HP hingga ikon Ka\'bah lurus ke atas', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isAligned ? Colors.green[800] : primary)),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 195,
                  height: 195,
                  child: Stack(alignment: Alignment.center, children: [
                    Container(width: 180, height: 180, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: isAligned ? Colors.green : primary, width: 4), color: primary.withOpacity(0.05))),
                    const Positioned(top: 0, child: Icon(Icons.arrow_drop_up_rounded, size: 36, color: Colors.red)),
                    Transform.rotate(
                      angle: angleRad,
                      child: SizedBox(width: 180, height: 180, child: Stack(alignment: Alignment.center, children: [
                        Positioned(top: 12, child: Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.amber, width: 1.5)), child: const Icon(Icons.mosque, color: Colors.amber, size: 20))),
                        Icon(Icons.navigation_rounded, size: 58, color: isAligned ? Colors.green : primary),
                      ])),
                    ),
                  ]),
                ),
              ]);
            },
          ),
        ]),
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
    final schedule = t == null ? <Map<String, String>>[] : [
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
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        title: InkWell(onTap: _showLocationPicker, child: Row(children: [Flexible(child: Text(_locationName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))), const Icon(Icons.arrow_drop_down)])),
        actions: [IconButton(icon: const Icon(Icons.map_outlined), tooltip: 'Pilih Lokasi / Peta', onPressed: _showLocationPicker)],
      ),
      body: t == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${hijri.hDay} ${hijri.longMonthName} ${hijri.hYear} H', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                Text('${now.day}/${now.month}/${now.year}', style: const TextStyle(color: Colors.grey, fontSize: 14)),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF1E5641), Color(0xFF2E7D5B)]), borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Sholat Berikutnya: ${t.nextPrayer().name.toUpperCase()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(_locationName, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ])),
                  ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.black87, foregroundColor: Colors.white), onPressed: () => _openQiblaDialog(primary), icon: const Icon(Icons.explore, size: 16), label: const Text('QIBLAT')),
                ]),
              ),
              const SizedBox(height: 10),
              if (_availableAdhans.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: primary.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
                  child: const Text('Belum ada file adzan custom. Upload file *_subuh.mp3 ke folder assets/audio/ untuk menambah pilihan suara adzan.', style: TextStyle(fontSize: 12)),
                )
              else ...[
                DropdownButtonFormField<String>(
                  value: _selectedBase,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pilih Suara Muadzin Adzan', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                  items: _availableAdhans.map((b) => DropdownMenuItem(value: b, child: Text('Adzan ${b[0].toUpperCase()}${b.substring(1).replaceAll('_', ' ')}'))).toList(),
                  onChanged: (val) async {
                    if (val == null) return;
                    final prefs = await SharedPreferences.getInstance();
                    if (_isPlayingAdhan) await _adhanPlayer.stop();
                    setState(() { _selectedBase = val; _isPlayingAdhan = false; _playingTrack = ''; });
                    await prefs.setString('selected_adhan_base', val);
                    if (_prayerTimes != null && mounted) AdhanScheduler.scheduleDailyAdhan(_prayerTimes!, _adhanAlerts, context: context);
                  },
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () => _toggleAdhanSound('${_selectedBase}_reguler.mp3'),
                    icon: Icon((_isPlayingAdhan && _playingTrack == '${_selectedBase}_reguler.mp3') ? Icons.stop_circle_outlined : Icons.volume_up_rounded),
                    label: Text((_isPlayingAdhan && _playingTrack == '${_selectedBase}_reguler.mp3') ? 'Stop' : 'Tes Adzan'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () => _toggleAdhanSound('${_selectedBase}_subuh.mp3'),
                    icon: Icon((_isPlayingAdhan && _playingTrack == '${_selectedBase}_subuh.mp3') ? Icons.stop_circle_outlined : Icons.wb_twilight_rounded),
                    label: Text((_isPlayingAdhan && _playingTrack == '${_selectedBase}_subuh.mp3') ? 'Stop' : 'Tes Subuh'),
                  )),
                ]),
              ],
              const SizedBox(height: 8),
              ...schedule.map((item) {
                final name = item['name']!;
                final nextKey = t.nextPrayer().name.toLowerCase();
                final isNext = (name == 'Subuh' && nextKey == 'fajr') || (name == 'Dzuhur' && nextKey == 'dhuhr') || (name == 'Ashar' && nextKey == 'asr') || (name == 'Maghrib' && nextKey == 'maghrib') || (name == 'Isya' && nextKey == 'isha');
                final hasBell = _adhanAlerts.containsKey(name);
                final active = _adhanAlerts[name] ?? false;
                return Card(
                  color: isNext ? primary.withOpacity(0.14) : null,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: isNext ? BorderSide(color: primary, width: 1.8) : BorderSide.none),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    title: Row(children: [
                      Text(name, style: TextStyle(fontWeight: isNext ? FontWeight.bold : FontWeight.w600, color: isNext ? primary : null)),
                      if (isNext) ...[const SizedBox(width: 8), Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(8)), child: const Text('BERIKUTNYA', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))],
                    ]),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(item['time']!, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isNext ? primary : null)),
                      const SizedBox(width: 12),
                      if (hasBell) IconButton(icon: Icon(active ? Icons.alarm_on_rounded : Icons.alarm_off_rounded, color: active ? primary : Colors.grey), onPressed: () async { final prefs = await SharedPreferences.getInstance(); setState(() => _adhanAlerts[name] = !active); await prefs.setBool('adhan_$name', _adhanAlerts[name]!); if (_prayerTimes != null && mounted) AdhanScheduler.scheduleDailyAdhan(_prayerTimes!, _adhanAlerts, context: context); }),
                    ]),
                  ),
                );
              }),
            ]),
    );
  }
}
