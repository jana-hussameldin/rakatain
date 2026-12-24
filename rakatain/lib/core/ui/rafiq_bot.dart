import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/app_colors.dart';

/// What Rafiq is doing, shown on his face.
enum RafiqMood { idle, greeting, listening, thinking, talking }

/// Rafiq, drawn in the app's own palette: an ivory head with a pine visor,
/// mint eyes, a gold crescent on the antenna and the eight-pointed star on his
/// chest. He blinks now and then when idle and only animates continuously
/// while he is listening, thinking or talking, so a still screen stays still.
class RafiqBot extends StatefulWidget {
  const RafiqBot({this.size = 46, this.mood = RafiqMood.idle, this.kid, super.key});

  /// Rafiq as children meet him: a body in this colour, rosy cheeks, round
  /// eyes and a gentle bounce that never stops. Null for the grown-up Rafiq.
  final Color? kid;

  /// Width and height in logical pixels.
  final double size;
  final RafiqMood mood;

  @override
  State<RafiqBot> createState() => _RafiqBotState();
}

class _RafiqBotState extends State<RafiqBot> with TickerProviderStateMixin {
  static const _blinkEvery = Duration(milliseconds: 4200);

  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final AnimationController _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Timer? _blinker;

  @override
  void initState() {
    super.initState();
    _blinker = Timer.periodic(_blinkEvery, (_) {
      if (mounted && widget.mood != RafiqMood.thinking) _blink.forward(from: 0);
    });
    _apply(null);
  }

  @override
  void didUpdateWidget(RafiqBot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _apply(old.mood);
  }

  void _apply(RafiqMood? previous) {
    final mood = widget.mood;
    if (mood == RafiqMood.greeting && previous != RafiqMood.greeting) _wave.forward(from: 0);
    final moving =
        widget.kid != null || mood == RafiqMood.listening || mood == RafiqMood.thinking || mood == RafiqMood.talking;
    if (moving && !_loop.isAnimating) {
      _loop.repeat();
    } else if (!moving && _loop.isAnimating) {
      _loop.animateTo(1, duration: const Duration(milliseconds: 200)).whenComplete(() => _loop.value = 0);
    }
  }

