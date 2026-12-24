import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/app_theme.dart';
import 'package:rakatain/core/theme/tone.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/app_icons.dart';
import 'package:rakatain/core/ui/feature_art.dart';
import 'package:rakatain/core/ui/motion.dart';

bool isNight(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

/// Card fill and body text that follow the light or dark theme.
Color surfaceOf(BuildContext context) => isNight(context) ? AppColors.nightSurface : context.tone.surface;
Color inkOf(BuildContext context) => isNight(context) ? AppColors.nightInk : context.tone.ink;

class Muted extends StatelessWidget {
  const Muted(this.text, {this.size = 9.4, this.center = false, super.key});

  final String text;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : null,
    style: TextStyle(
      fontSize: size.u,
      height: 1.45,
      color: isNight(context) ? AppColors.nightMuted : context.tone.muted,
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {this.size = 11, this.center = false, super.key});

  final String text;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : null,
    style: TextStyle(
      fontSize: size.u,
      height: 1.35,
      fontWeight: FontWeight.w600,
      color: isNight(context) ? AppColors.nightInk : context.tone.ink,
    ),
  );
}

class Body extends StatelessWidget {
  const Body(this.text, {this.size = 10.5, this.center = false, super.key});

  final String text;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : null,
    style: TextStyle(fontSize: size.u, height: 1.5),
  );
}

class AppCard extends StatelessWidget {
  const AppCard({required this.child, this.onTap, this.padding, super.key});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final night = isNight(context);
    final box = Container(
      width: double.infinity,
      padding: padding ?? EdgeInsets.symmetric(horizontal: 10.u, vertical: 9.u),
      decoration: BoxDecoration(
        color: night ? AppColors.nightSurface : context.tone.surface,
        borderRadius: BorderRadius.circular(12.u),
        // A green frame in the app's own pine, so a page of light cards never
        // reads flat, and a crisp lower edge. The edge is unblurred: the browser
        // renderer redraws every blur on every frame, which made scrolling heavy.
        border: Border.all(
          color: night ? context.tone.pineLight.withValues(alpha: 0.45) : context.tone.pine.withValues(alpha: 0.55),
          width: 1.2,
        ),
        boxShadow: night
            ? null
            : [BoxShadow(color: context.tone.ink.withValues(alpha: 0.05), offset: Offset(0, 1.5.u))],
      ),
      child: child,
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

class InfoCard extends StatelessWidget {
  const InfoCard({required this.child, this.color, super.key});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 7.u),
    decoration: BoxDecoration(color: color ?? context.tone.sand, borderRadius: BorderRadius.circular(12.u)),
    child: child,
  );
}

/// Single choice row with an animated selected state. A tap shows its result
/// at once, before whatever it saves has finished, and further taps wait for
/// that work, so a slow save never needs a second tap or undoes the first.
class OptionTile extends StatefulWidget {
  const OptionTile(
    this.label, {
    this.selected = false,
    this.onTap,
    this.sub,
    this.trailing,
    this.multi = false,
    this.quran = false,
    super.key,
  });

  final String label;
  final String? sub;

  /// The label is mushaf text and must be set in the Quran face.
  final bool quran;
  final bool selected;
  final bool multi;
  final FutureOr<void> Function()? onTap;
  final Widget? trailing;

  @override
  State<OptionTile> createState() => _OptionTileState();
}

class _OptionTileState extends State<OptionTile> {
  bool? _shown;
  bool _busy = false;
  Timer? _settle;

  @override
  void didUpdateWidget(OptionTile old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _shown = null;
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  Future<void> _tap() async {
    final onTap = widget.onTap;
    if (onTap == null || _busy) return;
    setState(() {
      _shown = widget.multi ? !widget.selected : true;
      _busy = true;
    });
    try {
      await onTap();
    } finally {
      if (mounted) {
        _busy = false;
        // The page normally confirms the new state; if it never does, the
        // tile goes back to what the page says.
        _settle?.cancel();
        _settle = Timer(const Duration(milliseconds: 1500), () {
          if (mounted && _shown != null) setState(() => _shown = null);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final night = isNight(context);
    final selected = _shown ?? widget.selected;
    final label = widget.label;
    final sub = widget.sub;
    final quran = widget.quran;
    final multi = widget.multi;
    final trailing = widget.trailing;
    return Pressable(
      onTap: widget.onTap == null ? null : _tap,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 7.u),
        decoration: BoxDecoration(
          color: selected ? context.tone.sage : (night ? AppColors.nightSurface : context.tone.surface),
          borderRadius: BorderRadius.circular(10.u),
          border: Border.all(
            color: selected ? context.tone.pineLight : (night ? AppColors.nightLine : context.tone.line),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    textDirection: quran ? TextDirection.rtl : null,
                    style: quran
                        ? TextStyle(
                            fontFamily: AppFonts.quran,
                            fontSize: 13.u,
                            height: 1.9,
                            color: selected ? context.tone.onSage : null,
                          )
                        : TextStyle(
                            fontSize: 10.5.u,
                            height: 1.35,
                            color: selected ? context.tone.onSage : null,
                            fontWeight: selected ? FontWeight.w600 : null,
                          ),
                  ),
                  if (sub != null) Muted(sub),
                ],
              ),
            ),
            SizedBox(width: 6.u),
            trailing ??
                Icon(
                  selected ? Ic.circleCheck : (multi ? Ic.square : Ic.circle),
                  size: 13.u,
                  color: selected ? context.tone.onSage : context.tone.muted,
                ),
          ],
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.label, {this.selected = false, this.icon, this.onTap, this.size = 9.2, super.key});

  final String label;
  final bool selected;
  final IconData? icon;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.tone.onSage : context.tone.sandText;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 3.u),
        decoration: BoxDecoration(
          color: selected ? context.tone.sage : context.tone.sand,
          borderRadius: BorderRadius.circular(15.u),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              if (icon != null)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(end: 3.u),
                    child: Icon(icon, size: size.u, color: fg),
                  ),
                ),
              TextSpan(text: label),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: size.u, color: fg, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
        ),
      ),
    );
  }
}

