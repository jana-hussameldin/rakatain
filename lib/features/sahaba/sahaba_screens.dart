import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart' show Json;
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// The companions' stories: each a few stations, every one resting on a sound
/// hadith or a verse, read aloud one after another.
final sahabaProvider = FutureProvider<List<Json>>(
  (ref) async =>
      (jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/sahaba.json')) as List).cast<Json>(),
);

/// About half a minute a station at the reading pace used.
String _length(BuildContext context, Json c) {
  final words = [
    for (final s in (c['stations'] as List).cast<Json>()) (s['text'] as String).split(' ').length,
  ].fold(0, (a, b) => a + b);
  final seconds = (words / 2.1).round();
  return '${toArabicDigits(seconds ~/ 60)}:${toArabicDigits((seconds % 60).toString().padLeft(2, '0'))}';
}

/// What the voice reads: the honorific in words, since a voice skips the sign.
String spoken(String text) => text.replaceAll('ﷺ', 'صلى الله عليه وسلم');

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
  static const _groups = ['sahaba', 'women', 'quran'];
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
        Segmented(
          items: [l.groupSahaba, l.groupWomen, l.groupQuranWomen],
          selected: _group,
          onChanged: (v) => setState(() => _group = v),
        ),
        Muted(switch (_group) {
          1 => l.groupWomenIntro,
          2 => l.groupQuranWomenIntro,
          _ => l.sahabaIntro,
        }, size: 9.8),
        for (final c in shown) _CompanionCard(c),
        Muted(l.noDepiction, center: true, size: 8.8),
      ],
    );
  }
}

class _CompanionCard extends StatelessWidget {
  const _CompanionCard(this.c);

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
                        _Chip(_length(context, c)),
                        SizedBox(width: 4.u),
                        _Chip(
                          counted(
                            stations,
                            one: l.stationOne,
                            two: l.stationTwo,
                            few: l.stationFew,
                            many: l.stationMany,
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
                              Icon(Ic.play, size: 10.u, color: const Color(0xFF2A1F0A)),
                              SizedBox(width: 3.u),
                              Text(
                                l.sahabaListen,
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

/// One companion's story: the stations read aloud in turn, the one being read
/// lit, and the source of each under it.
class CompanionStoryScreen extends ConsumerStatefulWidget {
  const CompanionStoryScreen({required this.id, super.key});

  final String id;

  @override
  ConsumerState<CompanionStoryScreen> createState() => _CompanionStoryScreenState();
}

class _CompanionStoryScreenState extends ConsumerState<CompanionStoryScreen> {
  int _at = 0;
  bool _playing = false;

  /// Bumped on every stop, so a reading already under way knows to end.
  int _run = 0;

  @override
  void dispose() {
    _run++;
    unawaited(ref.read(voiceServiceProvider).stop());
    super.dispose();
  }

  Future<void> _play(List<Json> stations, {int? from}) async {
    // Nothing is awaited before the first sentence is spoken: the iPhone's
    // browser only lets speech start straight from the tap.
    final run = ++_run;
    final voice = ref.read(voiceServiceProvider);
    setState(() {
      _playing = true;
      if (from != null) _at = from;
    });
    for (var i = _at; i < stations.length; i++) {
      if (!mounted || run != _run) return;
      setState(() => _at = i);
      final s = stations[i];
      await voice.speak(spoken('${s['t']}. ${s['text']}'));
      if (!mounted || run != _run) return;
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (!mounted || run != _run) return;
    setState(() => _playing = false);
    await ref.read(storeProvider).logEvent('sahaba_heard', ref: widget.id);
  }

  Future<void> _pause() async {
    _run++;
    await ref.read(voiceServiceProvider).stop();
    if (mounted) setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final list = ref.watch(sahabaProvider).valueOrNull;
    final c = list?.where((e) => e['key'] == widget.id).firstOrNull;
    if (c == null) {
      return AppScreen(
        title: l.sahabaTitle,
        children: [if (list == null) const VerseLoader() else EmptyNote(l.sahabaMissing, icon: Ic.bookOpen)],
      );
    }
    // Who they were comes first, read aloud like the stations after it.
    final stations = [
      if (c['about'] case final String about) {'t': whoTitle(context, c), 'text': about, 'src': c['aboutSrc'] ?? ''},
      ...(c['stations'] as List).cast<Json>(),
    ];
    return AppScreen(
      title: c['name'] as String,
      footer: AppButton(
        _playing ? l.sahabaPause : (_at == 0 ? l.sahabaListen : l.sahabaResume),
        icon: _playing ? Ic.pause : Ic.play,
        onTap: () => _playing ? _pause() : _play(stations),
      ),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16.u),
          child: SizedBox(
            height: 120.u,
            child: SceneArt(c['scene'] as String, glow: _playing),
          ),
        ),
        Text(
          c['line'] as String,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5.u, height: 1.7),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(4.u),
          child: LinearProgressIndicator(
            value: (_at + (_playing ? 0.5 : 0)) / stations.length,
            minHeight: 4.u,
            backgroundColor: context.tone.line,
            color: context.tone.pine,
          ),
        ),
        for (final (i, s) in stations.indexed)
          AppCard(
            onTap: () => _play(stations, from: i),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 20.u,
                      height: 20.u,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _at && _playing ? context.tone.pine : context.tone.line,
                      ),
                      child: Text(
                        toArabicDigits(i + 1),
                        style: TextStyle(
                          fontSize: 8.5.u,
                          fontWeight: FontWeight.w700,
                          color: i == _at && _playing ? const Color(0xFFFFFFFF) : context.tone.ink,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.u),
                    Expanded(child: Heading(s['t'] as String, size: 10.5)),
                    if (i == _at && _playing) Icon(Ic.volume2, size: 12.u, color: context.tone.pine),
                  ],
                ),
                SizedBox(height: 5.u),
                Text(s['text'] as String, style: TextStyle(fontSize: 10.u, height: 1.8)),
                if (s['ayah'] case [final int surah, final int from, final int to]) ...[
                  SizedBox(height: 6.u),
                  Pressable(
                    onTap: () async {
                      await _pause();
                      if (!context.mounted) return;
                      await ref.read(quranAudioProvider).playRange(context, surah, from, to);
                    },
                    child: AyahCard(surah: surah, ayah: from, to: to == from ? null : to, size: 12),
                  ),
                ],
                SizedBox(height: 4.u),
                Muted(l.sahabaSource(s['src'] as String), size: 8.5),
              ],
            ),
          ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(l.sahabaLesson, size: 10.5),
              SizedBox(height: 3.u),
              Text(c['lesson'] as String, style: TextStyle(fontSize: 10.u, height: 1.7)),
            ],
          ),
        ),
        Muted(l.sahabaVoiceNote, size: 8.5, center: true),
      ],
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
  Widget build(BuildContext context) => CustomPaint(painter: _ScenePainter(scene, glow: glow));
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