  @override
  void dispose() {
    _blinker?.cancel();
    _loop.dispose();
    _blink.dispose();
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_loop, _blink, _wave]),
          builder: (context, _) {
            final t = _loop.value * 2 * math.pi;
            final mood = widget.mood;
            final blink = _blink.isAnimating ? math.sin(_blink.value * math.pi) : 0.0;
            return CustomPaint(
              painter: _RafiqPainter(
                night: night,
                kid: widget.kid,
                bob: widget.kid != null
                    ? math.sin(t) * 2.2
                    : (mood == RafiqMood.idle || mood == RafiqMood.greeting ? 0 : math.sin(t) * 1.4),
                look: mood == RafiqMood.thinking ? math.sin(t) : 0,
                blink: blink,
                talk: mood == RafiqMood.talking ? (math.sin(t * 3) + 1) / 2 : 0,
                listen: mood == RafiqMood.listening ? 0.6 + 0.4 * math.sin(t * 2) : 0,
                wave: _wave.isAnimating ? math.sin(_wave.value * math.pi * 3).abs() * (1 - _wave.value * 0.3) : 0,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RafiqPainter extends CustomPainter {
  _RafiqPainter({
    required this.night,
    required this.kid,
    required this.bob,
    required this.look,
    required this.blink,
    required this.talk,
    required this.listen,
    required this.wave,
  });

  final bool night;
  final Color? kid;
  final double bob;
  final double look;
  final double blink;
  final double talk;
  final double listen;
  final double wave;

  static const _visor = Color(0xFF173D36);
  static const _mint = Color(0xFF8FE0C6);
  static const _limb = Color(0xFFECE5D9);

  RRect _box(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // The drawing is laid out on a 100 by 100 grid.
    canvas.scale(size.width / 100, size.height / 100);

    final ivory = night ? AppColors.nightInk : AppColors.card;
    final fill = Paint()..isAntiAlias = true;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 95), width: 40, height: 6),
      fill..color = AppColors.pine.withValues(alpha: night ? 0.35 : 0.14),
    );
    canvas.translate(0, bob);

    // Arms: the left rests, the right waves from the shoulder.
    line
      ..color = _limb
      ..strokeWidth = 5;
    canvas.drawLine(const Offset(34, 73), const Offset(28, 84), line);
    canvas.drawCircle(const Offset(28, 85.5), 3.2, fill..color = ivory);
    canvas.save();
    canvas.translate(66, 72);
    canvas.rotate(-0.5 - wave * 1.6);
    canvas.drawLine(Offset.zero, const Offset(0, 12), line);
    canvas.drawCircle(const Offset(0, 13.5), 3.2, fill..color = ivory);
    canvas.restore();

    // Body with the eight-pointed star.
    final body = _box(33, 64, 34, 27, 11);
    canvas.drawRRect(body, fill..color = kid ?? AppColors.pine);
    canvas.drawRRect(
      body,
      line
        ..color = _visor
        ..strokeWidth = 1,
    );
    for (var k = 0; k < 2; k++) {
      canvas.save();
      canvas.translate(50, 77.5);
      canvas.rotate(k * math.pi / 4);
      canvas.drawRect(const Rect.fromLTWH(-3.64, -3.64, 7.28, 7.28), fill..color = AppColors.goldLight);
      canvas.restore();
    }
    canvas.drawCircle(const Offset(50, 77.5), 2.1, fill..color = kid ?? AppColors.pine);
    canvas.drawRRect(_box(45, 59, 10, 7, 3), fill..color = _limb);

    // Antenna with a crescent that glows while he listens or speaks.
    canvas.drawLine(
      const Offset(50, 20),
      const Offset(50, 11),
      line
        ..color = AppColors.gold
        ..strokeWidth = 2,
    );
    final glow = 0.35 + 0.65 * math.max(listen, talk * 0.5);
    canvas.drawCircle(const Offset(50, 8.5), 5.5, fill..color = AppColors.goldLight.withValues(alpha: 0.25 * glow));
    final crescent = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: const Offset(50, 8), radius: 4)),
      Path()..addOval(Rect.fromCircle(center: const Offset(51.8, 6.9), radius: 3.3)),
    );
    canvas.drawPath(crescent, fill..color = AppColors.goldLight);

    // Ears warm to gold while he listens.
    for (final x in const [17.0, 77.0]) {
      canvas.drawRRect(_box(x, 34, 6, 14, 3), fill..color = Color.lerp(AppColors.goldLight, AppColors.gold, listen)!);
    }

    // Head and visor.
    final head = _box(21, 19, 58, 42, 17);
    canvas.drawRRect(head, fill..color = ivory);
    canvas.drawRRect(
      head,
      line
        ..color = AppColors.goldLight
        ..strokeWidth = 1.4,
    );
    canvas.drawRRect(_box(28, 27, 44, 26, 12), fill..color = _visor);

    final eyeHeight = (kid == null ? 9 : 10.5) * (1 - blink) * (1 + 0.15 * listen) + 0.8;
    final eyeWidth = kid == null ? 7.2 : 9.0;
    final shift = look * 4.5;
    for (final x in const [40.0, 60.0]) {
      canvas.drawRRect(
        _box(
          x - eyeWidth / 2 + shift,
          40 - eyeHeight / 2 - 1,
          eyeWidth,
          eyeHeight,
          math.min(eyeWidth / 2, eyeHeight / 2),
        ),
        fill..color = kid == null ? _mint : Colors.white,
      );
      if (kid != null && blink < 0.5) {
        canvas.drawCircle(Offset(x + shift + 1.2, 38.2), 1.6, fill..color = const Color(0xFF173D36));
      }
    }
    if (kid != null) {
      for (final x in const [31.5, 68.5]) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 49), width: 7, height: 4.2),
          fill..color = const Color(0xFFFF9BB3).withValues(alpha: 0.85),
        );
      }
    }
    final mouth = 6 + 6 * talk;
    canvas.drawRRect(
      _box(50 - mouth / 2, 48.5 - talk * 1.2, mouth, 1.8 + talk * 2.6, 1.2),
      fill..color = _mint.withValues(alpha: 0.85),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RafiqPainter old) =>
      old.night != night ||
      old.kid != kid ||
      old.bob != bob ||
      old.look != look ||
      old.blink != blink ||
      old.talk != talk ||
      old.listen != listen ||
      old.wave != wave;
}
