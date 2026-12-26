import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/services/adhan_scheduler.dart';

class WorldCityPoint {
  final String name;
  final double lat;
  final double lng;
  final double tzOffset;
  const WorldCityPoint(this.name, this.lat, this.lng, this.tzOffset);
}

class LiveAdhanWave {
  final WorldCityPoint city;
  final String prayerName;
  final int diffMinutes;
  final String localTimeText;
  const LiveAdhanWave({
    required this.city,
    required this.prayerName,
    required this.diffMinutes,
    required this.localTimeText,
  });
}

class AdhanGlobePage extends StatefulWidget {
  final double userLat;
  final double userLng;
  final String userCity;

  const AdhanGlobePage({
    super.key,
    required this.userLat,
    required this.userLng,
    required this.userCity,
  });

  @override
  State<AdhanGlobePage> createState() => _AdhanGlobePageState();
}

class _AdhanGlobePageState extends State<AdhanGlobePage> {
  late final WebViewController _webCtrl;
  bool _globeReady = false;
  late Timer _clockTimer;
  late Timer _labelRotateTimer;
  DateTime _nowUtc = DateTime.now().toUtc();
  int _labelPage = 0;

  WorldCityPoint? _selectedCity;

  @override
  void initState() {
    super.initState();
    _webCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000003))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _globeReady = true;
            _pushGlobeData();
          },
        ),
      )
      ..loadFlutterAsset('assets/globe/index.html');

    _clockTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      setState(() => _nowUtc = DateTime.now().toUtc());
      _pushGlobeData();
    });

    _labelRotateTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _labelPage++);
      _pushGlobeData();
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _labelRotateTimer.cancel();
    super.dispose();
  }
  List<LiveAdhanWave> _evaluateWaves(DateTime nowUtc) {
    final results = <LiveAdhanWave>[];
    for (final node in kGlobalAdhanCities) {
      final offsetMins = (node.tzOffset * 60).round();
      final cityLocal = nowUtc.add(Duration(minutes: offsetMins));
      final pt = AdhanScheduler.computePrayerTimes(node.lat, node.lng, date: cityLocal);

      DateTime align(DateTime raw) {
        final u = raw.toUtc().add(Duration(minutes: offsetMins));
        return DateTime.utc(cityLocal.year, cityLocal.month, cityLocal.day, u.hour, u.minute);
      }

      final prayers = {
        'Subuh': align(pt.fajr),
        'Dzuhur': align(pt.dhuhr),
        'Ashar': align(pt.asr),
        'Maghrib': align(pt.maghrib),
        'Isya': align(pt.isha),
      };

      for (final e in prayers.entries) {
        final diff = cityLocal.difference(e.value).inMinutes;
        if (diff >= 0 && diff <= 15) {
          final hh = e.value.hour.toString().padLeft(2, '0');
          final mm = e.value.minute.toString().padLeft(2, '0');
          results.add(LiveAdhanWave(
            city: node,
            prayerName: e.key,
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

  String _getUserStatusText() {
    final nowLocal = DateTime.now();
    final pt = AdhanScheduler.computePrayerTimes(widget.userLat, widget.userLng, date: nowLocal);
    final list = [
      MapEntry('Subuh', pt.fajr),
      MapEntry('Dzuhur', pt.dhuhr),
      MapEntry('Ashar', pt.asr),
      MapEntry('Maghrib', pt.maghrib),
      MapEntry('Isya', pt.isha),
    ];
    for (final e in list) {
      if (nowLocal.isBefore(e.value)) {
        final rem = e.value.difference(nowLocal);
        final h = rem.inHours;
        final m = rem.inMinutes % 60;
        return h > 0 ? 'Menuju ${e.key} (${h}j ${m}m)' : 'Menuju ${e.key} (${m}m lagi)';
      }
    }
    return 'Waktu Isya berlangsung';
  }

  void _pushGlobeData() {
    if (!_globeReady) return;
    final waves = _evaluateWaves(_nowUtc);
    const batchSize = 4;
    final totalBatches = waves.isEmpty ? 1 : (waves.length / batchSize).ceil();
    final currentBatch = _labelPage % totalBatches;
    final startIdx = currentBatch * batchSize;

    final wavePayload = <Map<String, dynamic>>[];
    for (int i = 0; i < waves.length; i++) {
      final w = waves[i];
      final showLabel = i >= startIdx && i < startIdx + batchSize;
      wavePayload.add({
        'city': w.city.name,
        'prayer': w.prayerName,
        'time': w.localTimeText,
        'lat': w.city.lat,
        'lng': w.city.lng,
        'showLabel': showLabel,
      });
    }

    final payload = jsonEncode({
      'userLocation': {
        'city': widget.userCity,
        'status': _getUserStatusText(),
        'lat': widget.userLat,
        'lng': widget.userLng,
      },
      'allCities': kGlobalAdhanCities.map((c) => {'lat': c.lat, 'lng': c.lng}).toList(),
      'activeWaves': wavePayload,
    });
    _webCtrl.runJavaScript('if(window.updateAdhanGlobe) window.updateAdhanGlobe($payload);');
  }

  void _focusOnCity(WorldCityPoint city) {
    setState(() => _selectedCity = city);
    if (_globeReady) {
      _webCtrl.runJavaScript('if(window.focusGlobeCity) window.focusGlobeCity(${city.lat}, ${city.lng});');
    }
  }
  String _fmt(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  Widget _buildPrayerScheduleCard() {
    final targetLat = _selectedCity?.lat ?? widget.userLat;
    final targetLng = _selectedCity?.lng ?? widget.userLng;
    final targetName = _selectedCity?.name ?? widget.userCity;
    final offsetMins = _selectedCity != null
        ? (_selectedCity!.tzOffset * 60).round()
        : DateTime.now().timeZoneOffset.inMinutes;
    final targetNow = _nowUtc.add(Duration(minutes: offsetMins));
    final pt = AdhanScheduler.computePrayerTimes(targetLat, targetLng, date: targetNow);

    DateTime align(DateTime raw) {
      final u = raw.toUtc().add(Duration(minutes: offsetMins));
      return DateTime.utc(targetNow.year, targetNow.month, targetNow.day, u.hour, u.minute);
    }

    final items = [
      {'name': 'Subuh', 'time': _fmt(align(pt.fajr))},
      {'name': 'Dzuhur', 'time': _fmt(align(pt.dhuhr))},
      {'name': 'Ashar', 'time': _fmt(align(pt.asr))},
      {'name': 'Maghrib', 'time': _fmt(align(pt.maghrib))},
      {'name': 'Isya', 'time': _fmt(align(pt.isha))},
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule_rounded, color: Colors.amberAccent, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Jadwal Shalat • $targetName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              if (_selectedCity != null)
                InkWell(
                  onTap: () {
                    setState(() => _selectedCity = null);
                    if (_globeReady) {
                      _webCtrl.runJavaScript('if(window.focusGlobeCity) window.focusGlobeCity(${widget.userLat}, ${widget.userLng});');
                    }
                  },
                  child: const Text('Lokasi Saya', style: TextStyle(color: Colors.cyanAccent, fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: items.map((e) => Column(
              children: [
                Text(e['name']!, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                const SizedBox(height: 3),
                Text(e['time']!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5)),
              ],
            )).toList(),
          ),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final activeWaves = _evaluateWaves(_nowUtc);
    final userStatus = _getUserStatusText();

    return Scaffold(
      backgroundColor: const Color(0xFF020408),
      body: Column(
        children: [
          Expanded(
            flex: 52,
            child: Stack(
              children: [
                WebViewWidget(controller: _webCtrl),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.55),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white24),
                            ),
                            child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Gelombang Adzan Dunia 3D',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.greenAccent.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.greenAccent.withOpacity(0.4)),
                          ),
                          child: Text(
                            '${_nowUtc.hour.toString().padLeft(2, '0')}:${_nowUtc.minute.toString().padLeft(2, '0')} UTC',
                            style: const TextStyle(color: Colors.greenAccent, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 48,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFF0B1411),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: Colors.white12)),
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      setState(() => _selectedCity = null);
                      if (_globeReady) {
                        _webCtrl.runJavaScript('if(window.focusGlobeCity) window.focusGlobeCity(${widget.userLat}, ${widget.userLng});');
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.cyanAccent.withOpacity(0.18), Colors.teal.withOpacity(0.10)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.cyanAccent.withOpacity(0.45)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.my_location_rounded, color: Colors.cyanAccent, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Lokasi Anda • ${widget.userCity}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                const SizedBox(height: 2),
                                Text(userStatus, style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildPrayerScheduleCard(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.graphic_eq_rounded, color: Colors.amberAccent, size: 17),
                      const SizedBox(width: 6),
                      Text(
                        'Adzan Berkumandang Sekarang (${activeWaves.length} Kota)',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (activeWaves.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Gelombang adzan sedang melintasi samudera menuju kota berikutnya...',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    )
                  else
                    ...activeWaves.map((w) => InkWell(
                          onTap: () => _focusOnCity(w.city),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(color: Colors.amberAccent, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${w.city.name} • Adzan ${w.prayerName}',
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                Text(
                                  w.diffMinutes == 0 ? 'Baru saja (${w.localTimeText})' : '${w.diffMinutes}m lalu (${w.localTimeText})',
                                  style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
const List<WorldCityPoint> kGlobalAdhanCities = [
  WorldCityPoint('Merauke', -8.4932, 140.4018, 9.0),
  WorldCityPoint('Jayapura', -2.5916, 140.6690, 9.0),
  WorldCityPoint('Timika', -4.5467, 136.8872, 9.0),
  WorldCityPoint('Manokwari', -0.8615, 134.0620, 9.0),
  WorldCityPoint('Sorong', -0.8762, 131.2558, 9.0),
  WorldCityPoint('Ternate', 0.7893, 127.3776, 9.0),
  WorldCityPoint('Ambon', -3.6954, 128.1814, 9.0),
  WorldCityPoint('Kupang', -10.1772, 123.6070, 8.0),
  WorldCityPoint('Kendari', -3.9985, 122.5129, 8.0),
  WorldCityPoint('Gorontalo', 0.5435, 123.0568, 8.0),
  WorldCityPoint('Manado', 1.4748, 124.8421, 8.0),
  WorldCityPoint('Palu', -0.8917, 119.8707, 8.0),
  WorldCityPoint('Makassar', -5.1477, 119.4327, 8.0),
  WorldCityPoint('Mataram', -8.5833, 116.1167, 8.0),
  WorldCityPoint('Denpasar', -8.6705, 115.2126, 8.0),
  WorldCityPoint('Samarinda', -0.5022, 117.1536, 8.0),
  WorldCityPoint('Balikpapan', -1.2379, 116.8529, 8.0),
  WorldCityPoint('Banjarmasin', -3.3194, 114.5908, 8.0),
  WorldCityPoint('Pontianak', -0.0263, 109.3425, 7.0),
  WorldCityPoint('Banyuwangi', -8.2192, 114.3691, 7.0),
  WorldCityPoint('Malang', -7.9666, 112.6326, 7.0),
  WorldCityPoint('Surabaya', -7.2575, 112.7521, 7.0),
  WorldCityPoint('Solo', -7.5755, 110.8243, 7.0),
  WorldCityPoint('Yogyakarta', -7.7956, 110.3695, 7.0),
  WorldCityPoint('Semarang', -6.9667, 110.4167, 7.0),
  WorldCityPoint('Cirebon', -6.7320, 108.5523, 7.0),
  WorldCityPoint('Bandung', -6.9175, 107.6191, 7.0),
  WorldCityPoint('Bogor', -6.5971, 106.8060, 7.0),
  WorldCityPoint('Jakarta', -6.2088, 106.8456, 7.0),
  WorldCityPoint('Serang', -6.1149, 106.1502, 7.0),
  WorldCityPoint('Bandar Lampung', -5.4500, 105.2667, 7.0),
  WorldCityPoint('Palembang', -2.9761, 104.7754, 7.0),
  WorldCityPoint('Bengkulu', -3.7928, 102.2608, 7.0),
  WorldCityPoint('Jambi', -1.6101, 103.6131, 7.0),
  WorldCityPoint('Batam', 1.0456, 104.0305, 7.0),
  WorldCityPoint('Pekanbaru', 0.5071, 101.4478, 7.0),
  WorldCityPoint('Padang', -0.9471, 100.4172, 7.0),
  WorldCityPoint('Medan', 3.5952, 98.6722, 7.0),
  WorldCityPoint('Lhokseumawe', 5.1801, 97.1507, 7.0),
  WorldCityPoint('Banda Aceh', 5.5483, 95.3238, 7.0),
  WorldCityPoint('Johor Bahru', 1.4927, 103.7414, 8.0),
  WorldCityPoint('Singapura', 1.3521, 103.8198, 8.0),
  WorldCityPoint('Kuala Lumpur', 3.1390, 101.6869, 8.0),
  WorldCityPoint('Penang', 5.4141, 100.3288, 8.0),
  WorldCityPoint('Kuching', 1.5533, 110.3592, 8.0),
  WorldCityPoint('Kota Kinabalu', 5.9804, 116.0735, 8.0),
  WorldCityPoint('Brunei', 4.9031, 114.9398, 8.0),
  WorldCityPoint('Dili', -8.5569, 125.5603, 9.0),
  WorldCityPoint('Manila', 14.5995, 120.9842, 8.0),
  WorldCityPoint('Zamboanga', 6.9214, 122.0790, 8.0),
  WorldCityPoint('Hong Kong', 22.3193, 114.1694, 8.0),
  WorldCityPoint('Guangzhou', 23.1291, 113.2644, 8.0),
  WorldCityPoint('Shanghai', 31.2304, 121.4737, 8.0),
  WorldCityPoint('Beijing', 39.9042, 116.4074, 8.0),
  WorldCityPoint('Taipei', 25.0330, 121.5654, 8.0),
  WorldCityPoint('Seoul', 37.5665, 126.9780, 9.0),
  WorldCityPoint('Busan', 35.1796, 129.0756, 9.0),
  WorldCityPoint('Tokyo', 35.6762, 139.6503, 9.0),
  WorldCityPoint('Osaka', 34.6937, 135.5023, 9.0),
  WorldCityPoint('Sydney', -33.8688, 151.2093, 10.0),
  WorldCityPoint('Melbourne', -37.8136, 144.9631, 10.0),
  WorldCityPoint('Brisbane', -27.4705, 153.0260, 10.0),
  WorldCityPoint('Adelaide', -34.9285, 138.6007, 9.5),
  WorldCityPoint('Perth', -31.9505, 115.8605, 8.0),
  WorldCityPoint('Auckland', -36.8485, 174.7633, 12.0),
  WorldCityPoint('Suva Fiji', -18.1416, 178.4419, 12.0),
  WorldCityPoint('Ho Chi Minh', 10.8231, 106.6297, 7.0),
  WorldCityPoint('Hanoi', 21.0285, 105.8542, 7.0),
  WorldCityPoint('Phnom Penh', 11.5564, 104.9282, 7.0),
  WorldCityPoint('Bangkok', 13.7563, 100.5018, 7.0),
  WorldCityPoint('Pattani', 6.8695, 101.2505, 7.0),
  WorldCityPoint('Yangon', 16.8409, 96.1735, 6.5),
  WorldCityPoint('Chittagong', 22.3569, 91.7832, 6.0),
  WorldCityPoint('Dhaka', 23.8103, 90.4125, 6.0),
  WorldCityPoint('Kolkata', 22.5726, 88.3639, 5.5),
  WorldCityPoint('Kathmandu', 27.7172, 85.3240, 5.75),
  WorldCityPoint('New Delhi', 28.6139, 77.2090, 5.5),
  WorldCityPoint('Hyderabad', 17.3850, 78.4867, 5.5),
  WorldCityPoint('Bengaluru', 12.9716, 77.5946, 5.5),
  WorldCityPoint('Mumbai', 19.0760, 72.8777, 5.5),
  WorldCityPoint('Male Maladewa', 4.1755, 73.5093, 5.0),
  WorldCityPoint('Karachi', 24.8607, 67.0011, 5.0),
  WorldCityPoint('Lahore', 31.5204, 74.3587, 5.0),
  WorldCityPoint('Islamabad', 33.6844, 73.0479, 5.0),
  WorldCityPoint('Kabul', 34.5553, 69.2075, 4.5),
  WorldCityPoint('Dushanbe', 38.5598, 68.7870, 5.0),
  WorldCityPoint('Tashkent', 41.2995, 69.2401, 5.0),
  WorldCityPoint('Samarkand', 39.6270, 66.9750, 5.0),
  WorldCityPoint('Bishkek', 42.8746, 74.5698, 6.0),
  WorldCityPoint('Almaty', 43.2220, 76.8512, 6.0),
  WorldCityPoint('Astana', 51.1694, 71.4491, 5.0),
  WorldCityPoint('Ashgabat', 37.9601, 58.3261, 5.0),
  WorldCityPoint('Baku', 40.4093, 49.8671, 4.0),
  WorldCityPoint('Muscat', 23.5880, 58.3829, 4.0),
  WorldCityPoint('Dubai', 25.2048, 55.2708, 4.0),
  WorldCityPoint('Abu Dhabi', 24.4539, 54.3773, 4.0),
  WorldCityPoint('Doha', 25.2854, 51.5310, 3.0),
  WorldCityPoint('Manama', 26.2285, 50.5860, 3.0),
  WorldCityPoint('Dammam', 26.4207, 50.0888, 3.0),
  WorldCityPoint('Riyadh', 24.7136, 46.6753, 3.0),
  WorldCityPoint('Kuwait', 29.3759, 47.9774, 3.0),
  WorldCityPoint('Basra', 30.5085, 47.7804, 3.0),
  WorldCityPoint('Baghdad', 33.3152, 44.3661, 3.0),
  WorldCityPoint('Teheran', 35.6892, 51.3890, 3.5),
  WorldCityPoint('Isfahan', 32.6539, 51.6660, 3.5),
  WorldCityPoint('Makkah', 21.4225, 39.8262, 3.0),
  WorldCityPoint('Jeddah', 21.4858, 39.1925, 3.0),
  WorldCityPoint('Madinah', 24.4672, 39.6024, 3.0),
  WorldCityPoint('Tabuk', 28.3835, 36.5662, 3.0),
  WorldCityPoint('Sanaa', 15.3694, 44.1910, 3.0),
  WorldCityPoint('Aden', 12.7855, 45.0187, 3.0),
  WorldCityPoint('Yerusalem', 31.7683, 35.2137, 2.0),
  WorldCityPoint('Amman', 31.9454, 35.9284, 3.0),
  WorldCityPoint('Damaskus', 33.5138, 36.2765, 3.0),
  WorldCityPoint('Beirut', 33.8938, 35.5018, 2.0),
  WorldCityPoint('Kairo', 30.0444, 31.2357, 2.0),
  WorldCityPoint('Alexandria', 31.2001, 29.9187, 2.0),
  WorldCityPoint('Khartoum', 15.5007, 32.5599, 2.0),
  WorldCityPoint('Djibouti', 11.8251, 42.5903, 3.0),
  WorldCityPoint('Mogadishu', 2.0469, 45.3182, 3.0),
  WorldCityPoint('Addis Ababa', 9.0320, 38.7469, 3.0),
  WorldCityPoint('Nairobi', -1.2921, 36.8219, 3.0),
  WorldCityPoint('Dar es Salaam', -6.7924, 39.2083, 3.0),
  WorldCityPoint('Johannesburg', -26.2041, 28.0473, 2.0),
  WorldCityPoint('Cape Town', -33.9249, 18.4241, 2.0),
  WorldCityPoint('Istanbul', 41.0082, 28.9784, 3.0),
  WorldCityPoint('Ankara', 39.9334, 32.8597, 3.0),
  WorldCityPoint('Izmir', 38.4237, 27.1428, 3.0),
  WorldCityPoint('Kazan', 55.7961, 49.1064, 3.0),
  WorldCityPoint('Moskow', 55.7558, 37.6173, 3.0),
  WorldCityPoint('Athena', 37.9838, 23.7275, 2.0),
  WorldCityPoint('Sarajevo', 43.8563, 18.4131, 1.0),
  WorldCityPoint('Wina', 48.2082, 16.3738, 1.0),
  WorldCityPoint('Roma', 41.9028, 12.4964, 1.0),
  WorldCityPoint('Berlin', 52.5200, 13.4050, 1.0),
  WorldCityPoint('Amsterdam', 52.3676, 4.9041, 1.0),
  WorldCityPoint('Brussel', 50.8503, 4.3517, 1.0),
  WorldCityPoint('Paris', 48.8566, 2.3522, 1.0),
  WorldCityPoint('Madrid', 40.4168, -3.7038, 1.0),
  WorldCityPoint('Lisbon', 38.7223, -9.1393, 0.0),
  WorldCityPoint('London', 51.5074, -0.1278, 0.0),
  WorldCityPoint('Birmingham', 52.4862, -1.8904, 0.0),
  WorldCityPoint('Stockholm', 59.3293, 18.0686, 1.0),
  WorldCityPoint('Oslo', 59.9139, 10.7522, 1.0),
  WorldCityPoint('Aljir', 36.7538, 3.0588, 1.0),
  WorldCityPoint('Tunis', 36.8065, 10.1815, 1.0),
  WorldCityPoint('Tripoli', 32.8872, 13.1913, 1.0),
  WorldCityPoint('Rabat', 34.0209, -6.8416, 1.0),
  WorldCityPoint('Casablanca', 33.5731, -7.5898, 1.0),
  WorldCityPoint('Kano', 12.0022, 8.5920, 1.0),
  WorldCityPoint('Lagos', 6.5244, 3.3792, 1.0),
  WorldCityPoint('Accra', 5.6037, -0.1870, 0.0),
  WorldCityPoint('Bamako', 12.6392, -8.0029, 0.0),
  WorldCityPoint('Dakar', 14.7167, -17.4677, 0.0),
  WorldCityPoint('Reykjavik', 64.1466, -21.9426, 0.0),
  WorldCityPoint('St. Johns', 47.5615, -52.7126, -3.5),
  WorldCityPoint('Sao Paulo', -23.5505, -46.6333, -3.0),
  WorldCityPoint('Buenos Aires', -34.6037, -58.3816, -3.0),
  WorldCityPoint('Santiago', -33.4489, -70.6693, -4.0),
  WorldCityPoint('Bogota', 4.7110, -74.0721, -5.0),
  WorldCityPoint('New York', 40.7128, -74.0060, -5.0),
  WorldCityPoint('Toronto', 43.6532, -79.3832, -5.0),
  WorldCityPoint('Chicago', 41.8781, -87.6298, -6.0),
  WorldCityPoint('Houston', 29.7604, -95.3698, -6.0),
  WorldCityPoint('Mexico City', 19.4326, -99.1332, -6.0),
  WorldCityPoint('Los Angeles', 34.0522, -118.2437, -8.0),
  WorldCityPoint('Vancouver', 49.2827, -123.1207, -8.0),
  WorldCityPoint('Honolulu', 21.3069, -157.8583, -10.0),
];
