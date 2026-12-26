import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart' show Json;
import 'package:rakatain/core/content/share_texts.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart' show dateKey;
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/kid/kid_learn.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// The companions' stories: each a few stations, every one resting on a sound
/// hadith or a verse, read aloud one after another.
final sahabaProvider = FutureProvider<List<Json>>(
  (ref) async =>
      (jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/sahaba.json')) as List).cast<Json>(),
);

/// Reading time at about 150 words a minute.
int _minutes(Json c) {
  final words = [
    c['about'] as String? ?? '',
    for (final s in (c['stations'] as List).cast<Json>()) s['text'] as String,
  ].fold(0, (a, t) => a + t.split(' ').length);
  return math.max(1, (words / 150).ceil());
}

/// "Who was she" or "who was he", or a plain heading for stories that are
/// about more than one person.
String whoTitle(BuildContext context, Json c) {
  if (const {'madyan', 'kalb'}.contains(c['key'])) return context.l.storyAbout;
  final female = c['group'] != 'sahaba' || (c['honor'] as String? ?? '').endsWith('ها');
  return female ? context.l.sahabaWhoF : context.l.sahabaWho;
}

class SahabaScreen extends ConsumerStatefulWidget {
  const SahabaScreen({this.group = 'sahaba', super.key});

  final String group;

  @override
  ConsumerState<SahabaScreen> createState() => _SahabaScreenState();
}

class _SahabaScreenState extends ConsumerState<SahabaScreen> {
  static const _groups = ['sahaba', 'family', 'women', 'quran', 'prophets', 'figures', 'battles'];
  late int _group = math.max(0, _groups.indexOf(widget.group));

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final list = ref.watch(sahabaProvider).valueOrNull;
    if (list == null) return AppScreen(title: l.sahabaTitle, children: const [VerseLoader()]);
    final shown = [
      for (final c in list)
        if ((c['group'] ?? 'sahaba') == _groups[_group]) c,
    ];
    return AppScreen(
      title: l.sahabaTitle,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, name) in [
                l.groupSahaba,
                l.groupFamily,
                l.groupWomen,
                l.groupQuranWomen,
                l.groupProphets,
                l.groupFigures,
                l.groupBattles,
              ].indexed) ...[
                Pill(name, selected: _group == i, onTap: () => setState(() => _group = i)),
                SizedBox(width: 5.u),
              ],
            ],
          ),
        ),
        Muted(switch (_group) {
          1 => l.groupFamilyIntro,
          2 => l.groupWomenIntro,
          3 => l.groupQuranWomenIntro,
          4 => l.groupProphetsIntro,
          _ => l.sahabaIntro,
        }, size: 9.8),
        for (final c in shown) StoryCoverCard(c),
        Muted(l.noDepiction, center: true, size: 8.8),
      ],
    );
  }
}

/// A story's cover: its painted scene, name, one line, reading time and
/// chapters.
class StoryCoverCard extends StatelessWidget {
  const StoryCoverCard(this.c, {super.key});

  final Json c;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final stations = (c['stations'] as List).length;
    return Pressable(
      onTap: () => context.push('/sahaba/${c['key']}'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16.u),
        child: SizedBox(
          height: 150.u,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SceneArt(c['scene'] as String),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xCC0B1424)],
                    stops: [0.25, 1],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(11.u),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      c['name'] as String,
                      style: TextStyle(
                        fontFamily: AppFonts.naskh,
                        fontSize: 17.u,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFFF7E8),
                      ),
                    ),
                    if ((c['honor'] as String? ?? '').isNotEmpty)
                      Text(
                        c['honor'] as String,
                        style: TextStyle(fontSize: 8.5.u, color: const Color(0xCCFFF7E8)),
                      ),
                    SizedBox(height: 3.u),
                    Text(
                      c['line'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.5.u, height: 1.5, color: const Color(0xE6FFF7E8)),
                    ),
                    SizedBox(height: 6.u),
                    Row(
                      children: [
                        _Chip(l.readMinutes(toArabicDigits(_minutes(c)))),
                        SizedBox(width: 4.u),
                        _Chip(
                          counted(
                            stations,
                            one: l.chapterOne,
                            two: l.chapterTwo,
                            few: l.chapterFew,
                            many: l.chapterMany,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 10.u, vertical: 4.u),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE9C46A),
                            borderRadius: BorderRadius.circular(20.u),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Ic.bookOpen, size: 10.u, color: const Color(0xFF2A1F0A)),
                              SizedBox(width: 3.u),
                              Text(
                                l.storyOpen,
                                style: TextStyle(
                                  fontSize: 9.u,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF2A1F0A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 7.u, vertical: 2.5.u),
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0x66FFF7E8)),
      borderRadius: BorderRadius.circular(20.u),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 8.5.u, color: const Color(0xE6FFF7E8)),
    ),
  );
}

