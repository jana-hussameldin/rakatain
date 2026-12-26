import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart' show Json;
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/kid/kid_learn.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// Games, Rafiq's answers and the pictures they use, all bundled: nothing on
/// the children's side asks the network for anything but verse audio.
final kidPlayProvider = FutureProvider<Json>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/kid_play.json');
  return jsonDecode(raw) as Json;
});

final _kidProvider = FutureProvider.autoDispose<Profile?>((ref) async {
  ref.watch(revisionProvider);
  final p = await ref.read(storeProvider).activeProfile();
  return p != null && p.isChild ? p : null;
});

/// The surahs the verse game draws from: al-Fatiha and the whole of Juz Amma.
final kidSurahs = [1, for (var s = 78; s <= 114; s++) s];

/// What each game has already shown, by game, so a child meets new questions
/// day after day before any comes back. Kept on the device.
final _kidSeenProvider = FutureProvider<Map<String, Set<String>>>((ref) async {
  final raw = await ref.read(storeProvider).setting('kid_seen');
  if (raw == null) return {};
  try {
    return {
      for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
        e.key: (e.value as List).cast<String>().toSet(),
    };
  } on Object {
    return {};
  }
});

/// Rafiq in a child's colours: sky blue for a boy, pink for a girl.
Color kidRafiqColor(Profile? p) => (p?.isFemale ?? false) ? const Color(0xFFE48FA9) : const Color(0xFF4FA9C4);

class _Game {
  const _Game(this.id, this.art, this.tone, {this.minAge = 0});

  final String id;
  final String art;
  final Color tone;
  final int minAge;
}

const _games = [
  _Game('ayah', 'book', AppColors.kidLeaf, minAge: 5),
  _Game('shadow', 'whale', AppColors.kidSky),
  _Game('memory', 'star', AppColors.kidSun),
  _Game('manners', 'heart', AppColors.kidPink, minAge: 5),
  _Game('truefalse', 'scale', AppColors.kidSky, minAge: 5),
  _Game('quiz', 'speech', AppColors.kidSun, minAge: 6),
  _Game('order', 'path', AppColors.kidCoral, minAge: 6),
];

String _gameTitle(BuildContext context, String id) => switch (id) {
  'ayah' => context.l.kidGameAyah,
  'shadow' => context.l.kidGameShadow,
  'memory' => context.l.kidGameMemory,
  'manners' => context.l.kidGameManners,
  'truefalse' => context.l.kidGameTrueFalse,
  'quiz' => context.l.kidGameQuiz,
  _ => context.l.kidGameOrder,
};

String _gameSub(BuildContext context, String id) => switch (id) {
  'ayah' => context.l.kidGameAyahSub,
  'shadow' => context.l.kidGameShadowSub,
  'memory' => context.l.kidGameMemorySub,
  'manners' => context.l.kidGameMannersSub,
  'truefalse' => context.l.kidGameTrueFalseSub,
  'quiz' => context.l.kidGameQuizSub,
  _ => context.l.kidGameOrderSub,
};

TextStyle _kidStyle(double size, {bool bold = false, Color color = AppColors.kidPlum}) => TextStyle(
  fontFamily: AppFonts.kid,
  fontSize: size.u,
  height: 1.5,
  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
  color: color,
);

/// A soft, rounded tile that grows a little when pressed.
class KidTile extends StatelessWidget {
  const KidTile({required this.child, this.color = Colors.white, this.onTap, this.border, super.key});

  final Widget child;
  final Color color;
  final Color? border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: EdgeInsets.all(10.u),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20.u),
        border: Border.all(color: border ?? Colors.white, width: 2.5),
        boxShadow: [BoxShadow(color: AppColors.kidPlum.withValues(alpha: 0.08), offset: Offset(0, 3.u))],
      ),
      child: child,
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

