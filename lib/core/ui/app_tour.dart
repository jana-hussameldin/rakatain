import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/buttons.dart';
import 'package:rakatain/core/ui/screen.dart';

/// Marks a place the guided tour can point at. Several screens can mount the
/// same mark (Rafiq's button is on most pages); the tour takes the newest one
/// still on screen.
class TourAnchor extends StatefulWidget {
  const TourAnchor({required this.id, required this.child, super.key});

  final String id;
  final Widget child;

  static final _mounted = <String, List<_TourAnchorState>>{};

  static Rect? rectOf(String id) {
    for (final state in (_mounted[id] ?? const <_TourAnchorState>[]).reversed) {
      final box = state.context.findRenderObject();
      if (!state.mounted || box is! RenderBox || !box.hasSize || !box.attached) continue;
      final origin = box.localToGlobal(Offset.zero);
      final rect = origin & box.size;
      if (rect.width > 0 && rect.height > 0) return rect;
    }
    return null;
  }

  /// Scrolls the newest mark with [id] into view, for places further down a
  /// list than the screen shows.
  static Future<void> reveal(String id) async {
    for (final state in (_mounted[id] ?? const <_TourAnchorState>[]).reversed) {
      if (!state.mounted) continue;
      if (Scrollable.maybeOf(state.context) == null) return;
      await Scrollable.ensureVisible(state.context, duration: const Duration(milliseconds: 380), alignment: 0.1);
      return;
    }
  }

  @override
  State<TourAnchor> createState() => _TourAnchorState();
}

class _TourAnchorState extends State<TourAnchor> {
  @override
  void initState() {
    super.initState();
    (TourAnchor._mounted[widget.id] ??= []).add(this);
  }

  @override
  void dispose() {
    TourAnchor._mounted[widget.id]?.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One stop of the tour: what Rafiq says, and the mark it points at (none for
/// a word in the middle of the screen).
class TourStep {
  const TourStep(this.text, {this.anchor, this.before});

  final String text;
  final String? anchor;

  /// Run before this stop shows, such as opening the screen it explains.
  final Future<void> Function()? before;
}

/// The guided tour: the screen dims, the place being explained stays lit, and
/// Rafiq beside it says what it is. "تمام" moves on, "وقف الشرح" ends it.
class AppTour {
  static OverlayEntry? _entry;

  static bool get running => _entry != null;

  static void start(
    BuildContext context, {
    required List<TourStep> steps,
    required String next,
    required String last,
    required String stop,
    VoidCallback? onEnd,
  }) {
    if (_entry != null || steps.isEmpty) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry entry;
    void end() {
      entry.remove();
      _entry = null;
      onEnd?.call();
    }

    entry = OverlayEntry(
      builder: (_) => _TourOverlay(steps: steps, next: next, last: last, stop: stop, onEnd: end),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({
    required this.steps,
    required this.next,
    required this.last,
    required this.stop,
    required this.onEnd,
  });

  final List<TourStep> steps;
  final String next;
  final String last;
  final String stop;
  final VoidCallback onEnd;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 350))..forward();
  int _at = 0;

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  /// The next stop whose place is on screen; stops for places this screen
  /// does not have are passed over.
  int _seek(int from) {
    var i = from;
    while (i < widget.steps.length) {
      final anchor = widget.steps[i].anchor;
      if (anchor == null || TourAnchor.rectOf(anchor) != null) return i;
      i++;
    }
    return i;
  }

  Future<void> _close() async {
    await _fade.reverse();
    widget.onEnd();
  }

  bool _moving = false;

  Future<void> _next() async {
    if (_moving) return;
    _moving = true;
    try {
      var i = _at + 1;
      while (i < widget.steps.length) {
        final step = widget.steps[i];
        if (step.before case final before?) {
          await before();
          // Let the screen it opened lay out, so its places have a size.
          await Future<void>.delayed(const Duration(milliseconds: 650));
          if (!mounted) return;
        }
        if (step.anchor case final anchor?) {
          await TourAnchor.reveal(anchor);
          if (!mounted) return;
        }
        if (step.anchor == null || TourAnchor.rectOf(step.anchor!) != null) break;
        i++;
      }
      if (i >= widget.steps.length) {
        await _close();
      } else {
        setState(() => _at = i);
      }
    } finally {
      _moving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final step = widget.steps[_at];
    final target = step.anchor == null ? null : TourAnchor.rectOf(step.anchor!)?.inflate(5);
    final isLast = _seek(_at + 1) >= widget.steps.length;
    final below = target == null || target.center.dy < size.height * 0.5;
    // A tall place leaves no room under it; the word then sits at the bottom.
    final pinned = target != null && below && target.bottom > size.height * 0.62;
    final bubble = _Bubble(
      text: step.text,
      next: isLast ? widget.last : widget.next,
      stop: isLast ? null : widget.stop,
      onNext: () => unawaited(_next()),
      onStop: () => unawaited(_close()),
    );
    return FadeTransition(
      opacity: _fade,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: TweenAnimationBuilder<Rect?>(
                  tween: RectTween(end: target ?? Rect.fromCircle(center: size.center(Offset.zero), radius: 0)),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeInOutCubic,
                  builder: (_, rect, _) => CustomPaint(painter: _ScrimPainter(rect)),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeInOutCubic,
              left: 14.u,
              right: 14.u,
              top: target == null ? size.height * 0.32 : (below && !pinned ? target.bottom + 10.u : null),
              bottom: pinned ? 18.u : (target != null && !below ? size.height - target.top + 10.u : null),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: KeyedSubtree(key: ValueKey(_at), child: bubble),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final scrim = Path()..addRect(Offset.zero & size);
    final h = hole;
    if (h != null && h.width > 1) {
      scrim
        ..addRRect(RRect.fromRectAndRadius(h, const Radius.circular(16)))
        ..fillType = PathFillType.evenOdd;
    }
    canvas.drawPath(scrim, Paint()..color = const Color(0xC7060B14));
    if (h != null && h.width > 1) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(h, const Radius.circular(16)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFE9C46A),
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole;
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.next, required this.onNext, required this.onStop, this.stop});

  final String text;
  final String next;
  final String? stop;
  final VoidCallback onNext;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      const RafiqArt(size: 46),
      SizedBox(width: 6.u),
      Expanded(
        child: Container(
          padding: EdgeInsets.fromLTRB(12.u, 10.u, 12.u, 8.u),
          decoration: BoxDecoration(
            color: AppColors.nightSurface,
            borderRadius: BorderRadius.circular(16.u),
            border: Border.all(color: AppColors.nightLine),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TextStyle(fontSize: 11.u, height: 1.65, color: AppColors.nightInk),
              ),
              SizedBox(height: 8.u),
              Row(
                children: [
                  Expanded(child: AppButton(next, onTap: onNext)),
                  if (stop != null) ...[SizedBox(width: 6.u), AppButton(stop!, tone: ButtonTone.text, onTap: onStop)],
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