/// Stories opened this session, so a rebuild does not record a visit twice.
final _opened = <String>{};

/// One story told in chapters, in the order things happened: who they were,
/// then each chapter with its source, then the lesson.
class CompanionStoryScreen extends ConsumerWidget {
  const CompanionStoryScreen({required this.id, this.today = false, this.kid = false, super.key});

  final String id;

  /// Opened from the children's side: no Rafiq chat, no sharing and no way
  /// out to the grown-up screens.
  final bool kid;

  /// Opened as the day's story: it ends with "خلصت قصة اليوم".
  final bool today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final list = ref.watch(sahabaProvider).valueOrNull;
    final c = list?.where((e) => e['key'] == id).firstOrNull;
    if (c == null) {
      return AppScreen(
        title: l.sahabaTitle,
        children: [if (list == null) const VerseLoader() else EmptyNote(l.sahabaMissing, icon: Ic.bookOpen)],
      );
    }
    final chapters = (c['stations'] as List).cast<Json>();
    final female = ref.watch(activeProfileProvider).valueOrNull?.isFemale ?? false;
    final siblings = [
      for (final e in list!)
        if ((e['group'] ?? 'sahaba') == (c['group'] ?? 'sahaba')) e,
    ];
    final next = siblings.indexWhere((e) => e['key'] == id) + 1;
    if (_opened.add(id)) unawaited(ref.read(storeProvider).logEvent('sahaba_heard', ref: id));
    return AppScreen(
      title: c['name'] as String,
      rafiq: !kid,
      footer: !kid && !today && next < siblings.length
          ? AppButton(
              l.storyNext(siblings[next]['name'] as String),
              tone: ButtonTone.soft,
              onTap: () => context.pushReplacement('/sahaba/${siblings[next]['key']}'),
            )
          : null,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18.u),
          child: SizedBox(
            height: 170.u,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SceneArt(c['scene'] as String, glow: true),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xD90B1424)],
                      stops: [0.3, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(12.u),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        c['name'] as String,
                        style: TextStyle(
                          fontFamily: AppFonts.naskh,
                          fontSize: 20.u,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFFFF7E8),
                        ),
                      ),
                      if ((c['honor'] as String? ?? '').isNotEmpty)
                        Text(
                          c['honor'] as String,
                          style: TextStyle(fontSize: 9.u, color: const Color(0xCCFFF7E8)),
                        ),
                      SizedBox(height: 4.u),
                      Text(
                        c['line'] as String,
                        style: TextStyle(fontSize: 10.u, height: 1.6, color: const Color(0xF2FFF7E8)),
                      ),
                      SizedBox(height: 6.u),
                      Row(
                        children: [
                          _Chip(l.readMinutes(toArabicDigits(_minutes(c)))),
                          SizedBox(width: 4.u),
                          _Chip(
                            counted(
                              chapters.length,
                              one: l.chapterOne,
                              two: l.chapterTwo,
                              few: l.chapterFew,
                              many: l.chapterMany,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (ref.watch(kidNarratedProvider).valueOrNull?.contains(id) ?? false)
          KidNarrationButton(recording: id, kid: false),
        if (c['about'] case final String about)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(whoTitle(context, c), size: 11.5),
                SizedBox(height: 4.u),
                Body(about, size: 10.5),
                if (c['aboutSrc'] case final String src) ...[
                  SizedBox(height: 4.u),
                  Muted(l.sahabaSource(src), size: 8.5),
                ],
              ],
            ),
          ),
        SectionLabel(l.storyChapters),
        for (final (i, s) in chapters.indexed) _ChapterStep(number: i + 1, last: i == chapters.length - 1, chapter: s),
        InfoCard(child: Body(knowThat(l, c['lesson'] as String, female: female), size: 11)),
        if (today)
          AppButton(
            l.storyTodayFinish,
            icon: Ic.check,
            onTap: () async {
              await finishStoryToday(ref);
              if (context.mounted) context.pop();
            },
          ),
        if (!kid)
          AppButton(
            l.shareStory,
            icon: Ic.share2,
            tone: ButtonTone.soft,
            onTap: () => ref.read(externalServiceProvider).share(storyShare(l, c, female: female)),
          ),
        if (!kid)
          if (c['verses'] case final String verses)
            AppButton(l.storyAllVerses, tone: ButtonTone.outline, onTap: () => context.push('/stories/$verses')),
        Muted(l.noDepiction, center: true, size: 8.5),
      ],
    );
  }
}