/// The play tab: Rafiq to ask, and the games that fit the child's age.
class KidPlayTab extends ConsumerWidget {
  const KidPlayTab({required this.profile, super.key});

  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final age = profile.birthYear == null ? 7 : profile.ageOn(DateTime.now());
    final games = [
      for (final g in _games)
        if (age >= g.minAge) g,
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(12.u, 8.u, 12.u, 16.u),
      children: [
        Text(l.kidTabPlay, textAlign: TextAlign.center, style: _kidStyle(17, bold: true)),
        SizedBox(height: 8.u),
        Reveal(
          child: KidTile(
            color: AppColors.kidSky,
            onTap: () => context.push('/kid/rafiq'),
            child: Row(
              children: [
                RafiqBot(size: 58.u, kid: kidRafiqColor(profile)),
                SizedBox(width: 8.u),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.kidAskRafiq, style: _kidStyle(14, bold: true)),
                      Text(l.kidAskRafiqSub, style: _kidStyle(10, color: AppColors.kidMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 14.u),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12.u,
          crossAxisSpacing: 12.u,
          childAspectRatio: 0.8,
          children: [
            for (final (i, g) in games.indexed)
              Reveal(
                index: i + 1,
                child: KidTile(
                  color: g.tone,
                  onTap: () => context.push('/kid/play/${g.id}'),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      KidArt(g.art, size: 52),
                      SizedBox(height: 8.u),
                      Text(_gameTitle(context, g.id), textAlign: TextAlign.center, style: _kidStyle(12.5, bold: true)),
                      SizedBox(height: 3.u),
                      Text(
                        _gameSub(context, g.id),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _kidStyle(9, color: AppColors.kidPlum.withValues(alpha: 0.75)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A gentle, endless bob that makes a picture feel alive.
class _Bounce extends StatefulWidget {
  const _Bounce({required this.child});

  final Widget child;

  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) =>
        Transform.translate(offset: Offset(0, -4 * Curves.easeInOut.transform(_c.value)), child: child),
    child: widget.child,
  );
}

/// The frame every game shares: a title, a row of round dots for progress and
/// the confetti when a round is won.
class _GameFrame extends StatelessWidget {
  const _GameFrame({
    required this.title,
    required this.round,
    required this.rounds,
    required this.child,
    required this.profile,
    this.party = 0,
  });

  final String title;
  final int round;
  final int rounds;
  final Widget child;
  final Profile? profile;

  /// Bumped on each win so the confetti plays again.
  final int party;

  @override
  Widget build(BuildContext context) {
    final girl = profile?.isFemale ?? false;
    return Scaffold(
      backgroundColor: girl ? AppColors.kidGirlBackground : AppColors.kidBackground,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(8.u, 6.u, 8.u, 4.u),
                  child: Row(
                    children: [
                      Pressable(
                        onTap: () => context.pop(),
                        semanticLabel: context.l.back,
                        child: Container(
                          width: 34.u,
                          height: 34.u,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: Icon(Ic.chevronRight, size: 18.u, color: AppColors.kidPlum),
                        ),
                      ),
                      Expanded(
                        child: Text(title, textAlign: TextAlign.center, style: _kidStyle(15, bold: true)),
                      ),
                      SizedBox(width: 34.u),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < rounds; i++)
                      AnimatedContainer(
                        duration: Motion.medium,
                        margin: EdgeInsets.symmetric(horizontal: 3.u),
                        width: i == round ? 18.u : 9.u,
                        height: 9.u,
                        decoration: BoxDecoration(
                          color: i < round ? AppColors.kidLeaf : (i == round ? AppColors.kidSun : Colors.white),
                          borderRadius: BorderRadius.circular(5.u),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 8.u),
                Expanded(child: child),
              ],
            ),
            if (party > 0) IgnorePointer(child: Confetti(key: ValueKey(party))),
          ],
        ),
      ),
    );
  }
}

/// A short burst of coloured stars and dots, drawn once and gone.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  final _seed = math.Random().nextInt(1 << 20);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_c.value, _seed)),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.seed);

  final double t;
  final int seed;

  static const _colors = [
    AppColors.kidSun,
    AppColors.kidPink,
    AppColors.kidLeaf,
    AppColors.kidCoral,
    Color(0xFF7FC8E0),
    Color(0xFFB79CF0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final r = math.Random(seed);
    final paint = Paint();
    final fade = t < 0.75 ? 1.0 : (1 - t) / 0.25;
    for (var i = 0; i < 46; i++) {
      final angle = -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.3;
      final speed = 0.45 + r.nextDouble() * 0.55;
      final origin = Offset(size.width / 2, size.height * 0.55);
      final dx = math.cos(angle) * speed * size.width * 0.6 * t;
      final dy = math.sin(angle) * speed * size.height * 0.55 * t + 0.6 * size.height * t * t;
      final p = origin + Offset(dx, dy);
      paint.color = _colors[i % _colors.length].withValues(alpha: fade);
      final s = 4.0 + r.nextDouble() * 5;
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(t * 6 + i);
      if (i.isEven) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: s, height: s * 1.6),
            const Radius.circular(2),
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, s / 2, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// Praise for a win, said to a boy or a girl.
String kidBravo(BuildContext context, Profile? p) {
  final name = p?.name ?? '';
  return (p?.isFemale ?? false) ? context.l.kidBravoGirl(name) : context.l.kidBravoBoy(name);
}

/// One star a day for each game finished.
Future<void> _awardGame(WidgetRef ref, Profile? p, String game) async {
  if (p == null) return;
  final store = ref.read(storeProvider);
  final key = 'game:$game:${dateKey(store.now)}';
  final done = (await store.kidProgress(p.id)).any((r) => r['ref'] == key);
  if (!done) await store.addKidStars(p.id, 'game', key);
}

/// The end of a game: Rafiq cheering, the star, and another go.
class _GameDone extends StatelessWidget {
  const _GameDone({required this.profile, required this.onAgain});

  final Profile? profile;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(16.u),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: RafiqBot(size: 110.u, kid: kidRafiqColor(profile), mood: RafiqMood.greeting),
        ),
        SizedBox(height: 10.u),
        Text(kidBravo(context, profile), textAlign: TextAlign.center, style: _kidStyle(18, bold: true)),
        SizedBox(height: 4.u),
        Text(
          context.l.kidGameStar,
          textAlign: TextAlign.center,
          style: _kidStyle(12, color: AppColors.kidMuted),
        ),
        SizedBox(height: 6.u),
        Center(
          child: Icon(Ic.star, size: 44.u, color: AppColors.kidSun),
        ),
        SizedBox(height: 14.u),
        KidButton(context.l.kidPlayAgain, icon: Ic.rotateCw, tone: KidTone.leaf, onTap: onAgain),
        SizedBox(height: 7.u),
        KidButton(context.l.back, tone: KidTone.sky, onTap: () => context.pop()),
      ],
    ),
  );
}

/// Opens the game named in the address.
class KidGameScreen extends ConsumerWidget {
  const KidGameScreen({required this.game, super.key});

  final String game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Every round needs the pictures and riddles, so nothing is shown half
    // loaded: the game starts once they are in.
    final ready =
        ref.watch(kidPlayProvider).hasValue &&
        ref.watch(kidTalesProvider).hasValue &&
        ref.watch(_kidSeenProvider).hasValue;
    if (!ready) {
      return const Scaffold(
        backgroundColor: AppColors.kidBackground,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return switch (game) {
      'ayah' => const _AyahGame(),
      'shadow' => const _ShadowGame(),
      'memory' => const _MemoryGame(),
      'manners' => const _MannersGame(),
      'truefalse' => const _TrueFalseGame(),
      'quiz' => const _QuizGame(),
      _ => const _OrderGame(),
    };
  }
}

/// Shared round-keeping for the games: which round, a celebration on a win,
/// and the end screen after the last.
mixin _Rounds<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final random = math.Random();
  int round = 0;
  int party = 0;
  bool locked = false;

  int get rounds;
  String get gameId;
  void setUp();

  Profile? get profile => ref.watch(_kidProvider).valueOrNull;

  @override
  void initState() {
    super.initState();
    setUp();
  }

  /// A right answer: confetti, a moment to enjoy it, then the next round.
  /// With [hold], the round waits on the child: its lesson stays on screen
  /// until they have read it and tap [next].
  Future<void> win({bool hold = false}) async {
    if (locked) return;
    setState(() {
      locked = true;
      party++;
    });
    if (hold) return;
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    if (mounted) next();
  }

  void next() {
    if (!locked) return;
    setState(() {
      round++;
      locked = false;
      if (round < rounds) setUp();
    });
    if (round == rounds) unawaited(_awardGame(ref, ref.read(_kidProvider).valueOrNull, gameId));
  }

  /// [count] items for a game, those this child has not met yet first. Once
  /// every item was shown, the game starts over from all of them.
  List<E> freshDeck<E>(List<E> all, int count, String Function(E) id) {
    final memory = ref.read(_kidSeenProvider).valueOrNull;
    final seen = memory == null ? <String>{} : memory.putIfAbsent(gameId, () => <String>{});
    var fresh = all.where((x) => !seen.contains(id(x))).toList();
    if (fresh.length < count) {
      seen.clear();
      fresh = List.of(all);
    }
    final deck = (fresh..shuffle(random)).take(count).toList();
    seen.addAll(deck.map(id));
    if (memory != null) {
      unawaited(
        ref
            .read(storeProvider)
            .setSetting('kid_seen', jsonEncode({for (final e in memory.entries) e.key: e.value.toList()})),
      );
    }
    return deck;
  }

  /// The lesson of a right answer, kept until the child taps on.
  Widget lesson(String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KidTile(
        color: AppColors.kidSun,
        child: Text(text, style: _kidStyle(13, bold: true)),
      ),
      SizedBox(height: 8.u),
      KidButton(context.l.kidGameNext, icon: Ic.chevronLeft, tone: KidTone.leaf, onTap: next),
      SizedBox(height: 12.u),
    ],
  );

  void again() => setState(() {
    round = 0;
    setUp();
  });

  Widget frame(String title, Widget body) => _GameFrame(
    title: title,
    round: round,
    rounds: rounds,
    profile: profile,
    party: party,
    child: round >= rounds ? _GameDone(profile: profile, onAgain: again) : body,
  );
}

/// A choice a child taps; it turns green when right and shakes off when not.
class _Choice extends StatefulWidget {
  const _Choice({required this.child, required this.right, required this.onRight});

  final Widget child;
  final bool right;
  final VoidCallback onRight;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool? _picked;

  @override
  void didUpdateWidget(_Choice old) {
    super.didUpdateWidget(old);
    if (old.child.key != widget.child.key) _picked = null;
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _shake,
    builder: (_, child) =>
        Transform.translate(offset: Offset(math.sin(_shake.value * math.pi * 6) * 7, 0), child: child),
    child: KidTile(
      color: _picked == true ? AppColors.kidLeaf : (_picked == false ? const Color(0xFFFFE1D8) : Colors.white),
      border: _picked == true ? AppColors.kidLeafShade : null,
      onTap: () {
        setState(() => _picked = widget.right);
        if (widget.right) {
          widget.onRight();
        } else {
          _shake.forward(from: 0);
        }
      },
      child: widget.child,
    ),
  );
}

// كمّل الآية ---------------------------------------------------------------

class _AyahGame extends ConsumerStatefulWidget {
  const _AyahGame();

  @override
  ConsumerState<_AyahGame> createState() => _AyahGameState();
}

class _AyahGameState extends ConsumerState<_AyahGame> with _Rounds {
  late int _surah;
  late int _ayah;
  late List<String> _words;
  late int _hidden;
  late List<String> _options;

  @override
  int get rounds => 5;

  @override
  String get gameId => 'ayah';

  @override
  void setUp() {
    final quran = ref.read(contentProvider).quran;
    for (var tries = 0; tries < 40; tries++) {
      final s = kidSurahs[random.nextInt(kidSurahs.length)];
      final a = 1 + random.nextInt(quran.surah(s).count);
      final words = quran.ayah(s, a).split(' ');
      if (words.length < 3 || words.length > 9) continue;
      final pool = {
        for (var x = 1; x <= quran.surah(s).count; x++) ...quran.ayah(s, x).split(' '),
      }.where((w) => w.length > 1).toList();
      final hidden = 1 + random.nextInt(words.length - 1);
      final others =
          (pool
                ..remove(words[hidden])
                ..shuffle(random))
              .take(2)
              .toList();
      if (others.length < 2) continue;
      _surah = s;
      _ayah = a;
      _words = words;
      _hidden = hidden;
      _options = [words[hidden], ...others]..shuffle(random);
      return;
    }
    _surah = 112;
    _ayah = 1;
    _words = quran.ayah(112, 1).split(' ');
    _hidden = _words.length - 1;
    _options = [_words.last, ..._words.take(2)]..shuffle(random);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final quran = ref.watch(contentProvider).quran;
    final shown = [for (final (i, w) in _words.indexed) i == _hidden ? (locked ? w : '⋯⋯') : w].join(' ');
    return frame(
      l.kidGameAyah,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 14.u),
        children: [
          Text(l.kidAyahAsk(quran.surah(_surah).name), textAlign: TextAlign.center, style: _kidStyle(12)),
          SizedBox(height: 8.u),
          KidTile(
            child: Column(
              children: [
                QuranText(shown, size: 17),
                SizedBox(height: 6.u),
                KidButton(
                  l.kidListenAyah,
                  icon: Ic.volume2,
                  tone: KidTone.sky,
                  onTap: () => ref.read(quranAudioProvider).playAyah(context, _surah, _ayah),
                ),
              ],
            ),
          ),
          SizedBox(height: 10.u),
          for (final o in _options) ...[
            _Choice(
              right: o == _words[_hidden],
              onRight: () {
                unawaited(ref.read(quranAudioProvider).playAyah(context, _surah, _ayah));
                unawaited(win());
              },
              child: QuranText(o, key: ValueKey('$round$o'), size: 16),
            ),
            SizedBox(height: 7.u),
          ],
        ],
      ),
    );
  }
}

// طابق الظل ----------------------------------------------------------------

class _ShadowGame extends ConsumerStatefulWidget {
  const _ShadowGame();

  @override
  ConsumerState<_ShadowGame> createState() => _ShadowGameState();
}

class _ShadowGameState extends ConsumerState<_ShadowGame> with _Rounds {
  List<Json> _deck = const [];
  List<Json> _options = const [];

  Json get _target => _deck[round % _deck.length];

  @override
  int get rounds => 5;

  @override
  String get gameId => 'riddle';

  @override
  void setUp() {
    final all = ((ref.read(kidPlayProvider).valueOrNull?['riddles'] as List?) ?? const []).cast<Json>();
    if (all.length < 3) return;
    if (round == 0) _deck = freshDeck(all, rounds, (r) => r['name'] as String);
    // Each choice shows its own picture, so no two choices share one.
    final arts = {_target['art']};
    final others = <Json>[];
    for (final r in List.of(all)..shuffle(random)) {
      if (others.length == 2) break;
      if (arts.add(r['art'])) others.add(r);
    }
    _options = [_target, ...others]..shuffle(random);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_deck.isEmpty) return frame(l.kidGameShadow, const Center(child: CircularProgressIndicator()));
    final t = _target;
    return frame(
      l.kidGameShadow,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 14.u),
        children: [
          KidTile(
            color: AppColors.kidSky,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RafiqBot(size: 50.u, kid: kidRafiqColor(profile)),
                SizedBox(width: 10.u),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.kidRiddleSays, style: _kidStyle(10, color: AppColors.kidMuted)),
                      SizedBox(height: 4.u),
                      Text(t['clue'] as String, style: _kidStyle(14, bold: true)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 14.u),
          Text(l.kidRiddleAsk, textAlign: TextAlign.center, style: _kidStyle(12)),
          SizedBox(height: 10.u),
          Row(
            children: [
              for (final (i, o) in _options.indexed) ...[
                if (i > 0) SizedBox(width: 10.u),
                Expanded(
                  child: _Choice(
                    right: o == t,
                    onRight: win,
                    child: Column(
                      key: ValueKey('$round${o['art']}'),
                      children: [
                        KidArt(o['art'] as String, size: 64),
                        SizedBox(height: 6.u),
                        Text(
                          o['name'] as String,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: _kidStyle(10.5, bold: true),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (locked) ...[
            SizedBox(height: 14.u),
            Text(l.kidRiddleRight(t['name'] as String), textAlign: TextAlign.center, style: _kidStyle(16, bold: true)),
          ],
        ],
      ),
    );
  }
}

// كروت الذاكرة -------------------------------------------------------------

class _MemoryGame extends ConsumerStatefulWidget {
  const _MemoryGame();

  @override
  ConsumerState<_MemoryGame> createState() => _MemoryGameState();
}

class _MemoryGameState extends ConsumerState<_MemoryGame> with _Rounds {
  List<List<String>> _cards = const [];
  final Set<int> _open = {};
  final Set<int> _matched = {};

  @override
  int get rounds => 2;

  @override
  String get gameId => 'memory';

  @override
  void setUp() {
    final all = ref.read(kidPlayProvider).valueOrNull;
    if (all == null) {
      unawaited(ref.read(kidPlayProvider.future).then((_) => mounted ? setState(setUp) : null));
      return;
    }
    final p = ref.read(_kidProvider).valueOrNull;
    final age = p?.birthYear == null ? 7 : p!.ageOn(DateTime.now());
    final pairs = age < 5 ? 3 : (age < 8 ? 4 : 6);
    final pictures = [for (final x in all['memory'] as List) (x as List).cast<String>()]..shuffle(random);
    _cards = [...pictures.take(pairs), ...pictures.take(pairs)]..shuffle(random);
    _open.clear();
    _matched.clear();
  }

  Future<void> _flip(int i) async {
    if (locked || _open.contains(i) || _matched.contains(i) || _open.length == 2) return;
    setState(() => _open.add(i));
    if (_open.length < 2) return;
    final [a, b] = _open.toList();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      if (_cards[a][0] == _cards[b][0]) _matched.addAll([a, b]);
      _open.clear();
    });
    if (_matched.length == _cards.length) unawaited(win());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_cards.isEmpty) return frame(l.kidGameMemory, const Center(child: CircularProgressIndicator()));
    final columns = _cards.length > 8 ? 4 : 3;
    return frame(
      l.kidGameMemory,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 12.u),
        children: [
          Text(l.kidMemoryAsk, textAlign: TextAlign.center, style: _kidStyle(12)),
          SizedBox(height: 8.u),
          GridView.count(
            crossAxisCount: columns,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 7.u,
            crossAxisSpacing: 7.u,
            childAspectRatio: 0.85,
            children: [
              for (final (i, c) in _cards.indexed)
                Pressable(
                  onTap: () => _flip(i),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                    child: _open.contains(i) || _matched.contains(i)
                        ? Container(
                            key: ValueKey('f$i'),
                            decoration: BoxDecoration(
                              color: _matched.contains(i) ? AppColors.kidLeaf : Colors.white,
                              borderRadius: BorderRadius.circular(16.u),
                            ),
                            padding: EdgeInsets.all(5.u),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                KidArt(c[0], size: 44),
                                Text(c[1], textAlign: TextAlign.center, maxLines: 2, style: _kidStyle(8, bold: true)),
                              ],
                            ),
                          )
                        : Container(
                            key: ValueKey('b$i'),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Color(0xFF7FC8E0), Color(0xFFB79CF0)]),
                              borderRadius: BorderRadius.circular(16.u),
                            ),
                            child: Center(
                              child: Icon(Ic.star, size: 26.u, color: Colors.white),
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// المواقف ------------------------------------------------------------------

class _MannersGame extends ConsumerStatefulWidget {
  const _MannersGame();

  @override
  ConsumerState<_MannersGame> createState() => _MannersGameState();
}

class _MannersGameState extends ConsumerState<_MannersGame> with _Rounds {
  List<Json> _deck = const [];
  List<String> _options = const [];

  @override
  int get rounds => 5;

  @override
  String get gameId => 'manners';

  @override
  void setUp() {
    final all = ref.read(kidPlayProvider).valueOrNull;
    if (all == null) {
      unawaited(ref.read(kidPlayProvider.future).then((_) => mounted ? setState(setUp) : null));
      return;
    }
    if (round == 0) _deck = freshDeck((all['manners'] as List).cast<Json>(), rounds, (m) => m['q'] as String);
    _options = (List.of((_deck[round]['o'] as List).cast<String>())..shuffle(random));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_deck.isEmpty) return frame(l.kidGameManners, const Center(child: CircularProgressIndicator()));
    final card = _deck[math.min(round, _deck.length - 1)];
    final right = (card['o'] as List)[card['a'] as int] as String;
    return frame(
      l.kidGameManners,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 14.u),
        children: [
          KidTile(
            color: AppColors.kidSky,
            child: Row(
              children: [
                RafiqBot(size: 50.u, kid: kidRafiqColor(profile), mood: RafiqMood.talking),
                SizedBox(width: 8.u),
                Expanded(child: Text(card['q'] as String, style: _kidStyle(13.5, bold: true))),
              ],
            ),
          ),
          SizedBox(height: 10.u),
          for (final o in _options) ...[
            _Choice(
              right: o == right,
              onRight: () => win(hold: true),
              child: Text(o, key: ValueKey('$round$o'), style: _kidStyle(12.5)),
            ),
            SizedBox(height: 7.u),
          ],
          if (locked) lesson(card['why'] as String),
        ],
      ),
    );
  }
}

// صح ولا غلط --------------------------------------------------------------

class _TrueFalseGame extends ConsumerStatefulWidget {
  const _TrueFalseGame();

  @override
  ConsumerState<_TrueFalseGame> createState() => _TrueFalseGameState();
}

class _TrueFalseGameState extends ConsumerState<_TrueFalseGame> with _Rounds {
  List<Json> _deck = const [];

  @override
  int get rounds => 5;

  @override
  String get gameId => 'truefalse';

  @override
  void setUp() {
    final all = ((ref.read(kidPlayProvider).valueOrNull?['truefalse'] as List?) ?? const []).cast<Json>();
    if (all.isEmpty) return;
    if (round == 0) _deck = freshDeck(all, rounds, (x) => x['s'] as String);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_deck.isEmpty) return frame(l.kidGameTrueFalse, const Center(child: CircularProgressIndicator()));
    final card = _deck[math.min(round, _deck.length - 1)];
    final truth = card['t'] as bool;
    return frame(
      l.kidGameTrueFalse,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 14.u),
        children: [
          KidTile(
            color: AppColors.kidSky,
            child: Row(
              children: [
                RafiqBot(size: 50.u, kid: kidRafiqColor(profile), mood: RafiqMood.talking),
                SizedBox(width: 8.u),
                Expanded(child: Text(card['s'] as String, style: _kidStyle(14, bold: true))),
              ],
            ),
          ),
          SizedBox(height: 12.u),
          Row(
            children: [
              for (final (i, answer) in [true, false].indexed) ...[
                if (i > 0) SizedBox(width: 10.u),
                Expanded(
                  child: _Choice(
                    right: answer == truth,
                    onRight: () => win(hold: true),
                    child: Column(
                      key: ValueKey('$round$answer'),
                      children: [
                        Icon(answer ? Ic.check : Ic.x, size: 30.u, color: AppColors.kidPlum),
                        SizedBox(height: 4.u),
                        Text(answer ? l.kidTrue : l.kidFalse, style: _kidStyle(15, bold: true)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: 12.u),
          if (locked) lesson(card['why'] as String),
        ],
      ),
    );
  }
}

// سؤال وجواب ---------------------------------------------------------------

class _QuizGame extends ConsumerStatefulWidget {
  const _QuizGame();

  @override
  ConsumerState<_QuizGame> createState() => _QuizGameState();
}

class _QuizGameState extends ConsumerState<_QuizGame> with _Rounds {
  List<Json> _deck = const [];
  List<String> _options = const [];

  @override
  int get rounds => 5;

  @override
  String get gameId => 'quiz';

  @override
  void setUp() {
    final all = ((ref.read(kidPlayProvider).valueOrNull?['quiz'] as List?) ?? const []).cast<Json>();
    if (all.isEmpty) return;
    if (round == 0) _deck = freshDeck(all, rounds, (x) => x['q'] as String);
    _options = List.of((_deck[round]['o'] as List).cast<String>())..shuffle(random);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_deck.isEmpty) return frame(l.kidGameQuiz, const Center(child: CircularProgressIndicator()));
    final card = _deck[math.min(round, _deck.length - 1)];
    final right = (card['o'] as List)[card['a'] as int] as String;
    return frame(
      l.kidGameQuiz,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 14.u),
        children: [
          KidTile(
            color: AppColors.kidSky,
            child: Row(
              children: [
                RafiqBot(size: 50.u, kid: kidRafiqColor(profile), mood: RafiqMood.talking),
                SizedBox(width: 8.u),
                Expanded(child: Text(card['q'] as String, style: _kidStyle(14, bold: true))),
              ],
            ),
          ),
          SizedBox(height: 10.u),
          for (final o in _options) ...[
            _Choice(
              right: o == right,
              onRight: () => win(hold: true),
              child: Text(o, key: ValueKey('$round$o'), style: _kidStyle(13)),
            ),
            SizedBox(height: 7.u),
          ],
          if (locked) lesson(card['why'] as String),
        ],
      ),
    );
  }
}

// رتّب القصة ---------------------------------------------------------------

class _OrderGame extends ConsumerStatefulWidget {
  const _OrderGame();

  @override
  ConsumerState<_OrderGame> createState() => _OrderGameState();
}

class _OrderGameState extends ConsumerState<_OrderGame> with _Rounds {
  List<KidTale> _tales = const [];
  List<String> _lines = const [];
  List<int> _shown = const [];
  String _art = 'book';
  int _next = 0;
  int? _wrong;

  @override
  int get rounds => 3;

  @override
  String get gameId => 'order';

  @override
  void setUp() {
    final tales = ref.read(kidTalesProvider).valueOrNull;
    if (tales == null) {
      unawaited(ref.read(kidTalesProvider.future).then((_) => mounted ? setState(setUp) : null));
      return;
    }
    if (round == 0) {
      final fit = tales.entries.where((e) => e.value.short.length >= 3 && e.value.short.length <= 5).toList();
      _tales = [for (final e in freshDeck(fit, rounds, (e) => e.key)) e.value];
    }
    final tale = _tales[round % _tales.length];
    _lines = tale.short;
    _art = tale.art;
    _shown = [for (var i = 0; i < _lines.length; i++) i]..shuffle(random);
    _next = 0;
    _wrong = null;
  }

  void _tap(int i) {
    if (locked || i < _next) return;
    if (i == _next) {
      setState(() {
        _next++;
        _wrong = null;
      });
      if (_next == _lines.length) unawaited(win());
    } else {
      setState(() => _wrong = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_lines.isEmpty) return frame(l.kidGameOrder, const Center(child: CircularProgressIndicator()));
    return frame(
      l.kidGameOrder,
      ListView(
        padding: EdgeInsets.symmetric(horizontal: 14.u),
        children: [
          Center(child: _Bounce(child: KidArt(_art, size: 80))),
          Text(l.kidOrderAsk, textAlign: TextAlign.center, style: _kidStyle(12)),
          SizedBox(height: 8.u),
          for (final i in _shown) ...[
            KidTile(
              color: i < _next ? AppColors.kidLeaf : (i == _wrong ? const Color(0xFFFFE1D8) : Colors.white),
              onTap: () => _tap(i),
              child: Row(
                children: [
                  Container(
                    width: 28.u,
                    height: 28.u,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i < _next ? Colors.white : AppColors.kidSun,
                      shape: BoxShape.circle,
                    ),
                    child: Text(i < _next ? '${i + 1}' : '؟', style: _kidStyle(12, bold: true)),
                  ),
                  SizedBox(width: 8.u),
                  Expanded(child: Text(_lines[i], style: _kidStyle(11.5))),
                ],
              ),
            ),
            SizedBox(height: 7.u),
          ],
        ],
      ),
    );
  }
}

// اسأل رفيق ----------------------------------------------------------------

/// Rafiq for children: questions to tap, never a box to type in, each answered
/// from a verse or a sound hadith shown with its source.
class KidRafiqScreen extends ConsumerStatefulWidget {
  const KidRafiqScreen({super.key});

  @override
  ConsumerState<KidRafiqScreen> createState() => _KidRafiqScreenState();
}

class _KidRafiqScreenState extends ConsumerState<KidRafiqScreen> {
  Json? _open;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final profile = ref.watch(_kidProvider).valueOrNull;
    final all = ref.watch(kidPlayProvider).valueOrNull;
    final questions = ((all?['rafiq'] as List?) ?? const []).cast<Json>();
    final quran = ref.watch(contentProvider).quran;
    final girl = profile?.isFemale ?? false;
    final open = _open;
    String? verse;
    if (open?['ayah'] case [final int s, final int a, final int from, final int? until]) {
      final words = quran.ayah(s, a).split(' ');
      verse = words.sublist(from, until).join(' ');
    }
    return Scaffold(
      backgroundColor: girl ? AppColors.kidGirlBackground : AppColors.kidBackground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(12.u, 6.u, 12.u, 16.u),
          children: [
            Row(
              children: [
                Pressable(
                  onTap: () => open == null ? context.pop() : setState(() => _open = null),
                  semanticLabel: l.back,
                  child: Container(
                    width: 34.u,
                    height: 34.u,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Icon(Ic.chevronRight, size: 18.u, color: AppColors.kidPlum),
                  ),
                ),
                Expanded(
                  child: Text(l.kidAskRafiq, textAlign: TextAlign.center, style: _kidStyle(15, bold: true)),
                ),
                SizedBox(width: 34.u),
              ],
            ),
            SizedBox(height: 6.u),
            Center(
              child: RafiqBot(
                size: 96.u,
                kid: kidRafiqColor(profile),
                mood: open == null ? RafiqMood.greeting : RafiqMood.talking,
              ),
            ),
            SizedBox(height: 6.u),
            AnimatedSwitcher(
              duration: Motion.medium,
              child: KidTile(
                key: ValueKey(open?['q']),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (open == null)
                      Text(
                        girl ? l.kidRafiqHelloGirl(profile?.name ?? '') : l.kidRafiqHelloBoy(profile?.name ?? ''),
                        style: _kidStyle(13, bold: true),
                      )
                    else ...[
                      Text(open['q'] as String, style: _kidStyle(11, color: AppColors.kidMuted)),
                      SizedBox(height: 3.u),
                      Text(open['a'] as String, style: _kidStyle(13.5, bold: true)),
                      if (verse != null) ...[
                        SizedBox(height: 7.u),
                        QuranText(verse, size: 16),
                        SizedBox(height: 4.u),
                        if (open['ayah'] case [final int s, final int a, ...])
                          Text(
                            context.ayahLabel(s, a),
                            textAlign: TextAlign.center,
                            style: _kidStyle(9, color: AppColors.kidMuted),
                          ),
                        SizedBox(height: 6.u),
                        if (open['ayah'] case [final int s, final int a, ...])
                          KidButton(
                            l.kidListenAyah,
                            icon: Ic.volume2,
                            tone: KidTone.sky,
                            onTap: () => ref.read(quranAudioProvider).playAyah(context, s, a),
                          ),
                      ],
                      if (open['hadith'] case {'text': final String text, 'src': final String src}) ...[
                        SizedBox(height: 7.u),
                        Text('«$text»', textAlign: TextAlign.center, style: _kidStyle(13, bold: true)),
                        Text(
                          src,
                          textAlign: TextAlign.center,
                          style: _kidStyle(9, color: AppColors.kidMuted),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(height: 10.u),
            Text(l.kidRafiqPick, style: _kidStyle(11, color: AppColors.kidMuted)),
            SizedBox(height: 6.u),
            Wrap(
              spacing: 7.u,
              runSpacing: 7.u,
              children: [
                for (final (i, q) in questions.indexed)
                  Pressable(
                    onTap: () => setState(() => _open = q),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 11.u, vertical: 8.u),
                      decoration: BoxDecoration(
                        color: [AppColors.kidSun, AppColors.kidSky, AppColors.kidLeaf, AppColors.kidPink][i % 4],
                        borderRadius: BorderRadius.circular(18.u),
                      ),
                      child: Text(q['q'] as String, style: _kidStyle(11, bold: true)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
