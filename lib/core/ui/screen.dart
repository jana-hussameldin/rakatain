import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/app_theme.dart';
import 'package:rakatain/core/theme/tone.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/app_tour.dart';
import 'package:rakatain/core/ui/app_icons.dart';
import 'package:rakatain/core/ui/buttons.dart';
import 'package:rakatain/core/ui/cards.dart';
import 'package:rakatain/core/ui/feature_art.dart';
import 'package:rakatain/core/ui/motion.dart';
import 'package:rakatain/core/ui/rafiq_bot.dart';
import 'package:rakatain/core/ui/verse_loader.dart';
import 'package:rakatain/l10n/l10n.dart';

/// Screens a reader starts from: the five tabs, the first-run screens and the
/// children's side. Every other screen always has a way back.
const _startPaths = {
  '/home',
  '/quran',
  '/habit',
  '/worship',
  '/more',
  '/welcome',
  '/audience',
  '/intake',
  '/who',
  '/permissions',
};
const _startPrefixes = ['/signup', '/reset-password', '/kid', '/child', '/parents'];

String? _pathOf(BuildContext context) {
  try {
    return GoRouterState.of(context).uri.path;
  } on Object {
    return null;
  }
}

/// True for a screen opened with nothing under it (from a notification, a
/// widget or a shared link) that is not itself a starting screen: its back
/// arrow, and the phone's back gesture, lead home instead of out of the app.
bool backLeadsHome(BuildContext context) {
  if (context.canPop()) return false;
  final path = _pathOf(context);
  if (path == null || _startPaths.contains(path)) return false;
  return !_startPrefixes.any(path.startsWith);
}

/// Goes back, or home when there is nothing to go back to.
void goBack(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/home');
  }
}

class TopBar extends StatelessWidget {
  const TopBar({this.title, this.leading, this.trailing, this.onBack, this.back = true, this.titleColor, super.key});

  final String? title;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onBack;
  final bool back;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final color = titleColor ?? (isNight(context) ? AppColors.nightInk : context.tone.ink);
    final canPop = back && (onBack != null || context.canPop() || backLeadsHome(context));
    return SizedBox(
      height: 28.u,
      child: Row(
        children: [
          SizedBox(
            width: 24.u,
            child:
                leading ??
                (canPop
                    ? BarIcon(
                        Ic.chevronRight,
                        color: color,
                        label: MaterialLocalizations.of(context).backButtonTooltip,
                        onTap: onBack ?? () => goBack(context),
                      )
                    : null),
          ),
          Expanded(
            child: Text(
              title ?? '',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5.u, fontWeight: FontWeight.w700, color: color),
            ),
          ),
          SizedBox(
            width: 24.u,
            child: Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
          ),
        ],
      ),
    );
  }
}

class BarIcon extends StatelessWidget {
  const BarIcon(this.icon, {this.onTap, this.color, this.label, super.key});

  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;
  final String? label;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    child: Padding(
      padding: EdgeInsets.all(3.u),
      child: Icon(icon, size: 15.u, color: color ?? (isNight(context) ? AppColors.nightInk : context.tone.ink)),
    ),
  );
}

/// Page frame shared by the adult screens: top bar, scrolling body, a pinned
/// footer, and the floating companion button.
class AppScreen extends StatelessWidget {
  const AppScreen({
    required this.children,
    this.title,
    this.trailing,
    this.leading,
    this.footer,
    this.onBack,
    this.back = true,
    this.night = false,
    this.gap = 8,
    this.showBar = true,
    this.rafiq = true,
    this.scroll = true,
    this.padding,
    super.key,
  });

  final String? title;
  final Widget? trailing;
  final Widget? leading;
  final List<Widget> children;
  final Widget? footer;
  final VoidCallback? onBack;
  final bool back;
  final bool night;
  final double gap;
  final bool showBar;
  final bool rafiq;
  final bool scroll;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    // Only fixed pages lay their children out in a column; scrolling pages
    // build them lazily below.
    final body = Padding(
      padding: padding ?? EdgeInsets.symmetric(horizontal: 11.u),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: scroll ? MainAxisSize.min : MainAxisSize.max,
        children: [
          for (var i = 0; i < children.length; i++)
            // Flex children must stay direct children of the column.
            if (children[i] is Flexible || children[i] is Spacer)
              children[i]
            else
              GapAbove(
                gap: gapBefore(children, i, gap.u),
                child: Reveal(index: i, child: children[i]),
              ),
        ],
      ),
    );
    final content = Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showBar)
                  Padding(
                    padding: EdgeInsets.fromLTRB(11.u, 3.u, 11.u, 3.u),
                    child: TopBar(title: title, trailing: trailing, leading: leading, onBack: onBack, back: back),
                  ),
                Expanded(
                  child: scroll
                      ? _ScrollBody(
                          padding: (padding ?? EdgeInsets.symmetric(horizontal: 11.u)).add(
                            EdgeInsets.only(top: 3.u, bottom: (rafiq && footer == null ? 40 : 10).u),
                          ),
                          gap: gap.u,
                          children: [
                            for (final child in children)
                              if (child is! Flexible && child is! Spacer) child,
                          ],
                        )
                      : body,
                ),
                if (footer != null)
                  Padding(padding: EdgeInsets.fromLTRB(rafiq ? 48.u : 11.u, 2.u, 11.u, 8.u), child: footer),
              ],
            ),
            if (rafiq)
              const PositionedDirectional(
                end: 0,
                bottom: 0,
                child: TourAnchor(id: 'rafiq', child: RafiqButton()),
              ),
          ],
        ),
      ),
    );
    final guarded = back && backLeadsHome(context)
        ? PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) context.go('/home');
            },
            child: content,
          )
        : content;
    if (!night) return guarded;
    return Theme(
      data: AppTheme.dark(),
      child: AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.light, child: guarded),
    );
  }
}