/// One chapter on the story's timeline: its number on a rail that runs down
/// to the next, the telling beside it, the verse and the source under it.
class _ChapterStep extends ConsumerWidget {
  const _ChapterStep({required this.number, required this.last, required this.chapter});

  final int number;
  final bool last;
  final Json chapter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final s = chapter;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26.u,
            child: Column(
              children: [
                Container(
                  width: 24.u,
                  height: 24.u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.tone.pine,
                    border: Border.all(color: context.tone.amber.withValues(alpha: 0.6), width: 2),
                  ),
                  child: Text(
                    toArabicDigits(number),
                    style: TextStyle(fontSize: 9.u, fontWeight: FontWeight.w700, color: const Color(0xFFFFFFFF)),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: EdgeInsets.symmetric(vertical: 3.u),
                      color: context.tone.line,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: 6.u),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 6.u),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l.chapterN(toArabicDigits(number)),
                      style: TextStyle(fontSize: 8.5.u, fontWeight: FontWeight.w700, color: context.tone.amber),
                    ),
                    SizedBox(height: 2.u),
                    Heading(s['t'] as String, size: 11.5),
                    SizedBox(height: 5.u),
                    Body(s['text'] as String, size: 10.5),
                    if (s['note'] case final String note) ...[
                      SizedBox(height: 6.u),
                      Container(
                        padding: EdgeInsets.all(8.u),
                        decoration: BoxDecoration(
                          color: context.tone.amber.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10.u),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.storyNote,
                              style: TextStyle(fontSize: 8.5.u, fontWeight: FontWeight.w700, color: context.tone.amber),
                            ),
                            SizedBox(height: 2.u),
                            Body(note, size: 9.5),
                          ],
                        ),
                      ),
                    ],
                    if (s['ayah'] case [final int surah, final int from, final int to]) ...[
                      SizedBox(height: 7.u),
                      Pressable(
                        onTap: () => ref.read(quranAudioProvider).playRange(context, surah, from, to),
                        child: AyahCard(surah: surah, ayah: from, to: to == from ? null : to, size: 12),
                      ),
                    ],
                    SizedBox(height: 5.u),
                    Muted(l.sahabaSource(s['src'] as String), size: 8.5),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A painted landscape behind a story: sky, light, and land in layers. No
/// figures, only places.
class SceneArt extends StatelessWidget {
  const SceneArt(this.scene, {this.glow = false, super.key});

