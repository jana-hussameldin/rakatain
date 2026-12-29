import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/worship/content_search.dart';

String _categoryName(BuildContext context, String key) => switch (key) {
  'morning' => context.l.catMorning,
  'evening' => context.l.catEvening,
  'prayer' => context.l.catAfterPrayer,
  'wake' => context.l.catWake,
  'study' => context.l.catStudy,
  'home' => context.l.catHome,
  'istighfar' => context.l.catIstighfar,
  'salawat' => context.l.catSalawat,
  'tasbih' => context.l.catTasbih,
  _ => context.l.catSleep,
};

class AdhkarListScreen extends ConsumerStatefulWidget {
  const AdhkarListScreen({this.category, super.key});

  final String? category;

  @override
  ConsumerState<AdhkarListScreen> createState() => _AdhkarListScreenState();
}

final _countsProvider = FutureProvider.family<Map<String, int>, String>((ref, c) {
  ref.watch(revisionProvider);
  return ref.read(storeProvider).adhkarCounts(c);
});

class _AdhkarListScreenState extends ConsumerState<AdhkarListScreen> {
  late String _category =
      widget.category ??
      (daypartOf(DateTime.now()) == Daypart.dawn || daypartOf(DateTime.now()) == Daypart.morning
          ? 'morning'
          : 'evening');

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(contentProvider).adhkar;
    final items = all[_category]!;
    final counts = ref.watch(_countsProvider(_category)).valueOrNull ?? const {};
    final done = items.where((z) => (counts[z.id] ?? 0) >= z.count).length;
    final keys = all.keys.toList();
    return AppScreen(
      title: context.l.adhkarTitle,
      footer: AppButton(context.l.continueFromHere, onTap: () => context.push('/adhkar/$_category/run')),
      children: [
        Segmented(
          items: [for (final k in keys) context.l.catCount(_categoryName(context, k), all[k]!.length)],
          selected: keys.indexOf(_category),
          onChanged: (v) => setState(() => _category = keys[v]),
        ),
        ProgressBar(done / items.length),
        Muted(context.l.xDoneOfY(done, items.length)),
        for (final z in items)
          OptionTile(
            z.title,
            selected: (counts[z.id] ?? 0) >= z.count,
            sub: (counts[z.id] ?? 0) < z.count && z.count > 1 ? context.l.leftN(z.count - (counts[z.id] ?? 0)) : null,
            onTap: () => context.push('/adhkar/$_category/run?start=${items.indexOf(z)}'),
          ),
      ],
    );
  }
}

/// Screen 25: the counter advances to the next dhikr when it reaches zero and
/// its progress survives closing the app.
class DhikrRunScreen extends ConsumerStatefulWidget {
  const DhikrRunScreen({required this.category, this.start, super.key});

  final String category;
  final int? start;

  @override
  ConsumerState<DhikrRunScreen> createState() => _DhikrRunScreenState();
}