class Segmented extends StatelessWidget {
  const Segmented({required this.items, required this.selected, required this.onChanged, super.key});

  final List<String> items;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return HorizontalRail(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: EdgeInsetsDirectional.only(end: 4.u),
            child: Pill(items[i], selected: i == selected, onTap: () => onChanged(i)),
          ),
      ],
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {this.height = 6, super.key});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return AnimatedValue(
      value: value.clamp(0.0, 1.0),
      builder: (context, v) => ClipRRect(
        borderRadius: BorderRadius.circular(5.u),
        child: LinearProgressIndicator(
          value: v,
          minHeight: height.u,
          backgroundColor: context.tone.line,
          color: context.tone.pineLight,
        ),
      ),
    );
  }
}

class TileGrid extends StatelessWidget {
  const TileGrid({required this.children, this.columns = 2, this.spacing = 5, super.key});

  final List<Widget> children;
  final int columns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final gap = spacing.u;
    return Column(
      children: [
        for (var start = 0; start < children.length; start += columns)
          Padding(
            padding: EdgeInsets.only(top: start == 0 ? 0 : gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = start; i < start + columns; i++) ...[
                    if (i > start) SizedBox(width: gap),
                    Expanded(child: i < children.length ? children[i] : const SizedBox.shrink()),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class DotGrid extends StatelessWidget {
  const DotGrid({required this.total, required this.done, this.columns = 10, this.pending = const {}, super.key});

  final int total;
  final int done;
  final int columns;
  final Set<int> pending;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 3.u,
      crossAxisSpacing: 3.u,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: Motion.medium,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pending.contains(i)
                  ? context.tone.amberLight
                  : (i < done ? context.tone.pineLight : context.tone.line),
            ),
          ),
      ],
    );
  }
}

class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 3.5.u),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Muted(label, size: 10),
        SizedBox(width: 8.u),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 10.2.u, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {this.icon = Ic.sprout, super.key});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 16.u, horizontal: 10.u),
    child: Column(
      children: [
        FeatureArt(icon, size: 18),
        SizedBox(height: 8.u),
        Muted(text, size: 10, center: true),
      ],
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    // More air above than below, so the label reads with the section it opens.
    padding: EdgeInsets.only(top: 6.u, bottom: 5.u),
    child: Text(
      text,
      style: TextStyle(fontSize: 9.6.u, fontWeight: FontWeight.w600, color: context.tone.amber),
    ),
  );
}

class Bubble extends StatelessWidget {
  const Bubble(this.text, {this.mine = false, super.key});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 170.u),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 6.u),
          decoration: BoxDecoration(
            color: mine ? context.tone.pine : context.tone.surface,
            border: mine ? null : Border.all(color: context.tone.pine.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(13.u),
          ),
          child: Text(
            text,
            style: TextStyle(fontSize: 10.5.u, height: 1.45, color: mine ? Colors.white : context.tone.ink),
          ),
        ),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.letter, {this.size = 26, super.key});

  final String letter;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size.u,
    height: size.u,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: context.tone.sage, shape: BoxShape.circle),
    child: Text(
      letter,
      style: TextStyle(
        fontSize: (size * 0.42).u,
        color: context.tone.pine,
        fontWeight: FontWeight.w700,
        fontFamily: AppFonts.sans,
      ),
    ),
  );
}

/// A sideways row that answers every input: a finger or mouse drag, and a
/// plain mouse wheel, which turns into sideways travel here. The far edges
/// fade while more is hidden, so the row never looks finished when it is not.
class HorizontalRail extends StatefulWidget {
  const HorizontalRail({required this.children, this.padding, super.key});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  State<HorizontalRail> createState() => _HorizontalRailState();
}

class _HorizontalRailState extends State<HorizontalRail> {
  final _controller = ScrollController();
  bool _start = false;
  bool _end = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_measure);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted || !_controller.hasClients) return;
    final p = _controller.position;
    final start = p.pixels > p.minScrollExtent + 1;
    final end = p.pixels < p.maxScrollExtent - 1;
    if (start != _start || end != _end) {
      setState(() {
        _start = start;
        _end = end;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || !_controller.hasClients) return;
        final p = _controller.position;
        final delta = event.scrollDelta.dy.abs() > event.scrollDelta.dx.abs()
            ? event.scrollDelta.dy
            : event.scrollDelta.dx;
        _controller.jumpTo((p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent));
      },
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) {
          final edge = bounds.width <= 0 ? 0.0 : (16.u / bounds.width).clamp(0.0, 0.4);
          // Scroll position counts from the reading start, which is the right in Arabic.
          final rtl = Directionality.of(context) == TextDirection.rtl;
          final left = rtl ? _end : _start;
          final right = rtl ? _start : _end;
          return LinearGradient(
            colors: [
              left ? Colors.transparent : Colors.black,
              Colors.black,
              Colors.black,
              right ? Colors.transparent : Colors.black,
            ],
            stops: [0, edge, 1 - edge, 1],
          ).createShader(bounds);
        },
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: widget.children),
        ),
      ),
    );
  }
}
