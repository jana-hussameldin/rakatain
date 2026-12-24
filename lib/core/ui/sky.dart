import 'package:rakatain/core/ui/ui.dart';

/// Calm sky backdrops for the parts of the day, painted offline and bundled.
abstract final class Sky {
  static const dawn = 'assets/sky/dawn.jpg';
  static const morning = 'assets/sky/morning.jpg';
  static const noon = 'assets/sky/noon.jpg';
  static const evening = 'assets/sky/evening.jpg';
  static const night = 'assets/sky/night.jpg';

  static const all = [dawn, morning, noon, evening, night];

  /// The average colour of each picture, painted underneath while it decodes
  /// so a tile never flashes empty.
  static const _base = {
    dawn: Color(0xFF8A7A78),
    morning: Color(0xFFB4CCDC),
    noon: Color(0xFF9CC2E0),
    evening: Color(0xFF8E5E66),
    night: Color(0xFF16233A),
  };

  /// Decodes every sky ahead of time, once, as the app starts.
  static Future<void> warmUp(BuildContext context) =>
      Future.wait([for (final path in all) precacheImage(AssetImage(path), context)]);
}

/// A sky photograph with a soft shade along the bottom so white text on it
/// stays readable. [drift] slowly pans the picture for a sense of depth.
class SkyBackdrop extends StatefulWidget {
  const SkyBackdrop({required this.image, required this.child, this.radius = 12, this.drift = false, super.key});

  final String image;
  final Widget child;
  final double radius;
  final bool drift;

  @override
  State<SkyBackdrop> createState() => _SkyBackdropState();
}

class _SkyBackdropState extends State<SkyBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // One slow push-in when the sky appears; a looping drift kept the whole
    // screen repainting for as long as it was open.
    if (_started || !widget.drift || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    _drift.forward();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius.u),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, child) => Transform.scale(
                  scale: 1.06 + 0.04 * Curves.easeInOut.transform(_drift.value),
                  alignment: Alignment(-0.3 + 0.6 * _drift.value, 0),
                  child: child,
                ),
                child: ColoredBox(
                  color: Sky._base[widget.image] ?? const Color(0xFF3A4A48),
                  child: Image.asset(
                    widget.image,
                    // Decoded near display size; the full photo cost memory and
                    // a full-size draw on every frame.
                    cacheWidth: 900,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    gaplessPlayback: true,
                    frameBuilder: (context, child, frame, sync) => sync
                        ? child
                        : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.medium, child: child),
                  ),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x14000000), Color(0x8C0E1418)],
                  stops: [0, 0.45, 1],
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// Text style for words set on a sky.
TextStyle onSky(double size, {FontWeight weight = FontWeight.w500, double alpha = 1}) => TextStyle(
  fontSize: size.u,
  fontWeight: weight,
  height: 1.4,
  color: Colors.white.withValues(alpha: alpha),
  shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
);