class _DhikrRunScreenState extends ConsumerState<DhikrRunScreen> {
  Map<String, int> _counts = {};
  int _index = 0;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final counts = await ref.read(storeProvider).adhkarCounts(widget.category);
    final items = ref.read(contentProvider).adhkar[widget.category]!;
    final firstOpen = items.indexWhere((z) => (counts[z.id] ?? 0) < z.count);
    if (mounted)
      setState(() {
        _counts = Map.of(counts);
        _index = widget.start ?? (firstOpen < 0 ? 0 : firstOpen);
        _ready = true;
      });
  }

  Future<void> _tap(List<Dhikr> items) async {
    final z = items[_index];
    final current = _counts[z.id] ?? 0;
    if (current >= z.count) {
      _advance(items);
      return;
    }
    unawaited(HapticFeedback.lightImpact());
    setState(() => _counts[z.id] = current + 1);
    final store = ref.read(storeProvider);
    await store.saveAdhkarCounts(widget.category, _counts);
    if (current + 1 >= z.count) {
      await store.logEvent('dhikr', ref: z.title);
      if (mounted) _advance(items);
    }
  }

  void _advance(List<Dhikr> items) {
    if (_index < items.length - 1) {
      setState(() => _index++);
    } else {
      ref.read(revisionProvider.notifier).bump();
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const LoadingScreen();
    final items = ref.watch(contentProvider).adhkar[widget.category]!;
    final z = items[_index];
    final left = z.count - (_counts[z.id] ?? 0);
    final done = items.where((d) => (_counts[d.id] ?? 0) >= d.count).length;
    return AppScreen(
      title: context.l.adhkarOf(_categoryName(context, widget.category)),
      rafiq: false,
      children: [
        Center(child: Pill(context.l.xOfY(done, items.length))),
        AnimatedSwitcher(
          duration: Motion.medium,
          switchInCurve: Motion.swapIn,
          switchOutCurve: Motion.swapOut,
          child: Column(
            key: ValueKey(z.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (z.surah != null)
                AyahCard(surah: z.surah!, ayah: z.from!, to: z.from == z.to ? null : z.to, size: 13.5, mark: true)
              else
                AppCard(
                  child: Column(
                    children: [
                      Text(
                        z.text!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppFonts.naskh,
                          fontSize: 14.u,
                          height: 1.9,
                          color: context.tone.pine,
                        ),
                      ),
                      if (z.sources.isNotEmpty) RefLine(context.citation(z.sources)),
                    ],
                  ),
                ),
              if (z.surah != null && z.sources.isNotEmpty) RefLine(context.citation(z.sources)),
              if (z.virtue != null)
                Padding(
                  padding: EdgeInsets.only(top: 4.u),
                  child: Muted(z.virtue!, center: true),
                ),
            ],
          ),
        ),
        SizedBox(height: 4.u),
        Pressable(
          onTap: () => _tap(items),
          semanticLabel: context.l.countTap,
          child: Center(
            child: AnimatedValue(
              value: 1 - left / z.count,
              builder: (context, v) => SizedBox(
                width: 112.u,
                height: 112.u,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: v,
                      strokeWidth: 5,
                      backgroundColor: context.tone.line,
                      color: context.tone.pineLight,
                    ),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Muted(context.l.leftWord),
                          Text(
                            '$left',
                            style: TextStyle(fontSize: 32.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                          ),
                          Muted(context.l.ofTotal(z.count)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Muted(context.l.tapHint, center: true),
      ],
    );
  }
}

const _beadColors = {
  'amber': Color(0xFFD98F2C),
  'wood': Color(0xFF8A5A35),
  'pearl': Color(0xFFEDE6D6),
  'jade': Color(0xFF3E8F76),
  'black': Color(0xFF2B2A25),
};

final _tasbihPrefsProvider = storeQuery((s, _) => s.jsonSetting('tasbih'));

/// The adhkar the beads can count, each with the number the Sunnah gives it
/// (0 when it gives none) and its source.
final _tasbihPhrasesProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/tasbih.json');
  return (jsonDecode(raw) as List).cast<Json>();
});

const _tasbihCounts = [10, 33, 100, 1000, 0];

/// A long dhikr is shortened on the chip and written in full under it.
String _short(String text) {
  final words = text.split(' ');
  return words.length <= 5 ? text : '${words.take(4).join(' ')}…';
}

class TasbihScreen extends ConsumerStatefulWidget {
  const TasbihScreen({super.key});

  @override
  ConsumerState<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends ConsumerState<TasbihScreen> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  int _count = 0;
  int _round = 1;
  int _sessionTotal = 0;
  late final AppStore _store;

  @override
  void initState() {
    super.initState();
    _store = ref.read(storeProvider);
  }

  @override
  void dispose() {
    if (_sessionTotal > 0) unawaited(_store.logEvent('tasbih', amount: _sessionTotal));
    _slide.dispose();
    super.dispose();
  }

  void _tick(int target, Map<String, dynamic> prefs) {
    if (prefs['sound'] != false) SystemSound.play(SystemSoundType.click);
    HapticFeedback.selectionClick();
    _slide.forward(from: 0);
    setState(() {
      _count++;
      _sessionTotal++;
      if (target > 0 && _count >= target) {
        _count = 0;
        _round++;
        HapticFeedback.mediumImpact();
      }
    });
  }

  Future<void> _savePrefs(Map<String, dynamic> prefs, Map<String, Object?> changes) =>
      _store.setJsonSetting('tasbih', {...prefs, ...changes});

  /// Every dhikr with its Sunnah count and source, and the count to aim for.
  /// Picking a dhikr also sets its Sunnah count, which can then be changed.
  Future<void> _pick(List<Json> phrases, Map<String, dynamic> prefs, int phrase, int target) =>
      showAppSheet<void>(context, (sheet) {
        final chosen = phrase;
        var goal = target;
        return StatefulBuilder(
          builder: (sheet, setSheet) => ListView(
            shrinkWrap: true,
            children: [
              Heading(sheet.l.tasbihPickDhikr, size: 12),
              SizedBox(height: 6.u),
              SectionLabel(sheet.l.tasbihCountLabel),
              Wrap(
                spacing: 5.u,
                runSpacing: 5.u,
                children: [
                  for (final n in _tasbihCounts)
                    Pill(
                      n == 0 ? sheet.l.freeCount : toArabicDigits(n),
                      size: 11,
                      selected: goal == n,
                      onTap: () {
                        // The new count takes effect at once, on a fresh count.
                        setSheet(() => goal = n);
                        unawaited(_savePrefs(prefs, {'target': n}));
                        setState(() {
                          _count = 0;
                          _round = 1;
                        });
                        Navigator.pop(sheet);
                      },
                    ),
                ],
              ),
              SizedBox(height: 8.u),
              for (final (i, p) in phrases.indexed)
                Padding(
                  padding: EdgeInsets.only(bottom: 5.u),
                  child: OptionTile(
                    p['text'] as String,
                    sub: [
                      if ((p['count'] as int) > 0) sheet.l.tasbihTimes(toArabicDigits(p['count'] as int)),
                      p['note'] as String,
                      p['src'] as String,
                    ].join(' · '),
                    selected: i == chosen,
                    onTap: () {
                      // A dhikr comes with its own Sunnah count.
                      unawaited(_savePrefs(prefs, {'phrase': i, 'target': p['count'] as int}));
                      setState(() {
                        _count = 0;
                        _round = 1;
                      });
                      Navigator.pop(sheet);
                    },
                  ),
                ),
            ],
          ),
        );
      });

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(_tasbihPrefsProvider).valueOrNull ?? const {};
    final phrases = ref.watch(_tasbihPhrasesProvider).valueOrNull ?? const <Json>[];
    final phrase = ((prefs['phrase'] as int?) ?? 0).clamp(0, phrases.isEmpty ? 0 : phrases.length - 1);
    final current = phrases.isEmpty ? null : phrases[phrase];
    final target = (prefs['target'] as int?) ?? 33;
    final form = (prefs['form'] as String?) ?? 'beads';
    final beads = form != 'counter';
    final color = _beadColors[prefs['color']] ?? _beadColors['amber']!;
    final text = current?['text'] as String? ?? '';
    return Scaffold(
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _tick(target, prefs),
          onVerticalDragEnd: beads ? (d) => _tick(target, prefs) : null,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 11.u, vertical: 3.u),
            child: Column(
              children: [
                TopBar(
                  title: context.l.tasbihTitle,
                  trailing: BarIcon(
                    Ic.settings2,
                    label: context.l.tasbihForm,
                    onTap: () => context.push('/tasbih/style'),
                  ),
                ),
                SizedBox(height: 4.u),
                Pill(
                  _short(text),
                  icon: Ic.chevronDown,
                  size: 11,
                  onTap: phrases.isEmpty ? null : () => _pick(phrases, prefs, phrase, target),
                ),
                if (_short(text) != text) ...[SizedBox(height: 4.u), Body(text, size: 9.6, center: true)],
                if (current != null) ...[
                  SizedBox(height: 3.u),
                  Muted(
                    [
                      if ((current['count'] as int) > 0) context.l.tasbihTimes(toArabicDigits(current['count'] as int)),
                      current['src'] as String,
                    ].join(' · '),
                    size: 8.8,
                    center: true,
                  ),
                ],
                SizedBox(height: 14.u),
                Expanded(
                  child: beads
                      ? Padding(
                          padding: EdgeInsets.symmetric(vertical: 4.u),
                          child: ClipRect(
                            child: AnimatedBuilder(
                              animation: _slide,
                              builder: (context, _) => CustomPaint(
                                size: Size.infinite,
                                painter: switch (form) {
                                  'ring' => _RingPainter(
                                    color: color,
                                    line: context.tone.line,
                                    count: _count,
                                    phase: _slide.value,
                                    size: target > 0 && target <= 33 ? target : 33,
                                  ),
                                  'fingers' => _FingersPainter(
                                    color: color,
                                    skin: context.tone.surface,
                                    line: context.tone.line,
                                    count: _count,
                                    phase: _slide.value,
                                  ),
                                  _ => _BeadsPainter(
                                    color: color,
                                    line: context.tone.line,
                                    count: _count,
                                    phase: _slide.value,
                                  ),
                                },
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                SizedBox(height: 14.u),
                if (!beads) Muted(context.l.roundOf(_round), size: 10.5),
                Text(
                  '$_count',
                  style: TextStyle(
                    fontSize: (beads ? 34 : 64).u,
                    fontWeight: FontWeight.w700,
                    color: context.tone.pine,
                  ),
                ),
                if (target > 0) Muted(context.l.ofTotal(target), size: 10.5),
                if (!beads) const Spacer(),
                SizedBox(height: 8.u),
                Muted(switch (form) {
                  'beads' => context.l.pullBead,
                  'fingers' => context.l.fingersHint,
                  _ => context.l.tapAnywhere,
                }, center: true),
                SizedBox(height: 4.u),
                Muted(context.l.sessionCount(_sessionTotal), center: true),
                SizedBox(height: 8.u),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BeadsPainter extends CustomPainter {
  _BeadsPainter({required this.color, required this.line, required this.count, required this.phase});

  final Color color;
  final Color line;
  final int count;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final r = math.min(size.height / 16, 15.u);
    final gap = r * 2.15;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = line
        ..strokeWidth = 2,
    );
    final offset = phase * gap;
    for (var i = -1; i < size.height / gap + 1; i++) {
      final y = i * gap + offset + r;
      final center = Offset(x, y);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Color.lerp(color, Colors.white, 0.55)!, color, Color.lerp(color, Colors.black, 0.28)!],
            stops: const [0, 0.6, 1],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_BeadsPainter old) => old.phase != phase || old.color != color || old.count != count;
}

Shader _beadShader(Color color, Offset center, double r, {double light = 0}) => RadialGradient(
  center: const Alignment(-0.35, -0.45),
  colors: [
    Color.lerp(color, Colors.white, 0.6 + light * 0.2)!,
    Color.lerp(color, Colors.black, (0.1 - light * 0.1).clamp(0, 1))!,
    Color.lerp(color, Colors.black, 0.45)!,
  ],
  stops: const [0, 0.55, 1],
).createShader(Rect.fromCircle(center: center, radius: r));

/// A whole misbaha seen from the side: the beads go round a tilted loop, the
/// near ones larger and brighter, the far ones small and in shadow, with the
/// tassel hanging below. Each count draws the loop one bead round.
class _RingPainter extends CustomPainter {
  _RingPainter({required this.color, required this.line, required this.count, required this.phase, required this.size});

  final Color color;
  final Color line;
  final int count;
  final double phase;
  final int size;

  @override
  void paint(Canvas canvas, Size area) {
    final center = Offset(area.width / 2, area.height * 0.42);
    final rx = math.min(area.width * 0.4, area.height * 0.55);
    final ry = rx * 0.42;
    final r = math.max(6.0, math.min(rx * 2.6 / size, 16.u));
    // The string; the beads are drawn over it, far ones first.
    final string = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawOval(Rect.fromCenter(center: center, width: rx * 2, height: ry * 2), string);

    final step = 2 * math.pi / size;
    final turn = (count % size + phase) * step;
    final beads = <(double, Offset, double)>[];
    for (var i = 0; i < size; i++) {
      final a = math.pi / 2 + i * step - turn;
      final depth = math.sin(a);
      final scale = 0.72 + 0.38 * (depth + 1) / 2;
      beads.add((depth, center + Offset(math.cos(a) * rx, depth * ry), r * scale));
    }
    beads.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (depth, at, radius) in beads) {
      final shade = (1 - depth) / 2;
      canvas.drawCircle(at.translate(0, radius * 0.35), radius * 0.95, Paint()..color = const Color(0x22000000));
      canvas.drawCircle(
        at,
        radius,
        Paint()..shader = _beadShader(Color.lerp(color, Colors.black, shade * 0.35)!, at, radius, light: 1 - shade),
      );
    }

    // The separator and tassel at the front.
    final front = center + Offset(0, ry);
    final top = front.translate(0, r * 1.1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: top.translate(0, r * 0.9), width: r * 1.3, height: r * 2.4),
        Radius.circular(r),
      ),
      Paint()..shader = _beadShader(color, top.translate(0, r), r * 1.4),
    );
    final tassel = Paint()
      ..color = Color.lerp(color, Colors.black, 0.2)!
      ..strokeWidth = 1.4;
    final start = top.translate(0, r * 2.2);
    for (var i = -4; i <= 4; i++) {
      canvas.drawLine(start, start.translate(i * r * 0.18, r * 3.6), tassel);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.phase != phase || old.count != count || old.color != color || old.size != size;
}

/// Counting on the right hand, as the Prophet ﷺ did: fifteen joints, three on
/// each finger, lit one by one from the little finger to the thumb.
class _FingersPainter extends CustomPainter {
  _FingersPainter({
    required this.color,
    required this.skin,
    required this.line,
    required this.count,
    required this.phase,
  });

  final Color color;
  final Color skin;
  final Color line;
  final int count;
  final double phase;

  @override
  void paint(Canvas canvas, Size area) {
    final unit = math.min(area.width / 6.2, area.height / 7.4);
    final origin = Offset(area.width / 2 - unit * 2.4, area.height * 0.96);
    final palm = RRect.fromRectAndRadius(
      Rect.fromLTWH(origin.dx, origin.dy - unit * 3.1, unit * 4.4, unit * 3.1),
      Radius.circular(unit * 0.9),
    );
    final fill = Paint()..color = Color.lerp(skin, const Color(0xFFE8C9A8), 0.55)!;
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(palm.shift(const Offset(0, 4)), Paint()..color = const Color(0x1A000000));
    canvas.drawRRect(palm, fill);
    canvas.drawRRect(palm, edge);

    // Little finger to index, then the thumb at an angle.
    const lengths = [2.3, 2.9, 3.2, 2.9];
    final joint = count % 15;
    var n = 0;
    for (var f = 0; f < 4; f++) {
      final x = origin.dx + unit * (0.12 + f * 1.06);
      final h = unit * lengths[f];
      final base = origin.dy - unit * 3.0;
      for (var s = 0; s < 3; s++) {
        final segH = h / 3;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, base - segH * (s + 1), unit * 0.94, segH - 1.5),
          Radius.circular(unit * (s == 2 ? 0.45 : 0.2)),
        );
        _segment(canvas, rect, n, joint, fill, edge);
        n++;
      }
    }
    canvas.save();
    final thumbBase = Offset(origin.dx + unit * 4.25, origin.dy - unit * 1.7);
    canvas.translate(thumbBase.dx, thumbBase.dy);
    canvas.rotate(-0.75);
    for (var s = 0; s < 3; s++) {
      final segH = unit * 0.78;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(-unit * 0.5, -segH * (s + 1), unit * 1.0, segH - 1.5),
        Radius.circular(unit * (s == 2 ? 0.45 : 0.2)),
      );
      _segment(canvas, rect, n, joint, fill, edge);
      n++;
    }
    canvas.restore();
  }

  void _segment(Canvas canvas, RRect rect, int index, int joint, Paint fill, Paint edge) {
    canvas.drawRRect(rect, fill);
    if (index < joint) {
      canvas.drawRRect(rect.deflate(2), Paint()..color = color.withValues(alpha: 0.85));
    } else if (index == joint) {
      final glow = 0.35 + 0.5 * (1 - phase);
      canvas.drawRRect(rect.deflate(2), Paint()..color = color.withValues(alpha: glow * 0.6));
    }
    canvas.drawRRect(rect, edge);
  }

  @override
  bool shouldRepaint(_FingersPainter old) => old.phase != phase || old.count != count || old.color != color;
}

class TasbihStyleScreen extends ConsumerWidget {
  const TasbihStyleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(_tasbihPrefsProvider).valueOrNull ?? const <String, dynamic>{};
    Future<void> set(String k, Object? v) => ref.read(storeProvider).setJsonSetting('tasbih', {...prefs, k: v});
    final labels = {
      'amber': context.l.beadAmber,
      'wood': context.l.beadWood,
      'pearl': context.l.beadPearl,
      'jade': context.l.beadJade,
      'black': context.l.beadBlack,
    };
    return AppScreen(
      title: context.l.tasbihForm,
      rafiq: false,
      children: [
        SectionLabel(context.l.formLabel),
        Segmented(
          items: [context.l.formBeads, context.l.formRing, context.l.formFingers, context.l.formCounter],
          selected: switch (prefs['form']) {
            'ring' => 1,
            'fingers' => 2,
            'counter' => 3,
            _ => 0,
          },
          onChanged: (v) => set('form', const ['beads', 'ring', 'fingers', 'counter'][v]),
        ),
        if (prefs['form'] == 'fingers') const HadithCard('aqdYamin', size: 11),
        SectionLabel(context.l.beadsLabel),
        Wrap(
          spacing: 8.u,
          runSpacing: 6.u,
          children: [
            for (final e in _beadColors.entries)
              Pressable(
                onTap: () => set('color', e.key),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 26.u,
                      height: 26.u,
                      decoration: BoxDecoration(
                        color: e.value,
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 2,
                          color: (prefs['color'] ?? 'amber') == e.key ? context.tone.pine : context.tone.line,
                        ),
                      ),
                    ),
                    Muted(labels[e.key]!, size: 8.6),
                  ],
                ),
              ),
          ],
        ),
        SectionLabel(context.l.soundLabel),
        OptionTile(
          context.l.soundTick,
          multi: true,
          selected: prefs['sound'] != false,
          onTap: () => set('sound', prefs['sound'] == false),
        ),
        SectionLabel(context.l.roundLabel),
        Wrap(
          spacing: 5.u,
          runSpacing: 5.u,
          children: [
            for (final (v, t) in [(33, '33'), (99, '99'), (100, '100'), (0, context.l.freeCount)])
              Pill(t, size: 11, selected: ((prefs['target'] as int?) ?? 33) == v, onTap: () => set('target', v)),
          ],
        ),
      ],
    );
  }
}

