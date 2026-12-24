import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

abstract final class Motion {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 260);
  static const slow = Duration(milliseconds: 460);
  static const enter = Curves.easeOutCubic;

  /// Fade-through halves for swapping one view for another: the old view is
  /// gone before the new one starts, so the two never show through each other.
  static const swapIn = Interval(0.45, 1, curve: Curves.easeOutCubic);
  static const swapOut = Interval(0.45, 1, curve: Curves.easeInCubic);
}

/// Fades and lifts content in once, staggered by [index] within a list. Runs on
/// the compositor without rebuilding [child], and is skipped entirely when the
/// system asks for reduced motion.
class Reveal extends StatefulWidget {
  const Reveal({required this.child, this.index = 0, super.key});

  final Widget child;
  final int index;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;

  /// How far the item sits inside the visible area, 0 at either edge and 1
  /// once it is fully in. Updated as the page scrolls, in both directions.
  final _inView = ValueNotifier<double>(1);

  /// Which edge the item is entering from: 1 below, -1 above.
  double _side = 1;
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    final delay = widget.index.clamp(0, 8) * 36;
    final total = Motion.medium.inMilliseconds + delay;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1, curve: Motion.enter),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    // The scrollable swaps its position object whenever its dependencies
    // change, so the listener follows it. Scroll offsets are measured after
    // the frame lays out: read inside the listener, the boxes still sit where
    // the previous offset put them and the last step of a scroll goes stale.
    // Following the scroll measured every item on every frame, which old
    // phones felt as a stutter; the entrance fade alone is kept.
    if (_followScroll) {
      _scrollable = Scrollable.maybeOf(context);
      final position = _scrollable?.position;
      if (position != _position) {
        _position?.removeListener(_afterLayout);
        _position = position;
        _position?.addListener(_afterLayout);
        _afterLayout();
      }
    }
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (_reduced) {
      _controller.value = 1;
      _inView.value = 1;
      return;
    }
    _controller.forward();
  }

  /// Items ease in as they cross either edge of the viewport, so content
  /// rises into place scrolling down and settles back in scrolling up,
  /// everywhere a page scrolls. Anything fully on screen stays untouched.
  void _measure() {
    if (!mounted || _reduced) return;
    final box = context.findRenderObject();
    final viewport = _scrollable?.context.findRenderObject();
    if (box is! RenderBox || viewport is! RenderBox || !box.attached || !viewport.attached) return;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final bottom = top + box.size.height;
    final height = viewport.size.height;
    // A box with no height yet (still loading) counts as shown.
    if (box.size.height < 2) {
      _inView.value = 1;
      return;
    }
    final visible = (bottom.clamp(0.0, height) - top.clamp(0.0, height)) / box.size.height.clamp(1.0, height);
    _side = top < 0 ? -1 : 1;
    // Coarse steps keep scrolling from rebuilding items over sub-pixel changes.
    _inView.value = (visible.clamp(0.0, 1.0) * 20).round() / 20;
  }

  @override
  void dispose() {
    _position?.removeListener(_afterLayout);
    _inView.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool _measureQueued = false;

  static const _followScroll = false;

  /// Content that loads later changes size without any scrolling, so every
  /// layout of the child queues a fresh measurement.
  void _afterLayout() {
    if (!_followScroll || _measureQueued || !mounted) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      _measure();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_fade, _inView]),
      // The child keeps its own recorded picture, so fading and shifting it
      // while the page scrolls only recomposites instead of repainting it.
      child: _LayoutWatch(
        onLayout: _afterLayout,
        child: RepaintBoundary(child: widget.child),
      ),
      builder: (context, child) {
        final enter = _fade.value;
        final view = Curves.easeOut.transform(_inView.value);
        final shift = (1 - enter) * 14 + (1 - view) * 22 * _side;
        // Fading needs an offscreen pass, so it only runs while the item first
        // arrives; at full opacity it paints straight through, and following
        // the scroll is a plain slide.
        return Opacity(
          opacity: enter,
          child: Transform.translate(offset: Offset(0, shift), child: child),
        );
      },
    );
  }
}

/// Press feedback shared by every tappable surface: the surface sinks and
/// tilts toward the finger in perspective, like a real card under a thumb.
class Pressable extends StatefulWidget {
  const Pressable({required this.child, this.onTap, this.semanticLabel, super.key});

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  /// A mouse click is over in a few milliseconds; the pressed look is held at
  /// least this long so every press is seen.
  static const _minimumPress = Duration(milliseconds: 130);

  bool _down = false;
  bool _hover = false;
  Offset _tilt = Offset.zero;
  final _held = Stopwatch();

  void _release() {
    _held.stop();
    final left = _minimumPress - _held.elapsed;
    if (left <= Duration.zero) return _press(null);
    Future.delayed(left, () {
      if (mounted && !_held.isRunning) _press(null);
    });
  }

  void _press(Offset? local) {
    if (widget.onTap == null) return;
    if (local != null) {
      _held
        ..reset()
        ..start();
    }
    final size = context.size;
    var tilt = Offset.zero;
    if (local != null && size != null && size.width > 0 && size.height > 0) {
      // -1..1 from the centre; wide surfaces tilt less so text stays steady.
      final dx = (local.dx / size.width - 0.5) * 2;
      final dy = (local.dy / size.height - 0.5) * 2;
      final reach = (120 / size.width).clamp(0.25, 1.0);
      tilt = Offset(dx * reach, dy * reach);
    }
    setState(() {
      _down = local != null;
      _tilt = tilt;
    });
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: widget.onTap != null,
      enabled: widget.onTap != null,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (d) => _press(d.localPosition),
          onTapUp: (_) => _release(),
          onTapCancel: _release,
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(end: _down && !still ? _tilt : Offset.zero),
            duration: _down ? Motion.fast : Motion.medium,
            curve: _down ? Curves.easeOut : Curves.easeOutBack,
            child: widget.child,
            builder: (context, tilt, child) {
              final active = widget.onTap != null;
              final depth = _down ? 0.96 : 1.0;
              return AnimatedScale(
                scale: depth,
                duration: Motion.fast,
                curve: Curves.easeOut,
                child: AnimatedOpacity(
                  duration: Motion.fast,
                  opacity: !active ? 1 : (_down ? 0.78 : (_hover ? 0.92 : 1)),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0015)
                      ..rotateX(tilt.dy * 0.07)
                      ..rotateY(-tilt.dx * 0.07),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Progress value that animates whenever the data behind it changes.
class AnimatedValue extends StatelessWidget {
  const AnimatedValue({required this.value, required this.builder, super.key});

  final double value;
  final Widget Function(BuildContext context, double value) builder;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: Motion.slow,
      curve: Motion.enter,
      builder: (context, v, _) => builder(context, v),
    );
  }
}

/// Reports each time its child is laid out or painted somewhere new.
class _LayoutWatch extends SingleChildRenderObjectWidget {
  const _LayoutWatch({required this.onLayout, super.child});

  final VoidCallback onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLayoutWatch(onLayout);

  @override
  void updateRenderObject(BuildContext context, _RenderLayoutWatch renderObject) => renderObject.onLayout = onLayout;
}

class _RenderLayoutWatch extends RenderProxyBox {
  _RenderLayoutWatch(this.onLayout);

  VoidCallback onLayout;
  Offset? _lastOffset;

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }

  /// Content above may grow and push this one down without relaying it out;
  /// a new paint position catches that.
  @override
  void paint(PaintingContext context, Offset offset) {
    if (offset != _lastOffset) {
      _lastOffset = offset;
      onLayout();
    }
    super.paint(context, offset);
  }
}