/// Scrolling page body with a visible thumb and a soft fade at whichever edge
/// still has content, so nothing below the fold reads as missing.
/// The space above the [i]th child of a page: none for the first; a section
/// (a label or a heading on its own) gets more room above than below, so it
/// reads with what it opens.
double gapBefore(List<Widget> children, int i, double gap) {
  if (i == 0) return 0;
  if (children[i - 1] is SectionLabel) return 0;
  // A heading standing alone on the page opens a section the same way.
  if (children[i - 1] is Heading) return gap * 0.6;
  if (children[i] is Heading) return gap * 1.75;
  return gap;
}

/// Puts [gap] above [child], unless the child draws nothing: a card that
/// hides itself leaves no hole in the page.
class GapAbove extends SingleChildRenderObjectWidget {
  const GapAbove({required this.gap, super.child, super.key});

  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGapAbove(gap);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderGapAbove).gap = gap;
}

class _RenderGapAbove extends RenderShiftedBox {
  _RenderGapAbove(this._gap) : super(null);

  double _gap;

  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  BoxConstraints _inner(BoxConstraints c) => BoxConstraints(
    minWidth: c.minWidth,
    maxWidth: c.maxWidth,
    maxHeight: c.hasBoundedHeight ? (c.maxHeight - _gap).clamp(0, double.infinity) : double.infinity,
  );

  Size _outer(BoxConstraints c, Size inner) =>
      c.constrain(Size(inner.width, inner.height > 0 ? inner.height + _gap : 0));

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final box = child;
    if (box == null) return constraints.smallest;
    return _outer(constraints, box.getDryLayout(_inner(constraints)));
  }

  @override
  void performLayout() {
    final box = child;
    if (box == null) {
      size = constraints.smallest;
      return;
    }
    box.layout(_inner(constraints), parentUsesSize: true);
    (box.parentData! as BoxParentData).offset = Offset(0, box.size.height > 0 ? _gap : 0);
    size = _outer(constraints, box.size);
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final h = child?.getMinIntrinsicHeight(width) ?? 0;
    return h > 0 ? h + _gap : 0;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    final h = child?.getMaxIntrinsicHeight(width) ?? 0;
    return h > 0 ? h + _gap : 0;
  }
}

class _ScrollBody extends StatefulWidget {
  const _ScrollBody({required this.padding, required this.children, required this.gap});

  final EdgeInsetsGeometry padding;
  final List<Widget> children;
  final double gap;

  @override
  State<_ScrollBody> createState() => _ScrollBodyState();
}

class _ScrollBodyState extends State<_ScrollBody> {
  final _controller = ScrollController();
  bool _above = false;
  bool _below = false;

  bool _track(ScrollMetrics metrics, int depth) {
    // Horizontal rails inside the page report their own scrolling too.
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    final above = metrics.extentBefore > 1;
    final below = metrics.extentAfter > 1;
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The edges are washed with the page colour drawn on top, rather than
    // masking the whole scroll view, which cost an offscreen pass per frame.
    final paper = Theme.of(context).scaffoldBackgroundColor;
    Widget edge(bool shown, Alignment from) => IgnorePointer(
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: Motion.fast,
        child: Container(
          height: 18.u,
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: from, end: -from, colors: [paper, paper.withValues(alpha: 0)]),
          ),
        ),
      ),
    );
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _track(n.metrics, n.depth),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _track(n.metrics, n.depth),
        child: Stack(
          children: [
            Scrollbar(
              controller: _controller,
              child: ScrollConfiguration(
                // The thumb above replaces the one desktop browsers would add.
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                // Built lazily: long pages such as the surah index only lay out
                // and paint the rows near the screen.
                child: ListView.builder(
                  controller: _controller,
                  padding: widget.padding,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(250),
                  itemCount: widget.children.length,
                  itemBuilder: (context, i) => GapAbove(
                    gap: gapBefore(widget.children, i, widget.gap),
                    // Rows built later while scrolling rise in without waiting.
                    child: Reveal(index: i < 8 ? i : 0, child: widget.children[i]),
                  ),
                ),
              ),
            ),
            Positioned(top: 0, left: 0, right: 0, child: edge(_above, Alignment.topCenter)),
            Positioned(bottom: 0, left: 0, right: 0, child: edge(_below, Alignment.bottomCenter)),
          ],
        ),
      ),
    );
  }
}

