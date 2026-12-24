import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/ui_scale.dart';

/// The badge that introduces a feature: a gold line icon struck on a deep
/// green medallion, rimmed in burnished gold the way illuminated mushafs frame
/// their ornaments. Controls keep plain icons; only feature entries use this.
class FeatureArt extends StatelessWidget {
  const FeatureArt(this.icon, {this.size = 15, this.color, this.breathe = false, super.key});

  final IconData icon;

  /// The line-icon size this replaces; the disc is twice that, the glyph a bit smaller.
  final double size;

  /// Overrides the gold of the glyph.
  final Color? color;
  final bool breathe;

  static const _rim = SweepGradient(
    colors: [Color(0xFFF3E1B4), Color(0xFFB08A4E), Color(0xFFE8CF98), Color(0xFF9C7640), Color(0xFFF3E1B4)],
  );
  static const _gold = Color(0xFFE3C384);

  @override
  Widget build(BuildContext context) {
    final disc = size.u * 2;
    final rim = (size.u * 0.11).clamp(1.2, 3.0);
    final glyph = Icon(icon, size: size.u * 0.9, color: color ?? _gold);
    final badge = Container(
      width: disc,
      height: disc,
      padding: EdgeInsets.all(rim),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: _rim,
        boxShadow: [BoxShadow(color: const Color(0xFF173D35).withValues(alpha: 0.18), offset: Offset(0, size.u * 0.1))],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            center: Alignment(-0.35, -0.45),
            radius: 1.0,
            colors: [Color(0xFF2E6C5E), Color(0xFF1D4A40), Color(0xFF143730)],
            stops: [0, 0.6, 1],
          ),
          border: Border.all(color: const Color(0x55E8CF98), width: 0.6),
        ),
        child: Center(child: glyph),
      ),
    );
    return breathe ? Breathing(depth: 0.025, child: badge) : badge;
  }
}

/// Takes one slow breath when it appears, then holds still so the screen can
/// go idle. Stays still when the system asks for reduced motion.
class Breathing extends StatefulWidget {
  const Breathing({required this.child, this.depth = 0.04, super.key});

  final Widget child;
  final double depth;

  @override
  State<Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<Breathing> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    _breath.forward().then((_) {
      if (mounted) _breath.reverse();
    });
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ScaleTransition(
        scale: Tween(
          begin: 1.0,
          end: 1 + widget.depth,
        ).animate(CurvedAnimation(parent: _breath, curve: Curves.easeInOut)),
        child: widget.child,
      ),
    );
  }
}

/// A faint lattice of eight-pointed stars, the khatam of Islamic geometry,
/// laid under a surface as texture. Drawn once and cached by the raster cache.
class StarLattice extends StatelessWidget {
  const StarLattice({required this.color, this.cell = 34, super.key});

  final Color color;
  final double cell;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _StarLatticePainter(color, cell.u), size: Size.infinite),
    ),
  );
}

class _StarLatticePainter extends CustomPainter {
  _StarLatticePainter(this.color, this.cell);

  final Color color;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final r = cell * 0.32;
    final square = Path()..addRect(Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 2));
    final star = Path()
      ..addPath(square, Offset.zero)
      ..addPath(square.transform((Matrix4.identity()..rotateZ(0.7853981634)).storage), Offset.zero);
    for (var y = 0.0; y < size.height + cell; y += cell) {
      final shift = ((y / cell).round().isOdd) ? cell / 2 : 0.0;
      for (var x = -cell; x < size.width + cell; x += cell) {
        canvas.drawPath(star.shift(Offset(x + shift, y)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StarLatticePainter old) => old.color != color || old.cell != cell;
}
