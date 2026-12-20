import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/theme/ui_scale.dart';

/// The time left to the next prayer, counting down every second, inside a
/// ring that fills as the prayer draws near. It works out the next prayer
/// itself each second, so it moves on at the adhan without the screen
/// rebuilding it.
class PrayerCountdown extends StatefulWidget {
  const PrayerCountdown({required this.schedule, required this.nameOf, this.size = 118, super.key});

  final PrayerSchedule schedule;
  final String Function(Prayer prayer) nameOf;
  final double size;

  @override
  State<PrayerCountdown> createState() => _PrayerCountdownState();
}

class _PrayerCountdownState extends State<PrayerCountdown> {
  late Timer _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  /// The prayer time before [now]: today's last one that has passed, or
  /// yesterday's isha after midnight.
  DateTime _previous(DateTime now) {
    final today = widget.schedule.day(now);
    DateTime? last;
    for (final p in Prayer.values) {
      final at = today.timeOf(p);
      if (!at.isAfter(now)) last = at;
    }
    return last ?? widget.schedule.day(now.subtract(const Duration(days: 1))).timeOf(Prayer.isha);
  }

  @override
  Widget build(BuildContext context) {
    final next = widget.schedule.next(_now);
    final left = next.at.difference(_now);
    final span = next.at.difference(_previous(_now)).inSeconds;
    final passed = span <= 0 ? 0.0 : (1 - left.inSeconds / span).clamp(0.0, 1.0);
    final h = left.inHours;
    final m = left.inMinutes % 60;
    final s = left.inSeconds % 60;
    String two(int n) => toArabicDigits(n.toString().padLeft(2, '0'));
    final size = widget.size.u;
    return Semantics(
      label: '${widget.nameOf(next.prayer)} ${toArabicDigits(h)}:${two(m)}',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _Ring(passed),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.nameOf(next.prayer),
                  style: TextStyle(fontSize: 10.u, color: const Color(0xDDFFFFFF)),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '${two(h)}:${two(m)}:${two(s)}',
                    style: TextStyle(
                      fontSize: 17.u,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.passed);

  final double passed;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.06;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    canvas.drawArc(
      arc,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = const Color(0x33FFFFFF),
    );
    canvas.drawArc(
      arc,
      -math.pi / 2,
      2 * math.pi * passed,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFF6E7CC),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.passed != passed;
}
