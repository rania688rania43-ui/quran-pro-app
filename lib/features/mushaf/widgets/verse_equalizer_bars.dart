import 'dart:math' as math;
import 'package:flutter/material.dart';

class VerseEqualizerBars extends StatefulWidget {
  final bool isPlaying;
  final Color color;

  const VerseEqualizerBars({
    super.key,
    required this.isPlaying,
    required this.color,
  });

  @override
  State<VerseEqualizerBars> createState() => _VerseEqualizerBarsState();
}

class _VerseEqualizerBarsState extends State<VerseEqualizerBars> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
    if (widget.isPlaying) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant VerseEqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.isPlaying && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final t = _ctrl.value * 2 * math.pi;
        final h1 = widget.isPlaying ? 5.5 + 8.0 * ((math.sin(t) + 1) / 2) : 6.5;
        final h2 = widget.isPlaying ? 5.5 + 8.0 * ((math.sin(t + 2.1) + 1) / 2) : 11.0;
        final h3 = widget.isPlaying ? 5.5 + 8.0 * ((math.sin(t + 4.2) + 1) / 2) : 8.5;
        return SizedBox(
          width: 16,
          height: 16,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(width: 2.8, height: h1, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 2.8, height: h2, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 2.8, height: h3, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
            ],
          ),
        );
      },
    );
  }
}
