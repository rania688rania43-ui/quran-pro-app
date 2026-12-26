import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  DateTime _nowUtc = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _webCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF020408))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) async {
            _globeReady = true;
            try {
              final dB = await rootBundle.load('assets/globe/earth-day.jpg');
              final nB = await rootBundle.load('assets/globe/earth-night.jpg');
              final bB = await rootBundle.load('assets/globe/earth-bump.png');
              final cB = await rootBundle.load('assets/globe/earth-clouds.png');
              final dUrl = 'data:image/jpeg;base64,${base64Encode(dB.buffer.asUint8List())}';
              final nUrl = 'data:image/jpeg;base64,${base64Encode(nB.buffer.asUint8List())}';
              final bUrl = 'data:image/png;base64,${base64Encode(bB.buffer.asUint8List())}';
              final cUrl = 'data:image/png;base64,${base64Encode(cB.buffer.asUint8List())}';
              await _webCtrl.runJavaScript("if(window.setGlobeTextures) window.setGlobeTextures('$dUrl','$nUrl','$bUrl','$cUrl');");
            } catch (_) {}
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
  }

  @override
  void dispose() {
    _clockTimer.cancel();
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
        return DateTime.utc(cityLocal.year, cityLocal.month, cityLocal.day, u.hour, u.minute, 0);
      }

      final prayers = {
        'Subuh': align(pt.fajr),
        'Dzuhur': align(pt.dhuhr),
        'Ashar': align(pt.asr),
        'Maghrib': align(pt.maghrib),
        'Isya': align(pt.isha),
      };

      for (final e in prayers.entries) {
        final diffSec = cityLocal.difference(e.value).inSeconds;
        if (diffSec >= 0 && diffSec <= 180) {
          final hh = e.value.hour.toString().padLeft(2, '0');
          final mm = e.value.minute.toString().padLeft(2, '0');
          results.add(LiveAdhanWave(
            city: node,
            prayerName: e.key,
            diffMinutes: diffSec ~/ 60,
            localTimeText: '$hh:$mm',
          ));
          break;
        }
      }
    }
    results.sort((a, b) => a.diffMinutes.compareTo(b.diffMinutes));
    return results;
  }
  void _pushGlobeData() {
    if (!_globeReady) return;
    final waves = _evaluateWaves(_nowUtc);
    final payload = jsonEncode({
      'userLocation': {'lat': widget.userLat, 'lng': widget.userLng},
      'allCities': kGlobalAdhanCities.map((c) => {'lat': c.lat, 'lng': c.lng}).toList(),
      'activeWaves': waves.map((w) => {'lat': w.city.lat, 'lng': w.city.lng}).toList(),
    });
    _webCtrl.runJavaScript('if(window.updateAdhanGlobe) window.updateAdhanGlobe($payload);');
  }

  void _focusOnCity(WorldCityPoint city) {
    if (_globeReady) {
      _webCtrl.runJavaScript('if(window.focusGlobeCity) window.focusGlobeCity(${city.lat}, ${city.lng});');
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeWaves = _evaluateWaves(_nowUtc);

    return Scaffold(
      backgroundColor: const Color(0xFF020408),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Container(
              color: const Color(0xFF020408),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Gelombang Adzan Dunia',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15.5),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E291E),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.greenAccent.withOpacity(0.5)),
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
          Expanded(
            flex: 52,
            child: WebViewWidget(controller: _webCtrl),
          ),
          Expanded(
            flex: 48,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFF000000),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: Colors.white12)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.graphic_eq_rounded, color: Colors.greenAccent, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Adzan Berkumandang (${activeWaves.length} Kota)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                        ),
                        const Row(
                          children: [
                            Icon(Icons.circle, color: Colors.cyanAccent, size: 8),
                            SizedBox(width: 4),
                            Text('Anda', style: TextStyle(color: Colors.white60, fontSize: 11)),
                            SizedBox(width: 10),
                            Icon(Icons.circle, color: Colors.greenAccent, size: 8),
                            SizedBox(width: 4),
                            Text('Adzan', style: TextStyle(color: Colors.white60, fontSize: 11)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12, height: 1),
                  Expanded(
                    child: activeWaves.isEmpty
                        ? const Center(
                            child: Text(
                              'Gelombang adzan sedang melintasi samudera menuju kota berikutnya...',
                              style: TextStyle(color: Colors.white60, fontSize: 12.5),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                            itemCount: activeWaves.length,
                            separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
                            itemBuilder: (_, i) {
                              final w = activeWaves[i];
                              return InkWell(
                                onTap: () => _focusOnCity(w.city),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: const BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          '${w.city.name} • Adzan ${w.prayerName}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      Text(
                                        w.diffMinutes == 0 ? 'Baru saja (${w.localTimeText})' : '${w.diffMinutes}m lalu (${w.localTimeText})',
                                        style: const TextStyle(color: Colors.greenAccent, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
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
  WorldCityPoint('Nukualofa', -21.1393, -175.2049, 13.0),
  WorldCityPoint('Apia', -13.8507, -171.7514, 13.0),
  WorldCityPoint('Suva', -18.1416, 178.4419, 12.0),
  WorldCityPoint('Auckland', -36.8485, 174.7633, 12.0),
  WorldCityPoint('Wellington', -41.2865, 174.7762, 12.0),
  WorldCityPoint('Christchurch', -43.5321, 172.6362, 12.0),
  WorldCityPoint('Noumea', -22.2758, 166.4580, 11.0),
  WorldCityPoint('Port Vila', -17.7333, 168.3273, 11.0),
  WorldCityPoint('Honiara', -9.4456, 159.9729, 11.0),
  WorldCityPoint('Sydney', -33.8688, 151.2093, 10.0),
  WorldCityPoint('Canberra', -35.2809, 149.1300, 10.0),
  WorldCityPoint('Brisbane', -27.4705, 153.0260, 10.0),
  WorldCityPoint('Gold Coast', -28.0167, 153.4000, 10.0),
  WorldCityPoint('Melbourne', -37.8136, 144.9631, 10.0),
  WorldCityPoint('Hobart', -42.8821, 147.3272, 10.0),
  WorldCityPoint('Port Moresby', -9.4438, 147.1803, 10.0),
  WorldCityPoint('Adelaide', -34.9285, 138.6007, 9.5),
  WorldCityPoint('Darwin', -12.4634, 130.8456, 9.5),
  WorldCityPoint('Merauke', -8.4932, 140.4018, 9.0),
  WorldCityPoint('Jayapura', -2.5916, 140.6690, 9.0),
  WorldCityPoint('Wamena', -4.0983, 138.9495, 9.0),
  WorldCityPoint('Nabire', -3.3676, 135.4963, 9.0),
  WorldCityPoint('Timika', -4.5467, 136.8872, 9.0),
  WorldCityPoint('Biak', -1.1767, 136.0820, 9.0),
  WorldCityPoint('Manokwari', -0.8615, 134.0620, 9.0),
  WorldCityPoint('Fakfak', -2.9264, 132.2961, 9.0),
  WorldCityPoint('Sorong', -0.8762, 131.2558, 9.0),
  WorldCityPoint('Tual', -5.6272, 132.7478, 9.0),
  WorldCityPoint('Saumlaki', -7.9814, 131.2981, 9.0),
  WorldCityPoint('Ambon', -3.6954, 128.1814, 9.0),
  WorldCityPoint('Masohi', -3.3033, 128.9539, 9.0),
  WorldCityPoint('Namlea', -3.2439, 127.0942, 9.0),
  WorldCityPoint('Tobelo', 1.7283, 128.0094, 9.0),
  WorldCityPoint('Tidore', 0.6844, 127.4050, 9.0),
  WorldCityPoint('Ternate', 0.7893, 127.3776, 9.0),
  WorldCityPoint('Sanana', -2.0542, 125.9756, 9.0),
  WorldCityPoint('Dili', -8.5569, 125.5603, 9.0),
  WorldCityPoint('Atambua', -9.1061, 124.8925, 8.0),
  WorldCityPoint('Kupang', -10.1772, 123.6070, 8.0),
  WorldCityPoint('Rote', -10.7333, 123.1167, 8.0),
  WorldCityPoint('Ende', -8.8432, 121.6623, 8.0),
  WorldCityPoint('Maumere', -8.6199, 122.2111, 8.0),
  WorldCityPoint('Waingapu', -9.6567, 120.2641, 8.0),
  WorldCityPoint('Labuan Bajo', -8.4964, 119.8877, 8.0),
  WorldCityPoint('Bima', -8.4606, 118.7267, 8.0),
  WorldCityPoint('Sumbawa Besar', -8.4932, 117.4202, 8.0),
  WorldCityPoint('Mataram', -8.5833, 116.1167, 8.0),
  WorldCityPoint('Denpasar', -8.6705, 115.2126, 8.0),
  WorldCityPoint('Singaraja', -8.1120, 115.0882, 8.0),
  WorldCityPoint('Luwuk', -0.9516, 122.7875, 8.0),
  WorldCityPoint('Baubau', -5.4633, 122.6022, 8.0),
  WorldCityPoint('Kendari', -3.9985, 122.5129, 8.0),
  WorldCityPoint('Kolaka', -4.0547, 121.6003, 8.0),
  WorldCityPoint('Gorontalo', 0.5435, 123.0568, 8.0),
  WorldCityPoint('Bitung', 1.4404, 125.1217, 8.0),
  WorldCityPoint('Manado', 1.4748, 124.8421, 8.0),
  WorldCityPoint('Kotamobagu', 0.7333, 124.3167, 8.0),
  WorldCityPoint('Tolitoli', 1.0389, 120.8189, 8.0),
  WorldCityPoint('Poso', -1.3959, 120.7524, 8.0),
  WorldCityPoint('Palu', -0.8917, 119.8707, 8.0),
  WorldCityPoint('Mamuju', -2.6748, 118.8885, 8.0),
  WorldCityPoint('Palopo', -2.9925, 120.1969, 8.0),
  WorldCityPoint('Parepare', -4.0135, 119.6255, 8.0),
  WorldCityPoint('Watampone', -4.5386, 120.3279, 8.0),
  WorldCityPoint('Bulukumba', -5.5561, 120.1950, 8.0),
  WorldCityPoint('Makassar', -5.1477, 119.4327, 8.0),
  WorldCityPoint('Tarakan', 3.3274, 117.5785, 8.0),
  WorldCityPoint('Tanjung Selor', 2.8375, 117.3653, 8.0),
  WorldCityPoint('Berau', 2.1544, 117.4967, 8.0),
  WorldCityPoint('Bontang', 0.1333, 117.5000, 8.0),
  WorldCityPoint('Samarinda', -0.5022, 117.1536, 8.0),
  WorldCityPoint('Balikpapan', -1.2379, 116.8529, 8.0),
  WorldCityPoint('Kotabaru', -3.2375, 116.2244, 8.0),
  WorldCityPoint('Martapura', -3.4106, 114.8481, 8.0),
  WorldCityPoint('Banjarmasin', -3.3194, 114.5908, 8.0),
  WorldCityPoint('Palangkaraya', -2.2161, 113.9135, 7.0),
  WorldCityPoint('Sampit', -2.5315, 112.9496, 7.0),
  WorldCityPoint('Pangkalan Bun', -2.6832, 111.6259, 7.0),
  WorldCityPoint('Ketapang', -1.8500, 109.9833, 7.0),
  WorldCityPoint('Sintang', 0.0681, 111.4981, 7.0),
  WorldCityPoint('Pontianak', -0.0263, 109.3425, 7.0),
  WorldCityPoint('Singkawang', 0.9092, 108.9846, 7.0),
  WorldCityPoint('Banyuwangi', -8.2192, 114.3691, 7.0),
  WorldCityPoint('Jember', -8.1845, 113.6681, 7.0),
  WorldCityPoint('Probolinggo', -7.7543, 113.2159, 7.0),
  WorldCityPoint('Malang', -7.9666, 112.6326, 7.0),
  WorldCityPoint('Pasuruan', -7.6453, 112.9075, 7.0),
  WorldCityPoint('Sidoarjo', -7.4478, 112.7183, 7.0),
  WorldCityPoint('Surabaya', -7.2575, 112.7521, 7.0),
  WorldCityPoint('Gresik', -7.1566, 112.6555, 7.0),
  WorldCityPoint('Kediri', -7.8480, 112.0178, 7.0),
  WorldCityPoint('Madiun', -7.6298, 111.5239, 7.0),
  WorldCityPoint('Solo', -7.5755, 110.8243, 7.0),
  WorldCityPoint('Yogyakarta', -7.7956, 110.3695, 7.0),
  WorldCityPoint('Magelang', -7.4797, 110.2177, 7.0),
  WorldCityPoint('Semarang', -6.9667, 110.4167, 7.0),
  WorldCityPoint('Pekalongan', -6.8898, 109.6746, 7.0),
  WorldCityPoint('Purwokerto', -7.4244, 109.2302, 7.0),
  WorldCityPoint('Tegal', -6.8797, 109.1256, 7.0),
  WorldCityPoint('Cirebon', -6.7320, 108.5523, 7.0),
  WorldCityPoint('Tasikmalaya', -7.3274, 108.2207, 7.0),
  WorldCityPoint('Garut', -7.2279, 107.9087, 7.0),
  WorldCityPoint('Bandung', -6.9175, 107.6191, 7.0),
  WorldCityPoint('Sukabumi', -6.9277, 106.9300, 7.0),
  WorldCityPoint('Bogor', -6.5971, 106.8060, 7.0),
  WorldCityPoint('Bekasi', -6.2383, 106.9756, 7.0),
  WorldCityPoint('Depok', -6.4025, 106.7942, 7.0),
  WorldCityPoint('Jakarta', -6.2088, 106.8456, 7.0),
  WorldCityPoint('Tangerang', -6.1702, 106.6403, 7.0),
  WorldCityPoint('Serang', -6.1149, 106.1502, 7.0),
  WorldCityPoint('Cilegon', -6.0023, 106.0112, 7.0),
  WorldCityPoint('Bandar Lampung', -5.4500, 105.2667, 7.0),
  WorldCityPoint('Metro', -5.1131, 105.3067, 7.0),
  WorldCityPoint('Pangkalpinang', -2.1316, 106.1169, 7.0),
  WorldCityPoint('Tanjung Pandan', -2.7417, 107.6383, 7.0),
  WorldCityPoint('Palembang', -2.9761, 104.7754, 7.0),
  WorldCityPoint('Lubuklinggau', -3.2967, 102.8617, 7.0),
  WorldCityPoint('Bengkulu', -3.7928, 102.2608, 7.0),
  WorldCityPoint('Jambi', -1.6101, 103.6131, 7.0),
  WorldCityPoint('Tanjungpinang', 0.9188, 104.4554, 7.0),
  WorldCityPoint('Batam', 1.0456, 104.0305, 7.0),
  WorldCityPoint('Dumai', 1.6671, 101.4432, 7.0),
  WorldCityPoint('Pekanbaru', 0.5071, 101.4478, 7.0),
  WorldCityPoint('Bukittinggi', -0.3056, 100.3692, 7.0),
  WorldCityPoint('Padang', -0.9471, 100.4172, 7.0),
  WorldCityPoint('Sibolga', 1.7427, 98.7792, 7.0),
  WorldCityPoint('Pematangsiantar', 2.9595, 99.0687, 7.0),
  WorldCityPoint('Medan', 3.5952, 98.6722, 7.0),
  WorldCityPoint('Binjai', 3.6001, 98.4854, 7.0),
  WorldCityPoint('Langsa', 4.4683, 97.9683, 7.0),
  WorldCityPoint('Lhokseumawe', 5.1801, 97.1507, 7.0),
  WorldCityPoint('Meulaboh', 4.1363, 96.1285, 7.0),
  WorldCityPoint('Banda Aceh', 5.5483, 95.3238, 7.0),
  WorldCityPoint('Sabang', 5.8932, 95.3214, 7.0),
  WorldCityPoint('Johor Bahru', 1.4927, 103.7414, 8.0),
  WorldCityPoint('Singapura', 1.3521, 103.8198, 8.0),
  WorldCityPoint('Melaka', 2.1896, 102.2501, 8.0),
  WorldCityPoint('Kuala Lumpur', 3.1390, 101.6869, 8.0),
  WorldCityPoint('Ipoh', 4.5975, 101.0901, 8.0),
  WorldCityPoint('Penang', 5.4141, 100.3288, 8.0),
  WorldCityPoint('Alor Setar', 6.1248, 100.3678, 8.0),
  WorldCityPoint('Kota Bharu', 6.1254, 102.2381, 8.0),
  WorldCityPoint('Kuantan', 3.8077, 103.3260, 8.0),
  WorldCityPoint('Kuching', 1.5533, 110.3592, 8.0),
  WorldCityPoint('Sibu', 2.2873, 111.8305, 8.0),
  WorldCityPoint('Miri', 4.3995, 113.9914, 8.0),
  WorldCityPoint('Bandar Seri Begawan', 4.9031, 114.9398, 8.0),
  WorldCityPoint('Kota Kinabalu', 5.9804, 116.0735, 8.0),
  WorldCityPoint('Sandakan', 5.8394, 118.1172, 8.0),
  WorldCityPoint('Tawau', 4.2447, 117.8912, 8.0),
  WorldCityPoint('Zamboanga', 6.9214, 122.0790, 8.0),
  WorldCityPoint('Davao', 7.1907, 125.4553, 8.0),
  WorldCityPoint('Cebu', 10.3157, 123.8854, 8.0),
  WorldCityPoint('Manila', 14.5995, 120.9842, 8.0),
  WorldCityPoint('Hong Kong', 22.3193, 114.1694, 8.0),
  WorldCityPoint('Shenzhen', 22.5431, 114.0579, 8.0),
  WorldCityPoint('Guangzhou', 23.1291, 113.2644, 8.0),
  WorldCityPoint('Kunming', 25.0389, 102.7183, 8.0),
  WorldCityPoint('Chengdu', 30.5728, 104.0668, 8.0),
  WorldCityPoint('Xi An', 34.3416, 108.9398, 8.0),
  WorldCityPoint('Lanzhou', 36.0611, 103.8343, 8.0),
  WorldCityPoint('Urumqi', 43.8256, 87.6168, 8.0),
  WorldCityPoint('Kashgar', 39.4677, 75.9938, 8.0),
  WorldCityPoint('Shanghai', 31.2304, 121.4737, 8.0),
  WorldCityPoint('Beijing', 39.9042, 116.4074, 8.0),
  WorldCityPoint('Taipei', 25.0330, 121.5654, 8.0),
  WorldCityPoint('Seoul', 37.5665, 126.9780, 9.0),
  WorldCityPoint('Busan', 35.1796, 129.0756, 9.0),
  WorldCityPoint('Tokyo', 35.6762, 139.6503, 9.0),
  WorldCityPoint('Osaka', 34.6937, 135.5023, 9.0),
  WorldCityPoint('Sapporo', 43.0618, 141.3545, 9.0),
  WorldCityPoint('Ho Chi Minh', 10.8231, 106.6297, 7.0),
  WorldCityPoint('Da Nang', 16.0544, 108.2022, 7.0),
  WorldCityPoint('Hanoi', 21.0285, 105.8542, 7.0),
  WorldCityPoint('Phnom Penh', 11.5564, 104.9282, 7.0),
  WorldCityPoint('Vientiane', 17.9757, 102.6331, 7.0),
  WorldCityPoint('Bangkok', 13.7563, 100.5018, 7.0),
  WorldCityPoint('Chiang Mai', 18.7883, 98.9853, 7.0),
  WorldCityPoint('Hat Yai', 7.0084, 100.4747, 7.0),
  WorldCityPoint('Pattani', 6.8695, 101.2505, 7.0),
  WorldCityPoint('Yangon', 16.8409, 96.1735, 6.5),
  WorldCityPoint('Mandalay', 21.9588, 96.0891, 6.5),
  WorldCityPoint('Coxs Bazar', 21.4272, 92.0058, 6.0),
  WorldCityPoint('Chittagong', 22.3569, 91.7832, 6.0),
  WorldCityPoint('Sylhet', 24.8949, 91.8687, 6.0),
  WorldCityPoint('Dhaka', 23.8103, 90.4125, 6.0),
  WorldCityPoint('Khulna', 22.8456, 89.5403, 6.0),
  WorldCityPoint('Kolkata', 22.5726, 88.3639, 5.5),
  WorldCityPoint('Patna', 25.5941, 85.1376, 5.5),
  WorldCityPoint('Kathmandu', 27.7172, 85.3240, 5.75),
  WorldCityPoint('Lucknow', 26.8467, 80.9462, 5.5),
  WorldCityPoint('New Delhi', 28.6139, 77.2090, 5.5),
  WorldCityPoint('Jaipur', 26.9124, 75.7873, 5.5),
  WorldCityPoint('Srinagar', 34.0837, 74.7973, 5.5),
  WorldCityPoint('Bhopal', 23.2599, 77.4126, 5.5),
  WorldCityPoint('Ahmedabad', 23.0225, 72.5714, 5.5),
  WorldCityPoint('Hyderabad', 17.3850, 78.4867, 5.5),
  WorldCityPoint('Bengaluru', 12.9716, 77.5946, 5.5),
  WorldCityPoint('Chennai', 13.0827, 80.2707, 5.5),
  WorldCityPoint('Kochi', 9.9312, 76.2673, 5.5),
  WorldCityPoint('Mumbai', 19.0760, 72.8777, 5.5),
  WorldCityPoint('Colombo', 6.9271, 79.8612, 5.5),
  WorldCityPoint('Male', 4.1755, 73.5093, 5.0),
  WorldCityPoint('Karachi', 24.8607, 67.0011, 5.0),
  WorldCityPoint('Quetta', 30.1798, 66.9750, 5.0),
  WorldCityPoint('Multan', 30.1575, 71.5249, 5.0),
  WorldCityPoint('Faisalabad', 31.4504, 73.1350, 5.0),
  WorldCityPoint('Lahore', 31.5204, 74.3587, 5.0),
  WorldCityPoint('Islamabad', 33.6844, 73.0479, 5.0),
  WorldCityPoint('Peshawar', 34.0151, 71.5249, 5.0),
  WorldCityPoint('Kabul', 34.5553, 69.2075, 4.5),
  WorldCityPoint('Kandahar', 31.6289, 65.7372, 4.5),
  WorldCityPoint('Herat', 34.3529, 62.2040, 4.5),
  WorldCityPoint('Dushanbe', 38.5598, 68.7870, 5.0),
  WorldCityPoint('Tashkent', 41.2995, 69.2401, 5.0),
  WorldCityPoint('Samarkand', 39.6270, 66.9750, 5.0),
  WorldCityPoint('Bukhara', 39.7681, 64.4556, 5.0),
  WorldCityPoint('Bishkek', 42.8746, 74.5698, 6.0),
  WorldCityPoint('Osh', 40.5140, 72.8161, 6.0),
  WorldCityPoint('Almaty', 43.2220, 76.8512, 6.0),
  WorldCityPoint('Shymkent', 42.3417, 69.5901, 5.0),
  WorldCityPoint('Astana', 51.1694, 71.4491, 5.0),
  WorldCityPoint('Ashgabat', 37.9601, 58.3261, 5.0),
  WorldCityPoint('Baku', 40.4093, 49.8671, 4.0),
  WorldCityPoint('Tbilisi', 41.7151, 44.8271, 4.0),
  WorldCityPoint('Grozny', 43.3189, 45.6981, 3.0),
  WorldCityPoint('Makhachkala', 42.9849, 47.5047, 3.0),
  WorldCityPoint('Salalah', 17.0151, 54.0924, 4.0),
  WorldCityPoint('Muscat', 23.5880, 58.3829, 4.0),
  WorldCityPoint('Fujairah', 25.1288, 56.3265, 4.0),
  WorldCityPoint('Sharjah', 25.3463, 55.4209, 4.0),
  WorldCityPoint('Dubai', 25.2048, 55.2708, 4.0),
  WorldCityPoint('Abu Dhabi', 24.4539, 54.3773, 4.0),
  WorldCityPoint('Doha', 25.2854, 51.5310, 3.0),
  WorldCityPoint('Manama', 26.2285, 50.5860, 3.0),
  WorldCityPoint('Dammam', 26.4207, 50.0888, 3.0),
  WorldCityPoint('Hofuf', 25.3833, 49.5833, 3.0),
  WorldCityPoint('Riyadh', 24.7136, 46.6753, 3.0),
  WorldCityPoint('Buraidah', 26.3260, 43.9750, 3.0),
  WorldCityPoint('Hail', 27.5114, 41.7208, 3.0),
  WorldCityPoint('Kuwait', 29.3759, 47.9774, 3.0),
  WorldCityPoint('Basra', 30.5085, 47.7804, 3.0),
  WorldCityPoint('Najaf', 31.9996, 44.3267, 3.0),
  WorldCityPoint('Baghdad', 33.3152, 44.3661, 3.0),
  WorldCityPoint('Erbil', 36.1911, 44.0092, 3.0),
  WorldCityPoint('Mosul', 36.3489, 43.1577, 3.0),
  WorldCityPoint('Mashhad', 36.2605, 59.6168, 3.5),
  WorldCityPoint('Teheran', 35.6892, 51.3890, 3.5),
  WorldCityPoint('Qom', 34.6401, 50.8764, 3.5),
  WorldCityPoint('Isfahan', 32.6539, 51.6660, 3.5),
  WorldCityPoint('Shiraz', 29.5918, 52.5837, 3.5),
  WorldCityPoint('Tabriz', 38.0962, 46.2738, 3.5),
  WorldCityPoint('Abha', 18.2164, 42.5053, 3.0),
  WorldCityPoint('Taif', 21.2854, 40.4262, 3.0),
  WorldCityPoint('Makkah', 21.4225, 39.8262, 3.0),
  WorldCityPoint('Jeddah', 21.4858, 39.1925, 3.0),
  WorldCityPoint('Yanbu', 24.0895, 38.0618, 3.0),
  WorldCityPoint('Madinah', 24.4672, 39.6024, 3.0),
  WorldCityPoint('Tabuk', 28.3835, 36.5662, 3.0),
  WorldCityPoint('Mukalla', 14.5425, 49.1242, 3.0),
  WorldCityPoint('Aden', 12.7855, 45.0187, 3.0),
  WorldCityPoint('Taiz', 13.5789, 44.0178, 3.0),
  WorldCityPoint('Sanaa', 15.3694, 44.1910, 3.0),
  WorldCityPoint('Hodeidah', 14.7978, 42.9545, 3.0),
  WorldCityPoint('Aqaba', 29.5321, 35.0063, 3.0),
  WorldCityPoint('Amman', 31.9454, 35.9284, 3.0),
  WorldCityPoint('Yerusalem', 31.7683, 35.2137, 2.0),
  WorldCityPoint('Gaza', 31.5017, 34.4668, 2.0),
  WorldCityPoint('Damaskus', 33.5138, 36.2765, 3.0),
  WorldCityPoint('Homs', 34.7324, 36.7137, 3.0),
  WorldCityPoint('Aleppo', 36.2021, 37.1343, 3.0),
  WorldCityPoint('Beirut', 33.8938, 35.5018, 2.0),
  WorldCityPoint('Tripoli Lebanon', 34.4367, 35.8497, 2.0),
  WorldCityPoint('Aswan', 24.0889, 32.8998, 2.0),
  WorldCityPoint('Luxor', 25.6872, 32.6396, 2.0),
  WorldCityPoint('Kairo', 30.0444, 31.2357, 2.0),
  WorldCityPoint('Giza', 30.0131, 31.2089, 2.0),
  WorldCityPoint('Port Said', 31.2653, 32.3019, 2.0),
  WorldCityPoint('Alexandria', 31.2001, 29.9187, 2.0),
  WorldCityPoint('Port Sudan', 19.6158, 37.2164, 2.0),
  WorldCityPoint('Khartoum', 15.5007, 32.5599, 2.0),
  WorldCityPoint('Asmara', 15.3229, 38.9251, 3.0),
  WorldCityPoint('Djibouti', 11.8251, 42.5903, 3.0),
  WorldCityPoint('Hargeisa', 9.5600, 44.0650, 3.0),
  WorldCityPoint('Mogadishu', 2.0469, 45.3182, 3.0),
  WorldCityPoint('Addis Ababa', 9.0320, 38.7469, 3.0),
  WorldCityPoint('Mombasa', -4.0435, 39.6682, 3.0),
  WorldCityPoint('Nairobi', -1.2921, 36.8219, 3.0),
  WorldCityPoint('Kampala', 0.3476, 32.5825, 3.0),
  WorldCityPoint('Kigali', -1.9441, 30.0619, 3.0),
  WorldCityPoint('Zanzibar', -6.1659, 39.2026, 3.0),
  WorldCityPoint('Dar es Salaam', -6.7924, 39.2083, 3.0),
  WorldCityPoint('Moroni', -11.7172, 43.2473, 3.0),
  WorldCityPoint('Maputo', -25.9692, 32.5732, 2.0),
  WorldCityPoint('Durban', -29.8587, 31.0218, 2.0),
  WorldCityPoint('Johannesburg', -26.2041, 28.0473, 2.0),
  WorldCityPoint('Cape Town', -33.9249, 18.4241, 2.0),
  WorldCityPoint('Diyarbakir', 37.9144, 40.2306, 3.0),
  WorldCityPoint('Gaziantep', 37.0662, 37.3833, 3.0),
  WorldCityPoint('Konya', 37.8746, 32.4932, 3.0),
  WorldCityPoint('Ankara', 39.9334, 32.8597, 3.0),
  WorldCityPoint('Bursa', 40.1885, 29.0610, 3.0),
  WorldCityPoint('Istanbul', 41.0082, 28.9784, 3.0),
  WorldCityPoint('Izmir', 38.4237, 27.1428, 3.0),
  WorldCityPoint('Ufa', 54.7388, 55.9721, 5.0),
  WorldCityPoint('Kazan', 55.7961, 49.1064, 3.0),
  WorldCityPoint('Moskow', 55.7558, 37.6173, 3.0),
  WorldCityPoint('Athena', 37.9838, 23.7275, 2.0),
  WorldCityPoint('Sofia', 42.6977, 23.3219, 2.0),
  WorldCityPoint('Skopje', 41.9981, 21.4254, 1.0),
  WorldCityPoint('Pristina', 42.6629, 21.1655, 1.0),
  WorldCityPoint('Tirana', 41.3275, 19.8187, 1.0),
  WorldCityPoint('Sarajevo', 43.8563, 18.4131, 1.0),
  WorldCityPoint('Wina', 48.2082, 16.3738, 1.0),
  WorldCityPoint('Warsawa', 52.2297, 21.0122, 1.0),
  WorldCityPoint('Berlin', 52.5200, 13.4050, 1.0),
  WorldCityPoint('Frankfurt', 50.1109, 8.6821, 1.0),
  WorldCityPoint('Munich', 48.1351, 11.5820, 1.0),
  WorldCityPoint('Zurich', 47.3769, 8.5417, 1.0),
  WorldCityPoint('Milan', 45.4642, 9.1900, 1.0),
  WorldCityPoint('Roma', 41.9028, 12.4964, 1.0),
  WorldCityPoint('Amsterdam', 52.3676, 4.9041, 1.0),
  WorldCityPoint('Rotterdam', 51.9244, 4.4777, 1.0),
  WorldCityPoint('Brussel', 50.8503, 4.3517, 1.0),
  WorldCityPoint('Paris', 48.8566, 2.3522, 1.0),
  WorldCityPoint('Lyon', 45.7640, 4.8357, 1.0),
  WorldCityPoint('Marseille', 43.2965, 5.3698, 1.0),
  WorldCityPoint('Barcelona', 41.3874, 2.1686, 1.0),
  WorldCityPoint('Madrid', 40.4168, -3.7038, 1.0),
  WorldCityPoint('Sevilla', 37.3891, -5.9845, 1.0),
  WorldCityPoint('Granada', 37.1773, -3.5986, 1.0),
  WorldCityPoint('Lisbon', 38.7223, -9.1393, 0.0),
  WorldCityPoint('London', 51.5074, -0.1278, 0.0),
  WorldCityPoint('Birmingham', 52.4862, -1.8904, 0.0),
  WorldCityPoint('Manchester', 53.4808, -2.2426, 0.0),
  WorldCityPoint('Dublin', 53.3498, -6.2603, 0.0),
  WorldCityPoint('Kopenhagen', 55.6761, 12.5683, 1.0),
  WorldCityPoint('Malmo', 55.6050, 13.0038, 1.0),
  WorldCityPoint('Stockholm', 59.3293, 18.0686, 1.0),
  WorldCityPoint('Oslo', 59.9139, 10.7522, 1.0),
  WorldCityPoint('Helsinki', 60.1699, 24.9384, 2.0),
  WorldCityPoint('Benghazi', 32.1194, 20.0868, 2.0),
  WorldCityPoint('Tripoli', 32.8872, 13.1913, 1.0),
  WorldCityPoint('Sfax', 34.7406, 10.7603, 1.0),
  WorldCityPoint('Tunis', 36.8065, 10.1815, 1.0),
  WorldCityPoint('Constantine', 36.3650, 6.6147, 1.0),
  WorldCityPoint('Aljir', 36.7538, 3.0588, 1.0),
  WorldCityPoint('Oran', 35.6969, -0.6331, 1.0),
  WorldCityPoint('Fes', 34.0181, -5.0078, 1.0),
  WorldCityPoint('Rabat', 34.0209, -6.8416, 1.0),
  WorldCityPoint('Casablanca', 33.5731, -7.5898, 1.0),
  WorldCityPoint('Marrakesh', 31.6295, -7.9811, 1.0),
  WorldCityPoint('Nouakchott', 18.0735, -15.9582, 0.0),
  WorldCityPoint('Dakar', 14.7167, -17.4677, 0.0),
  WorldCityPoint('Banjul', 13.4549, -16.5790, 0.0),
  WorldCityPoint('Conakry', 9.6412, -13.5784, 0.0),
  WorldCityPoint('Freetown', 8.4657, -13.2317, 0.0),
  WorldCityPoint('Bamako', 12.6392, -8.0029, 0.0),
  WorldCityPoint('Abidjan', 5.3600, -4.0083, 0.0),
  WorldCityPoint('Ouagadougou', 12.3714, -1.5197, 0.0),
  WorldCityPoint('Accra', 5.6037, -0.1870, 0.0),
  WorldCityPoint('Niamey', 13.5116, 2.1254, 1.0),
  WorldCityPoint('Lagos', 6.5244, 3.3792, 1.0),
  WorldCityPoint('Abuja', 9.0765, 7.3986, 1.0),
  WorldCityPoint('Kano', 12.0022, 8.5920, 1.0),
  WorldCityPoint('Ndjamena', 12.1348, 15.0557, 1.0),
  WorldCityPoint('Reykjavik', 64.1466, -21.9426, 0.0),
  WorldCityPoint('St. Johns', 47.5615, -52.7126, -3.5),
  WorldCityPoint('Sao Paulo', -23.5505, -46.6333, -3.0),
  WorldCityPoint('Rio de Janeiro', -22.9068, -43.1729, -3.0),
  WorldCityPoint('Buenos Aires', -34.6037, -58.3816, -3.0),
  WorldCityPoint('Santiago', -33.4489, -70.6693, -4.0),
  WorldCityPoint('Paramaribo', 5.8520, -55.2038, -3.0),
  WorldCityPoint('Georgetown', 6.8013, -58.1551, -4.0),
  WorldCityPoint('Caracas', 10.4806, -66.9036, -4.0),
  WorldCityPoint('Bogota', 4.7110, -74.0721, -5.0),
  WorldCityPoint('Lima', -12.0464, -77.0428, -5.0),
  WorldCityPoint('Halifax', 44.6488, -63.5752, -4.0),
  WorldCityPoint('Montreal', 45.5017, -73.5673, -5.0),
  WorldCityPoint('Ottawa', 45.4215, -75.6972, -5.0),
  WorldCityPoint('Toronto', 43.6532, -79.3832, -5.0),
  WorldCityPoint('Boston', 42.3601, -71.0589, -5.0),
  WorldCityPoint('New York', 40.7128, -74.0060, -5.0),
  WorldCityPoint('Philadelphia', 39.9526, -75.1652, -5.0),
  WorldCityPoint('Washington DC', 38.9072, -77.0369, -5.0),
  WorldCityPoint('Atlanta', 33.7490, -84.3880, -5.0),
  WorldCityPoint('Miami', 25.7617, -80.1918, -5.0),
  WorldCityPoint('Detroit', 42.3314, -83.0458, -5.0),
  WorldCityPoint('Chicago', 41.8781, -87.6298, -6.0),
  WorldCityPoint('Minneapolis', 44.9778, -93.2650, -6.0),
  WorldCityPoint('Dallas', 32.7767, -96.7970, -6.0),
  WorldCityPoint('Houston', 29.7604, -95.3698, -6.0),
  WorldCityPoint('Mexico City', 19.4326, -99.1332, -6.0),
  WorldCityPoint('Denver', 39.7392, -104.9903, -7.0),
  WorldCityPoint('Phoenix', 33.4484, -112.0740, -7.0),
  WorldCityPoint('Calgary', 51.0447, -114.0719, -7.0),
  WorldCityPoint('Edmonton', 53.5461, -113.4938, -7.0),
  WorldCityPoint('Los Angeles', 34.0522, -118.2437, -8.0),
  WorldCityPoint('San Francisco', 37.7749, -122.4194, -8.0),
  WorldCityPoint('Seattle', 47.6062, -122.3321, -8.0),
  WorldCityPoint('Vancouver', 49.2827, -123.1207, -8.0),
  WorldCityPoint('Anchorage', 61.2181, -149.9003, -9.0),
  WorldCityPoint('Honolulu', 21.3069, -157.8583, -10.0),
];
