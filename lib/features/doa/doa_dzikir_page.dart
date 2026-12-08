import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DoaDzikirPage extends StatefulWidget {
  const DoaDzikirPage({super.key});

  @override
  State<DoaDzikirPage> createState() => _DoaDzikirPageState();
}

class _DoaDzikirPageState extends State<DoaDzikirPage> {
  String _cityName = 'Jakarta Selatan, Indonesia';
  double _qiblaAngle = 295.15;
  double _distanceKm = 7920;
  bool _wasAligned = false;

  int _tasbihCount = 0;
  int _tasbihTarget = 33;
  int _dzikirIdx = 0;

  static const List<Map<String, String>> _shortDzikir = [
    {'arab': 'سُبْحَانَ اللّٰهِ وَبِحَمْدِهِ', 'latin': 'Subhanallahi wa bihamdihi', 'arti': 'Mahasuci Allah dan segala puji bagi-Nya.'},
    {'arab': 'اَسْتَغْفِرُ اللّٰهَ الْعَظِيْمَ', 'latin': 'Astaghfirullahal \'adzim', 'arti': 'Aku memohon ampun kepada Allah Yang Mahaagung.'},
    {'arab': 'لَا حَوْلَ وَلَا قُوَّةَ اِلَّا بِاللّٰهِ', 'latin': 'La haula wa la quwwata illa billah', 'arti': 'Tiada daya dan upaya melainkan dengan pertolongan Allah.'},
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedCoordinates();
  }

