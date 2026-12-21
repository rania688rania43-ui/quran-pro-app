import 'dart:math' as math;
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/localization/app_lang.dart';

class DoaDzikirPage extends StatefulWidget {
  final bool embedded;
  const DoaDzikirPage({super.key, this.embedded = false});

  @override
  State<DoaDzikirPage> createState() => _DoaDzikirPageState();
}

class _DoaDzikirPageState extends State<DoaDzikirPage> {
  String _cityName = 'Jakarta Selatan, Indonesia';
  double _qiblaAngle = 295.15;
  double _distanceKm = 7920;
  bool _wasAligned = false;

  static const Color _darkGreen = Color(0xFF1E5641);
  static const Color _goldTarget = Color(0xFFD4AF37);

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

  String _cardinalLabel(double deg) {
    final d = (deg % 360 + 360) % 360;
    if (d >= 337.5 || d < 22.5) return 'N';
    if (d < 67.5) return 'NE';
    if (d < 112.5) return 'E';
    if (d < 157.5) return 'SE';
    if (d < 202.5) return 'S';
    if (d < 247.5) return 'SW';
    if (d < 292.5) return 'W';
    return 'NW';
  }

  Widget _buildQiblaBody(Color primary, bool isDark) {
    return StreamBuilder<CompassEvent>(
      stream: FlutterCompass.events,
      builder: (_, snapshot) {
        final heading = snapshot.data?.heading;
        final accuracy = snapshot.data?.accuracy;
        final needsCal = heading == null || (accuracy != null && accuracy < 15);
        final currentHeading = heading ?? 0;
        final normalizedHeading = (currentHeading % 360 + 360) % 360;
        final diff = ((_qiblaAngle - currentHeading + 540) % 360) - 180;
        final isAligned = heading != null && diff.abs() <= 4;

        if (isAligned && !_wasAligned) {
          HapticFeedback.lightImpact();
        }
        _wasAligned = isAligned;
        final angleRad = (_qiblaAngle - currentHeading) * (math.pi / 180);
        final bannerBg = isDark ? const Color(0xFF1C1C1C) : primary;
        final compassSage = isDark ? const Color(0xFF7D9473) : primary;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(children: [
            Container(
              width: double.infinity,
              height: 122,
              decoration: BoxDecoration(
                color: bannerBg,
                borderRadius: BorderRadius.circular(16),
                border: isDark ? Border.all(color: Colors.white12, width: 1) : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                      child: Row(children: [
                        const Icon(Icons.explore_outlined, color: Colors.white, size: 30),
                        const SizedBox(width: 12),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(AppLang.t('qibla_header'), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                            const SizedBox(height: 2),
                            Text(_cityName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16.5)),
                            const SizedBox(height: 2),
                            Text('Ka\'bah ${_qiblaAngle.toStringAsFixed(1)}° (${_cardinalLabel(_qiblaAngle)})', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                          ],
                        )),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (needsCal)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: compassSage.withOpacity(0.14), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(Icons.all_inclusive_rounded, color: compassSage, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Move your phone in a figure-8 (∞) motion to calibrate compass.', style: TextStyle(fontSize: 11.5))),
                ]),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: isAligned ? compassSage : compassSage.withOpacity(0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isAligned ? '✓ Ka\'bah Aligned' : '${AppLang.t('qibla_angle')}: ${diff.abs().toStringAsFixed(0)}°',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isAligned ? Colors.white : (isDark ? Colors.white : primary)),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: 245,
              height: 245,
              child: Stack(alignment: Alignment.center, children: [
                CustomPaint(
                  size: const Size(236, 236),
                  painter: _QiblaDialPainter(
                    ringColor: isAligned ? compassSage : compassSage.withOpacity(0.45),
                    tickColor: isDark ? Colors.white38 : Colors.black26,
                    majorColor: compassSage,
                  ),
                ),
                Positioned(
                  top: 2,
                  child: Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _goldTarget,
                      border: Border.all(color: Colors.white, width: 2.2),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: angleRad,
                  child: SizedBox(
                    width: 206,
                    height: 206,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned(
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: compassSage,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isAligned ? _goldTarget : Colors.white, width: 1.8),
                          ),
                          child: const Icon(Icons.mosque_rounded, color: Colors.white, size: 17),
                        ),
                      ),
                      CustomPaint(
                        size: const Size(42, 140),
                        painter: _QiblaNeedlePainter(active: isAligned, brandColor: compassSage),
                      ),
                    ]),
                  ),
                ),
                Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: compassSage,
                    border: Border.all(color: Colors.white, width: 2.5),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            Row(children: [
              _MetricTile(label: AppLang.t('qibla_angle'), value: '${_qiblaAngle.toStringAsFixed(1)}°', sub: _cardinalLabel(_qiblaAngle), primary: primary),
              const SizedBox(width: 8),
              _MetricTile(label: AppLang.t('device_heading'), value: heading == null ? '--' : '${normalizedHeading.toStringAsFixed(0)}°', sub: heading == null ? 'Sensor' : _cardinalLabel(normalizedHeading), primary: primary),
              const SizedBox(width: 8),
              _MetricTile(label: AppLang.t('kaaba_dist'), value: '${_distanceKm.toStringAsFixed(0)} km', sub: 'Makkah', primary: primary),
            ]),
            const SizedBox(height: 10),
            Text(AppLang.t('qibla_tip'), textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Colors.grey[600])),
          ]),
        );
      },
    );
  }
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (widget.embedded) {
      return _buildQiblaBody(primary, isDark);
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        backgroundColor: _darkGreen,
        foregroundColor: Colors.white,
        title: Text(AppLang.t('tab_qibla'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      body: SafeArea(child: _buildQiblaBody(primary, isDark)),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color primary;
  const _MetricTile({required this.label, required this.value, required this.sub, required this.primary});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(color: primary.withOpacity(0.07), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: primary)),
          Text(sub, style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
        ]),
      ),
    );
  }
}

class _QiblaDialPainter extends CustomPainter {
  final Color ringColor;
  final Color tickColor;
  final Color majorColor;
  _QiblaDialPainter({required this.ringColor, required this.tickColor, required this.majorColor});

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
      canvas.drawLine(p1, p2, Paint()..color = isMajor ? majorColor : tickColor..strokeWidth = isMajor ? 2.2 : 1.1);
    }
  }

  @override
  bool shouldRepaint(covariant _QiblaDialPainter oldDelegate) =>
      oldDelegate.ringColor != ringColor || oldDelegate.majorColor != majorColor;
}

class _QiblaNeedlePainter extends CustomPainter {
  final bool active;
  final Color brandColor;
  _QiblaNeedlePainter({required this.active, required this.brandColor});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final northPath = Path()
      ..moveTo(cx, 16)
      ..lineTo(cx - 10, cy)
      ..lineTo(cx + 10, cy)
      ..close();
    canvas.drawPath(northPath, Paint()..color = active ? brandColor : brandColor.withOpacity(0.85));

    final southPath = Path()
      ..moveTo(cx, size.height - 16)
      ..lineTo(cx - 8, cy)
      ..lineTo(cx + 8, cy)
      ..close();
    canvas.drawPath(southPath, Paint()..color = Colors.grey.withOpacity(0.45));
  }

  @override
  bool shouldRepaint(covariant _QiblaNeedlePainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.brandColor != brandColor;
}

class _QiblaPatternPainter extends CustomPainter {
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
  bool shouldRepaint(covariant _QiblaPatternPainter oldDelegate) => false;
}