/// Screen 26.
class DuaScreen extends ConsumerStatefulWidget {
  const DuaScreen({super.key});

  @override
  ConsumerState<DuaScreen> createState() => _DuaScreenState();
}

class _DuaScreenState extends ConsumerState<DuaScreen> {
  int _selected = 0;
  bool _allSituations = false;

  /// Situations shown before "more": enough for one glance on a phone.
  static const _firstSituations = 10;
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _openSituation(int index) {
    _query.clear();
    FocusScope.of(context).unfocus();
    setState(() => _selected = index);
  }

  String _text(Json item) {
    final content = ref.read(contentProvider);
    final quran = item['quran'] as Json?;
    if (quran == null) return content.hadith[item['hadith']]!.text;
    final words = content.quran.ayah(quran['s'] as int, quran['a'] as int).split(' ');
    return words.sublist(quran['from'] as int? ?? 0, quran['until'] as int?).join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final duas = ref.watch(contentProvider).duas;
    final d = duas[_selected];
    final items = (d['items'] as List).cast<Json>();
    final query = _query.text.trim();
    return AppScreen(
      title: context.l.duaTitle,
      children: [
        TextField(
          controller: _query,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: context.l.duaSearchHint,
            prefixIcon: Icon(Ic.search, size: 13.u),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    icon: Icon(Ic.x, size: 13.u),
                    onPressed: () => setState(_query.clear),
                  ),
          ),
        ),
        if (query.isNotEmpty)
          SearchResultsView(
            result: ref.watch(contentSearchProvider).search(query),
            query: query,
            onSituation: _openSituation,
            onSuggestion: (corrected) => setState(() {
              _query.text = corrected;
              _query.selection = TextSelection.collapsed(offset: corrected.length);
            }),
          )
        else ...[
          Heading(context.l.duaAsk, size: 13),
          Wrap(
            spacing: 5.u,
            runSpacing: 5.u,
            children: [
              for (final (i, e) in duas.indexed)
                if (_allSituations || i < _firstSituations || i == _selected)
                  Pill(
                    e['key'] as String,
                    size: 10.5,
                    selected: i == _selected,
                    onTap: () {
                      setState(() => _selected = i);
                      ref.read(storeProvider).logEvent('dua_read', ref: e['key'] as String);
                    },
                  ),
              if (duas.length > _firstSituations)
                Pill(
                  _allSituations
                      ? context.l.duaFewer
                      : context.l.duaMore(toArabicDigits(duas.length - _firstSituations)),
                  size: 10.5,
                  onTap: () => setState(() => _allSituations = !_allSituations),
                ),
            ],
          ),
          AnimatedSwitcher(
            duration: Motion.medium,
            switchInCurve: Motion.swapIn,
            switchOutCurve: Motion.swapOut,
            child: Column(
              key: ValueKey(_selected),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) SizedBox(height: 8.u),
                  Reveal(index: i, child: DuaItemCard(item)),
                ],
              ],
            ),
          ),
          AppButton(
            context.l.duaFollow,
            tone: ButtonTone.soft,
            icon: Ic.bellRing,
            onTap: () async {
              final l = context.l;
              await ref.read(remindersProvider).planDuaFollowUp(d['key'] as String, _text(items.first), l);
              if (context.mounted) showNote(context, context.l.duaFollowOn);
            },
          ),
          Muted(context.l.duaFollowNote, center: true),
        ],
      ],
    );
  }
}