  Future<void> _loadSavedCoordinates() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('saved_lat') ?? -6.2446;
    final lng = prefs.getDouble('saved_lng') ?? 106.7835;
    final name = prefs.getString('saved_city_name') ?? 'Jakarta Selatan, Indonesia';
    final coords = Coordinates(lat, lng);
    final distMeters = Geolocator.distanceBetween(lat, lng, 21.4225, 39.8262);
    if (!mounted) return;
    setState(() {
      _cityName = name;
      _qiblaAngle = Qibla(coords).direction;
      _distanceKm = distMeters / 1000.0;
    });
  }
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dz = _shortDzikir[_dzikirIdx];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        title: const Text('Arah Kiblat', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 42),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF1E5641), Color(0xFF2E7D5B)]),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(children: [
                const Icon(Icons.explore_outlined, color: Color(0xFFD4AF37), size: 30),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_cityName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text('Sudut Ka\'bah ${_qiblaAngle.toStringAsFixed(1)}° • Jarak ${_distanceKm.toStringAsFixed(0)} km', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ])),
              ]),
            ),
            const SizedBox(height: 14),
            StreamBuilder<CompassEvent>(
              stream: FlutterCompass.events,
              builder: (_, snapshot) {
                final heading = snapshot.data?.heading;
                final accuracy = snapshot.data?.accuracy;
                final needsCal = heading == null || (accuracy != null && accuracy < 15);
                final currentHeading = heading ?? 0;
                final diff = ((_qiblaAngle - currentHeading + 540) % 360) - 180;
                final isAligned = heading != null && diff.abs() <= 4;

                if (isAligned && !_wasAligned) {
                  HapticFeedback.lightImpact();
                }
                _wasAligned = isAligned;
                final angleRad = (_qiblaAngle - currentHeading) * (math.pi / 180);

                return Column(children: [
                  if (needsCal)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: primary.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
                      child: Row(children: [
                        Icon(Icons.all_inclusive_rounded, color: primary, size: 20),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('Gerakkan HP membentuk angka 8 (∞) perlahan untuk menyelaraskan sensor kompas.', style: TextStyle(fontSize: 11.5))),
                      ]),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: isAligned ? const Color(0xFF1E5641) : primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isAligned ? '✓ Menghadap Arah Ka\'bah' : 'Putar HP hingga panah emas lurus ke atas (${diff.abs().toStringAsFixed(0)}°)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isAligned ? Colors.white : primary),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 225,
                    height: 225,
                    child: Stack(alignment: Alignment.center, children: [
                      CustomPaint(
                        size: const Size(216, 216),
                        painter: _QiblaDialPainter(
                          ringColor: isAligned ? const Color(0xFF2E7D5B) : primary.withOpacity(0.35),
                          tickColor: isDark ? Colors.white38 : Colors.black26,
                        ),
                      ),
                      const Positioned(top: 0, child: Icon(Icons.arrow_drop_down_rounded, size: 32, color: Color(0xFFD4AF37))),
                      Transform.rotate(
                        angle: angleRad,
                        child: SizedBox(
                          width: 192,
                          height: 192,
                          child: Stack(alignment: Alignment.center, children: [
                            Positioned(
                              top: 10,
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1A1A1A),
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: const Color(0xFFD4AF37), width: 1.5),
                                ),
                                child: const Icon(Icons.mosque_rounded, color: Color(0xFFD4AF37), size: 16),
                              ),
                            ),
                            CustomPaint(
                              size: const Size(40, 130),
                              painter: _QiblaNeedlePainter(active: isAligned),
                            ),
                          ]),
                        ),
                      ),
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFD4AF37),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ]),
                  ),
                ]);
              },
            ),
            const SizedBox(height: 16),
            const Divider(),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Tasbih & Dzikir Singkat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
              TextButton(
                onPressed: () => setState(() => _dzikirIdx = (_dzikirIdx + 1) % _shortDzikir.length),
                child: const Text('Ganti Bacaan ↻', style: TextStyle(fontSize: 12)),
              ),
            ]),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: primary.withOpacity(0.06),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(dz['arab']!, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: 'LPMQ', fontSize: 20, fontWeight: FontWeight.w500, color: primary)),
                    const SizedBox(height: 4),
                    Text(dz['latin']!, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, fontWeight: FontWeight.w600)),
                    Text(dz['arti']!, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: primary.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                        child: Text('Hitungan: $_tasbihCount / $_tasbihTarget', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: primary)),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => setState(() => _tasbihTarget = _tasbihTarget == 33 ? 100 : 33),
                        child: Text('Ubah Target', style: TextStyle(fontSize: 11, color: primary, decoration: TextDecoration.underline)),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => setState(() => _tasbihCount = 0),
                        child: const Icon(Icons.refresh_rounded, size: 17, color: Colors.grey),
                      ),
                    ]),
                  ]),
                ),
                const SizedBox(width: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(42),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _tasbihCount = (_tasbihCount + 1) > _tasbihTarget ? 1 : _tasbihCount + 1);
                  },
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(colors: [Color(0xFF1E5641), Color(0xFF2E7D5B)]),
                      boxShadow: [BoxShadow(color: primary.withOpacity(0.25), blurRadius: 8, offset: const Offset(0, 3))],
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('$_tasbihCount', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                      const Text('TEKAN', style: TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 1)),
                    ]),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _QiblaDialPainter extends CustomPainter {
  final Color ringColor;
  final Color tickColor;
  _QiblaDialPainter({required this.ringColor, required this.tickColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;

    final outerPaint = Paint()..color = ringColor..style = PaintingStyle.stroke..strokeWidth = 3;
    final innerPaint = Paint()..color = ringColor.withOpacity(0.45)..style = PaintingStyle.stroke..strokeWidth = 1.2;
    canvas.drawCircle(center, radius, outerPaint);
    canvas.drawCircle(center, radius - 14, innerPaint);

    for (int deg = 0; deg < 360; deg += 15) {
      final rad = (deg - 90) * math.pi / 180;
      final isMajor = deg % 90 == 0;
      final p1 = Offset(center.dx + (radius - (isMajor ? 12 : 7)) * math.cos(rad), center.dy + (radius - (isMajor ? 12 : 7)) * math.sin(rad));
      final p2 = Offset(center.dx + (radius - 2) * math.cos(rad), center.dy + (radius - 2) * math.sin(rad));
      canvas.drawLine(p1, p2, Paint()..color = isMajor ? const Color(0xFFD4AF37) : tickColor..strokeWidth = isMajor ? 2.2 : 1.1);
    }
  }

  @override
  bool shouldRepaint(covariant _QiblaDialPainter oldDelegate) => oldDelegate.ringColor != ringColor;
}

class _QiblaNeedlePainter extends CustomPainter {
  final bool active;
  _QiblaNeedlePainter({required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final northPath = Path()
      ..moveTo(cx, 16)
      ..lineTo(cx - 10, cy)
      ..lineTo(cx + 10, cy)
      ..close();
    canvas.drawPath(northPath, Paint()..color = active ? const Color(0xFF1E5641) : const Color(0xFFD4AF37));

    final southPath = Path()
      ..moveTo(cx, size.height - 16)
      ..lineTo(cx - 8, cy)
      ..lineTo(cx + 8, cy)
      ..close();
    canvas.drawPath(southPath, Paint()..color = Colors.grey.withOpacity(0.45));
  }

  @override
  bool shouldRepaint(covariant _QiblaNeedlePainter oldDelegate) => oldDelegate.active != active;
}