  final String scene;
  final bool glow;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _ScenePainter(scene, glow: glow), isComplex: true),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, {required this.glow});

  final String scene;
  final bool glow;

  static const _skies = {
    'dawn': [Color(0xFF2B2F5C), Color(0xFF8E5A7A), Color(0xFFF0A868)],
    'night': [Color(0xFF070B1C), Color(0xFF142147), Color(0xFF2C3A6B)],
    'desert': [Color(0xFF5A7DB0), Color(0xFFE6B47A), Color(0xFFF6D59A)],
    'city': [Color(0xFF3C4E7A), Color(0xFFB9846A), Color(0xFFF2C38E)],
    'sea': [Color(0xFF1C3554), Color(0xFF4F7FA6), Color(0xFFE8C38F)],
    'battle': [Color(0xFF2A1E2E), Color(0xFF8A3B2E), Color(0xFFE59A54)],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final sky = _skies[scene] ?? _skies['desert']!;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: sky,
        ).createShader(Offset.zero & size),
    );

    final night = scene == 'night';
    final rand = math.Random(scene.hashCode);
    if (night) {
      final star = Paint()..color = const Color(0xCCFFFFFF);
      for (var i = 0; i < 60; i++) {
        canvas.drawCircle(
          Offset(rand.nextDouble() * w, rand.nextDouble() * h * 0.6),
          rand.nextDouble() * 1.2 + 0.3,
          star,
        );
      }
    }

    // The sun or the moon, with a soft halo.
    final light = Offset(w * 0.7, h * (night ? 0.25 : 0.42));
    final radius = h * (night ? 0.09 : 0.13);
    canvas.drawCircle(
      light,
      radius * (glow ? 3.4 : 2.6),
      Paint()
        ..shader = RadialGradient(
          colors: [
            (night ? const Color(0xFFFFF1C9) : const Color(0xFFFFE3A3)).withValues(alpha: 0.55),
            const Color(0x00FFFFFF),
          ],
        ).createShader(Rect.fromCircle(center: light, radius: radius * 3.4)),
    );
    canvas.drawCircle(light, radius, Paint()..color = night ? const Color(0xFFF6E7B8) : const Color(0xFFFFE08A));
    if (night) {
      canvas.drawCircle(light.translate(radius * 0.45, -radius * 0.2), radius * 0.9, Paint()..color = sky[0]);
    }

    // Far mountains, then nearer hills, each darker.
    _ridge(canvas, size, 0.58, 0.16, const Color(0x55301F3A), rand);
    _ridge(canvas, size, 0.7, 0.1, const Color(0x88402A2A), rand);

    switch (scene) {
      case 'sea':
        for (var i = 0; i < 4; i++) {
          final y = h * (0.78 + i * 0.06);
          final path = Path()..moveTo(0, y);
          for (var x = 0.0; x <= w; x += w / 12) {
            path.quadraticBezierTo(x + w / 24, y - 4, x + w / 12, y);
          }
          path
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close();
          canvas.drawPath(path, Paint()..color = Color.lerp(const Color(0xFF2E5B80), const Color(0xFF0E2238), i / 3)!);
        }
      case 'city':
        _land(canvas, size, 0.82, const Color(0xFF3A2620));
        final house = Paint()..color = const Color(0xFF4A3026);
        var x = w * 0.05;
        while (x < w * 0.95) {
          final bw = w * (0.05 + rand.nextDouble() * 0.06);
          final bh = h * (0.08 + rand.nextDouble() * 0.12);
          canvas.drawRect(Rect.fromLTWH(x, h * 0.84 - bh, bw, bh + 2), house);
          x += bw + w * 0.01;
        }
        _palm(canvas, Offset(w * 0.12, h * 0.86), h * 0.3);
      case 'battle':
        _land(canvas, size, 0.84, const Color(0xFF2B1A16));
        final pole = Paint()
          ..color = const Color(0xFF1A100E)
          ..strokeWidth = 2;
        for (final f in [0.2, 0.32, 0.78]) {
          final base = Offset(w * f, h * 0.86);
          canvas.drawLine(base, base.translate(0, -h * 0.32), pole);
          canvas.drawPath(
            Path()
              ..moveTo(base.dx, base.dy - h * 0.32)
              ..lineTo(base.dx + w * 0.07, base.dy - h * 0.28)
              ..lineTo(base.dx, base.dy - h * 0.24)
              ..close(),
            Paint()..color = const Color(0xFF23452F),
          );
        }
      default:
        _land(canvas, size, 0.84, night ? const Color(0xFF0B1020) : const Color(0xFF6B4226));
        _palm(canvas, Offset(w * 0.14, h * 0.88), h * 0.34, night: night);
        _palm(canvas, Offset(w * 0.24, h * 0.9), h * 0.26, night: night);
        _palm(canvas, Offset(w * 0.88, h * 0.9), h * 0.3, night: night);
    }
  }

  void _ridge(Canvas canvas, Size size, double base, double height, Color color, math.Random rand) {
    final path = Path()..moveTo(0, size.height * base);
    for (var x = 0.0; x <= size.width; x += size.width / 6) {
      final peak = size.height * (base - height * (0.4 + rand.nextDouble() * 0.6));
      path.quadraticBezierTo(x + size.width / 12, peak, x + size.width / 6, size.height * base);
    }
    path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _land(Canvas canvas, Size size, double top, Color color) {
    final path = Path()
      ..moveTo(0, size.height * top)
      ..quadraticBezierTo(size.width * 0.5, size.height * (top - 0.06), size.width, size.height * top)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _palm(Canvas canvas, Offset foot, double height, {bool night = false}) {
    final color = night ? const Color(0xFF050814) : const Color(0xFF2A1A12);
    final trunk = Paint()
      ..color = color
      ..strokeWidth = height * 0.05
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final top = foot.translate(height * 0.08, -height);
    canvas.drawPath(
      Path()
        ..moveTo(foot.dx, foot.dy)
        ..quadraticBezierTo(foot.dx + height * 0.1, foot.dy - height * 0.5, top.dx, top.dy),
      trunk,
    );
    final leaf = Paint()..color = color;
    for (var i = 0; i < 7; i++) {
      final angle = -math.pi + i * math.pi / 6;
      final tip = top + Offset(math.cos(angle), math.sin(angle) * 0.6 + 0.35) * height * 0.42;
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo((top.dx + tip.dx) / 2, top.dy - height * 0.12, tip.dx, tip.dy)
          ..quadraticBezierTo((top.dx + tip.dx) / 2, top.dy - height * 0.04, top.dx, top.dy),
        leaf,
      );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene || old.glow != glow;
}

/// The keys of stories already opened, so the day's story is a new one.
final openedStoriesProvider = FutureProvider.autoDispose<Set<String>>((ref) async {
  final store = ref.read(storeProvider);
  final rows = await store.eventsRefsSince('sahaba_heard', store.now.subtract(const Duration(days: 365)));
  return rows.toSet();
});

/// Today's story and whether the reader finished it. The pick is kept for the
/// whole day, so opening it does not swap it for another; tomorrow brings one
/// not read yet.
final storyTodayProvider = FutureProvider.autoDispose<(Json, bool)?>((ref) async {
  ref.watch(revisionProvider);
  final stories = await ref.watch(sahabaProvider.future);
  if (stories.isEmpty) return null;
  final store = ref.read(storeProvider);
  final today = dateKey(store.now);
  final saved = await store.jsonSetting('story_today');
  if (saved['d'] == today) {
    final kept = stories.where((c) => c['key'] == saved['key']).firstOrNull;
    if (kept != null) return (kept, saved['done'] == true);
  }
  final opened = await ref.read(openedStoriesProvider.future);
  final fresh = [
    for (final c in stories)
      if (!opened.contains(c['key'])) c,
  ];
  final pool = fresh.isEmpty ? stories : fresh;
  final day = DateTime(store.now.year, store.now.month, store.now.day).difference(DateTime(2026)).inDays;
  final pick = pool[(day * 7919) % pool.length];
  await store.setJsonSetting('story_today', {'d': today, 'key': pick['key'], 'done': false});
  return (pick, false);
});

/// Marks today's story as read, so the card says so and tomorrow moves on.
Future<void> finishStoryToday(WidgetRef ref) async {
  final store = ref.read(storeProvider);
  final saved = await store.jsonSetting('story_today');
  await store.setJsonSetting('story_today', {...saved, 'done': true});
}

/// "عايز تعرف أكتر عن أبو بكر؟": the day's story with its picture, opened in
/// its own page; once read, it says so until tomorrow's.
class StoryInviteCard extends ConsumerWidget {
  const StoryInviteCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final today = ref.watch(storyTodayProvider).valueOrNull;
    if (today == null) return const SizedBox.shrink();
    final (c, done) = today;
    final invite = switch (c['group']) {
      'battles' => l.inviteBattle(c['name'] as String),
      'prophets' || 'figures' => l.inviteProphet(c['name'] as String),
      _ => l.inviteKnowMore(((c['aka'] as List?)?.cast<String>().firstOrNull ?? c['name']) as String),
    };
    return Pressable(
      onTap: () => context.push(done ? '/stories' : '/sahaba/${c['key']}?today=1'),
      semanticLabel: invite,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14.u),
        child: SizedBox(
          height: 104.u,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SceneArt(c['scene'] as String),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerEnd,
                    end: AlignmentDirectional.centerStart,
                    colors: [Color(0x330B1424), Color(0xE60B1424)],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12.u, vertical: 10.u),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        if (done) ...[Icon(Ic.check, size: 11.u, color: const Color(0xFFE9C46A)), SizedBox(width: 3.u)],
                        Text(
                          done ? l.storyTodayDone : l.inviteToday,
                          style: TextStyle(
                            fontSize: 8.5.u,
                            color: const Color(0xFFE9C46A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 3.u),
                    Text(
                      done ? l.storyTodayDoneTitle(c['name'] as String) : invite,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.naskh,
                        fontSize: 13.u,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFFF7E8),
                      ),
                    ),
                    SizedBox(height: 3.u),
                    Text(
                      done ? l.storyTodayTomorrow : c['line'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.u, color: const Color(0xE6FFF7E8)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