class RafiqArt extends StatelessWidget {
  const RafiqArt({this.size = 29, this.listening = false, this.mood, super.key});

  final double size;
  final bool listening;

  /// Overrides [listening] when the caller knows more about what he is doing.
  final RafiqMood? mood;

  @override
  Widget build(BuildContext context) =>
      RafiqBot(size: size.u, mood: mood ?? (listening ? RafiqMood.listening : RafiqMood.idle));
}

class RafiqButton extends StatelessWidget {
  const RafiqButton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(6.u),
    child: Pressable(
      onTap: () => context.push('/rafiq'),
      semanticLabel: 'Rafiq',
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: AppColors.phoneShadow, blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: const Breathing(depth: 0.03, child: RafiqArt(size: 37)),
      ),
    ),
  );
}

/// The arch that frames the next prayer. Lit from above with a soft shadow
/// underneath so it reads as a raised surface, over a faint star lattice.
class ArchCard extends StatefulWidget {
  const ArchCard({required this.child, super.key});

  final Widget child;

  @override
  State<ArchCard> createState() => _ArchCardState();
}

class _ArchCardState extends State<ArchCard> {
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topLeft: Radius.circular(60.u),
      topRight: Radius.circular(60.u),
      bottomLeft: Radius.circular(13.u),
      bottomRight: Radius.circular(13.u),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [BoxShadow(color: context.tone.pine.withValues(alpha: 0.22), offset: Offset(0, 3.u))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      context.tone.pineLight,
                      context.tone.pine,
                      Color.lerp(context.tone.pine, Colors.black, 0.18)!,
                    ],
                    stops: const [0, 0.55, 1],
                  ),
                ),
              ),
            ),
            Positioned.fill(child: StarLattice(color: Colors.white.withValues(alpha: 0.07))),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(13.u, 15.u, 13.u, 11.u),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
                child: widget.child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isNight(context) ? AppColors.nightSurface : context.tone.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16.u))),
    builder: (context) => SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 12.u,
          right: 12.u,
          top: 9.u,
          bottom: 13.u + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 30.u,
                height: 3,
                margin: EdgeInsets.only(bottom: 6.u),
                decoration: BoxDecoration(color: const Color(0xFFCBC2B0), borderRadius: BorderRadius.circular(3)),
              ),
            ),
            Flexible(child: builder(context)),
          ],
        ),
      ),
    ),
  );
}

/// Explains a listening session that heard nothing, if that is how it ended.
void noteSpeechMiss(BuildContext context, SpeechMiss miss) {
  switch (miss) {
    case SpeechMiss.blocked:
      showNote(context, context.l.speechBlocked);
    case SpeechMiss.silence:
      showNote(context, context.l.speechSilence);
    case SpeechMiss.none:
      break;
  }
}

void showNote(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: context.tone.pine,
        content: Text(
          message,
          style: TextStyle(fontSize: 10.u, color: Colors.white),
        ),
      ),
    );
}

/// Shown while a page gathers what it needs. A page is never blank: a soft
/// gold ring turns over a line of Quran or hadith until the content arrives.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

/// A page that is still loading after a while (no connection, a file that
/// failed to read) says so and offers the way back, so no screen is a dead end.
class _LoadingScreenState extends State<LoadingScreen> {
  static const _patience = Duration(seconds: 12);
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_patience, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Stack(
        children: [
          if (context.canPop())
            PositionedDirectional(
              top: 4.u,
              start: 6.u,
              child: BarIcon(
                Ic.chevronRight,
                color: isNight(context) ? AppColors.nightInk : context.tone.ink,
                label: MaterialLocalizations.of(context).backButtonTooltip,
                onTap: _leave,
              ),
            ),
          Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20.u),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 26.u,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.goldLight,
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  SizedBox(height: 14.u),
                  const VerseLoader(),
                  if (_slow) ...[
                    SizedBox(height: 14.u),
                    Text(
                      context.l.loadingSlow,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10.u, color: isNight(context) ? AppColors.nightInk : context.tone.ink),
                    ),
                    SizedBox(height: 8.u),
                    AppButton(context.l.back, tone: ButtonTone.soft, onTap: _leave),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A column with even room between its children, the way a page spaces its
/// cards: a child that draws nothing leaves no gap, and an empty [SizedBox]
/// is taken as spacing already chosen, so no gap is added around it.
class Stacked extends StatelessWidget {
  const Stacked({required this.children, this.gap = 8, this.start = false, super.key});

  final List<Widget> children;
  final double gap;

  /// Lines children up at the start instead of stretching them.
  final bool start;

  @override
  Widget build(BuildContext context) {
    final out = <Widget>[];
    var spaced = true;
    for (final child in children) {
      if (child is SizedBox && child.child == null) {
        out.add(child);
        spaced = true;
        continue;
      }
      out.add(spaced ? child : GapAbove(gap: gap.u, child: child));
      spaced = false;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
      children: out,
    );
  }
}
