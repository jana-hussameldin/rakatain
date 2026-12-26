import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show AssetManifest;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart' show Json;
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/kid/kid_screens.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/rafiq/rafiq_stream.dart';

/// A multiple-choice question. The first option in the file is the right one;
/// [shuffled] mixes them so the answer is not always on top.
class KidQuiz {
  KidQuiz.fromJson(Map<String, dynamic> j)
    : question = j['q'] as String,
      options = (j['o'] as List).cast<String>(),
      answer = j['a'] as int;

  final String question;
  final List<String> options;
  final int answer;

  String get right => options[answer];

  List<String> shuffled(int seed) {
    final list = [...options];
    final turn = seed % list.length;
    return [...list.sublist(turn), ...list.sublist(0, turn)];
  }
}

/// A value for the day: a short story about two children, the verse or
/// authentic hadith behind it, something to do today and a question.
class KidValue {
  KidValue.fromJson(Map<String, dynamic> j)
    : key = j['key'] as String,
      name = j['name'] as String,
      hero = j['hero'] as String,
      art = j['art'] as String,
      story = (j['story'] as List).cast<String>(),
      task = j['task'] as String,
      quiz = KidQuiz.fromJson(j['quiz'] as Map<String, dynamic>),
      ayah = (j['ayah'] as List?)?.cast<int>(),
      hadith = j['hadith'] == null ? null : (j['hadith']['text'] as String, j['hadith']['src'] as String);

  final String key;
  final String name;
  final String hero;
  final String art;
  final List<String> story;
  final String task;
  final KidQuiz quiz;

  /// Surah, ayah and the word range shown: [s, a, from, until].
  final List<int>? ayah;
  final (String, String)? hadith;

  String get heroAvatar => hero == 'layla' ? 'girl_light_brown_plum' : 'boy_medium_black_teal';
}

/// The told version of a tale for children, read aloud by its recorded narrator.
/// Verses themselves are only ever played from a reciter.
class KidTale {
  KidTale.fromJson(Map<String, dynamic> j)
    : art = j['art'] as String,
      title = j['title'] as String? ?? '',
      tell = (j['tell'] as List).cast<String>(),
      words = [
        for (final w in ((j['words'] as List?) ?? const []).cast<Map<String, dynamic>>())
          (w['w'] as String, w['m'] as String),
      ],
      short = ((j['short'] ?? j['tell']) as List).cast<String>(),
      lesson = j['lesson'] as String,
      quiz = KidQuiz.fromJson(j['quiz'] as Map<String, dynamic>),
      verses = (j['verses'] as List?)?.cast<int>(),
      sources = ((j['sources'] as List?) ?? const []).cast<String>(),
      audio = j['audio'] as String?,
      dua = (j['end'] as String? ?? '').contains('دُعَاءَ');

  final String art;
  final String title;
  final List<String> tell;

  /// Words in the telling a child may not know, each with a simple meaning
  /// written for children.
  final List<(String, String)> words;

  /// A few lines of the tale for the put-in-order game; the full telling is
  /// too long to arrange.
  final List<String> short;
  final String lesson;
  final KidQuiz quiz;

  /// The verses that tell the tale, recited after the narration:
  /// [surah, from, to] and optionally how many times each is repeated.
  final List<int>? verses;

  /// Where every fact in the telling comes from, for parents to check.
  final List<String> sources;

  /// The recording this tale shares with another, when it has none of its own.
  final String? audio;

  /// Its verse is a dua the child can repeat, not only a passage of the tale.
  final bool dua;
}

final kidValuesProvider = FutureProvider<List<KidValue>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/kid_values.json');
  return [for (final v in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) KidValue.fromJson(v)];
});

/// The tales file as written, for lists that need a tale's title and picture.
final kidTalesRawProvider = FutureProvider<Map<String, Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/kid_tales.json');
  return (jsonDecode(raw) as Map<String, dynamic>).cast<String, Json>();
});

final kidTalesProvider = FutureProvider<Map<String, KidTale>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/kid_tales.json');
  return {
    for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries)
      key: KidTale.fromJson(value as Map<String, dynamic>),
  };
});

/// Which value a day gets. Every value comes once before any comes again, and
/// the order is mixed so neighbouring days differ in theme.
int kidValueIndex(DateTime day, int count) {
  final number = DateTime(day.year, day.month, day.day).difference(DateTime(2026)).inDays;
  final round = number ~/ count;
  final order = [for (var i = 0; i < count; i++) i];
  var seed = 7919 * (round + 1);
  for (var i = count - 1; i > 0; i--) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    final j = seed % (i + 1);
    final t = order[i];
    order[i] = order[j];
    order[j] = t;
  }
  return order[number % count];
}

String kidArt(String name) => 'assets/kid_art/$name.svg';

class KidArt extends StatelessWidget {
  const KidArt(this.name, {this.size = 90, super.key});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset(kidArt(name), width: size.u, height: size.u, excludeFromSemantics: true);
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.symmetric(horizontal: 14.u, vertical: 12.u),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18.u),
      border: Border.all(color: AppColors.kidBorder, width: 2),
    ),
    child: child,
  );
}

class _Text extends StatelessWidget {
  const _Text(this.text, {this.size = 12, this.bold = false, this.center = false});
  final String text;
  final double size;
  final bool bold;
  final bool center;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : null,
    style: TextStyle(
      fontFamily: AppFonts.kid,
      fontSize: size.u,
      height: 1.55,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: AppColors.kidPlum,
    ),
  );
}

/// The value of the day on the child's home tab.
class KidValueTodayCard extends ConsumerWidget {
  const KidValueTodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(kidValuesProvider).valueOrNull;
    if (values == null || values.isEmpty) return const SizedBox.shrink();
    final i = kidValueIndex(DateTime.now(), values.length);
    final v = values[i];
    return Pressable(
      onTap: () => context.push('/kid/value?i=$i'),
      child: _Card(
        child: Row(
          children: [
            KidArt(v.art, size: 54),
            SizedBox(width: 8.u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Text(context.l.kidValueToday, size: 10),
                  _Text(v.name, size: 15, bold: true),
                  _Text(context.l.kidValueOpen, size: 9.5),
                ],
              ),
            ),
            Icon(Ic.chevronLeft, size: 15.u, color: AppColors.kidMuted),
          ],
        ),
      ),
    );
  }
}

/// Questions from the values of the last few days, to keep them in mind.
class KidReviewCard extends StatelessWidget {
  const KidReviewCard({super.key});

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: () => context.push('/kid/review'),
    child: _Card(
      child: Row(
        children: [
          const KidArt('book', size: 44),
          SizedBox(width: 8.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Text(context.l.kidReviewTitle, size: 13, bold: true),
                _Text(context.l.kidReviewSub, size: 9.5),
              ],
            ),
          ),
          Icon(Ic.chevronLeft, size: 15.u, color: AppColors.kidMuted),
        ],
      ),
    ),
  );
}

/// One question; the first right answer earns a star once.
class KidQuizCard extends ConsumerStatefulWidget {
  const KidQuizCard({required this.quiz, required this.seed, required this.onRight, super.key});

  final KidQuiz quiz;
  final int seed;
  final Future<void> Function() onRight;

  @override
  ConsumerState<KidQuizCard> createState() => _KidQuizCardState();
}

class _KidQuizCardState extends ConsumerState<KidQuizCard> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final options = widget.quiz.shuffled(widget.seed);
    final right = _picked == widget.quiz.right;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Text(widget.quiz.question, size: 12.5, bold: true, center: true),
          for (final o in options)
            Padding(
              padding: EdgeInsets.only(top: 6.u),
              child: KidButton(
                o,
                tone: _picked == o ? (o == widget.quiz.right ? KidTone.leaf : KidTone.coral) : KidTone.sky,
                onTap: () async {
                  if (right) return;
                  setState(() => _picked = o);
                  if (o == widget.quiz.right) await widget.onRight();
                },
              ),
            ),
          if (_picked != null)
            Padding(
              padding: EdgeInsets.only(top: 6.u),
              child: _Text(right ? context.l.kidWellDone : context.l.kidTryAgain, bold: true, center: true),
            ),
        ],
      ),
    );
  }
}

Future<String?> _activeChild(WidgetRef ref) async => (await ref.read(storeProvider).activeProfile())?.id;

class KidValueScreen extends ConsumerWidget {
  const KidValueScreen({required this.index, super.key});

  final int? index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(kidValuesProvider).valueOrNull;
    if (values == null || values.isEmpty) return const LoadingScreen();
    final i = (index ?? kidValueIndex(DateTime.now(), values.length)).clamp(0, values.length - 1);
    final v = values[i];
    final ayah = v.ayah;
    return Scaffold(
      backgroundColor: AppColors.kidBackground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(11.u),
          children: [
            Row(
              children: [
                Pressable(
                  onTap: () => context.pop(),
                  semanticLabel: context.l.back,
                  child: Padding(
                    padding: EdgeInsets.all(4.u),
                    child: Icon(Ic.chevronRight, size: 18.u, color: AppColors.kidPlum),
                  ),
                ),
                Expanded(child: _Text(context.l.kidValueToday, size: 11, center: true)),
                SizedBox(width: 26.u),
              ],
            ),
            _Text(v.name, size: 20, bold: true, center: true),
            SizedBox(height: 6.u),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                KidAvatar(v.heroAvatar, size: 92),
                SizedBox(width: 6.u),
                KidArt(v.art, size: 86),
              ],
            ),
            SizedBox(height: 12.u),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, line) in v.story.indexed) ...[
                    if (i > 0) SizedBox(height: 8.u),
                    _Text(line, size: 13.5),
                  ],
                ],
              ),
            ),
            SizedBox(height: 12.u),
            if (ayah != null) ...[
              AyahCard(surah: ayah[0], ayah: ayah[1], from: ayah[2], until: ayah[3], size: 15),
              KidButton(
                context.l.kidHearAyah,
                icon: Ic.play,
                tone: KidTone.leaf,
                onTap: () => ref.read(quranAudioProvider).playAyah(context, ayah[0], ayah[1]),
              ),
            ] else if (v.hadith case (final text, final source))
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Text(context.l.kidProphetSaid, size: 10, center: true),
                    _Text('«$text»', size: 14, bold: true, center: true),
                    _Text(context.l.kidHadithSource(source), size: 9, center: true),
                  ],
                ),
              ),
            SizedBox(height: 12.u),
            _Card(
              child: Row(
                children: [
                  Icon(Ic.star, size: 16.u, color: AppColors.kidSunShade),
                  SizedBox(width: 6.u),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [_Text(context.l.kidTodayTask, size: 10), _Text(v.task, size: 12.5, bold: true)],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12.u),
            KidQuizCard(
              quiz: v.quiz,
              seed: i,
              onRight: () async {
                final id = await _activeChild(ref);
                if (id == null) return;
                final store = ref.read(storeProvider);
                final done = (await store.kidProgress(id)).any((r) => r['kind'] == 'value' && r['ref'] == v.key);
                if (!done) await store.addKidStars(id, 'value', v.key);
              },
            ),
            SizedBox(height: 10.u),
          ],
        ),
      ),
    );
  }
}

/// The questions of the values from the past days, newest first.
class KidReviewScreen extends ConsumerWidget {
  const KidReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = ref.watch(kidValuesProvider).valueOrNull;
    if (values == null || values.isEmpty) return const LoadingScreen();
    final today = DateTime.now();
    final past = <int>{
      for (var d = 1; d <= 6; d++) kidValueIndex(today.subtract(Duration(days: d)), values.length),
    }.take(5).toList();
    return Scaffold(
      backgroundColor: AppColors.kidBackground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(11.u),
          children: [
            Row(
              children: [
                Pressable(
                  onTap: () => context.pop(),
                  semanticLabel: context.l.back,
                  child: Padding(
                    padding: EdgeInsets.all(4.u),
                    child: Icon(Ic.chevronRight, size: 18.u, color: AppColors.kidPlum),
                  ),
                ),
                Expanded(child: _Text(context.l.kidReviewTitle, size: 16, bold: true, center: true)),
                SizedBox(width: 26.u),
              ],
            ),
            _Text(context.l.kidReviewSub, size: 10.5, center: true),
            for (final i in past) ...[
              SizedBox(height: 8.u),
              Row(
                children: [
                  KidArt(values[i].art, size: 34),
                  SizedBox(width: 6.u),
                  Expanded(child: _Text(values[i].name, size: 13, bold: true)),
                  Pressable(
                    onTap: () => context.push('/kid/value?i=$i'),
                    child: _Text(context.l.kidReadAgain, size: 9.5, bold: true),
                  ),
                ],
              ),
              SizedBox(height: 4.u),
              KidQuizCard(
                quiz: values[i].quiz,
                seed: i + 1,
                onRight: () async {
                  final id = await _activeChild(ref);
                  if (id == null) return;
                  final store = ref.read(storeProvider);
                  final key = 'review:${values[i].key}:${dateKey(today)}';
                  final done = (await store.kidProgress(id)).any((r) => r['ref'] == key);
                  if (!done) await store.addKidStars(id, 'review', key);
                },
              ),
            ],
            SizedBox(height: 10.u),
          ],
        ),
      ),
    );
  }
}

/// The easy meaning of the verse being practised, from al-Tafsir al-Muyassar.
class KidAyahMeaning extends ConsumerWidget {
  const KidAyahMeaning({required this.surah, required this.ayah, super.key});

  final int surah;
  final int ayah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meaning = ref.watch(tafsirProvider(surah)).valueOrNull?[ayah];
    if (meaning == null || meaning.isEmpty) return const SizedBox.shrink();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.lightbulb, size: 14.u, color: AppColors.kidSunShade),
              SizedBox(width: 4.u),
              Expanded(child: _Text(context.l.kidAyahMeaning, size: 11, bold: true)),
            ],
          ),
          SizedBox(height: 4.u),
          _Text(meaning, size: 12),
          SizedBox(height: 4.u),
          _Text(context.l.kidMeaningSource, size: 8.5),
        ],
      ),
    );
  }
}

/// Art, the told story, its lesson and a question, above the recitation of a
/// tale's verses.
class KidTaleExtras extends ConsumerWidget {
  const KidTaleExtras({required this.taleKey, required this.profileId, super.key});

  final String taleKey;
  final String profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tale = ref.watch(kidTalesProvider).valueOrNull?[taleKey];
    if (tale == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Only a real recording reads a tale aloud: a device voice mispronounces
        // too much for a child who is still learning to speak.
        if (ref.watch(kidNarratedProvider).valueOrNull?.contains(tale.audio ?? taleKey) ?? false) ...[
          KidNarrationButton(recording: tale.audio ?? taleKey, verses: tale.verses, tale: tale),
          SizedBox(height: 10.u),
        ],
        if (tale.verses case final verses? when verses.length >= 3) ...[
          KidVersesButton(verses: verses, dua: tale.dua),
          KidVersesFollow(surah: verses[0], from: verses[1], to: verses[2]),
          SizedBox(height: 12.u),
        ],
        KidTaleBook(art: tale.art, lines: tale.tell, follow: tale.audio ?? taleKey),
        SizedBox(height: 12.u),
        _Card(
          child: Row(
            children: [
              Icon(Ic.sparkles, size: 15.u, color: AppColors.kidSunShade),
              SizedBox(width: 6.u),
              Expanded(child: _Text(tale.lesson, size: 12, bold: true)),
            ],
          ),
        ),
        SizedBox(height: 12.u),
        KidTaleAsk(tale: tale),
        if (tale.sources.isNotEmpty) ...[
          SizedBox(height: 12.u),
          Center(child: KidSourcesButton(sources: tale.sources)),
        ],
        SizedBox(height: 12.u),
        KidQuizCard(
          quiz: tale.quiz,
          seed: taleKey.length,
          onRight: () async {
            final store = ref.read(storeProvider);
            final key = 'quiz:$taleKey';
            final done = (await store.kidProgress(profileId)).any((r) => r['ref'] == key);
            if (!done) await store.addKidStars(profileId, 'tale_quiz', key);
          },
        ),
      ],
    );
  }
}

/// Help with a tale the child did not fully understand: the hard words with
/// meanings written for children, and a question for Rafiq answered from the
/// tale itself.
class KidTaleAsk extends ConsumerStatefulWidget {
  const KidTaleAsk({required this.tale, super.key});

  final KidTale tale;

  @override
  ConsumerState<KidTaleAsk> createState() => _KidTaleAskState();
}

class _KidTaleAskState extends ConsumerState<KidTaleAsk> {
  final _question = TextEditingController();
  final _history = <Map<String, Object?>>[];
  int? _word;
  String _asked = '';
  String _answer = '';
  List<(int, int)> _verses = const [];
  bool _waiting = false;
  String? _note;
  int _run = 0;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final text = _question.text.trim();
    if (text.isEmpty || _waiting) return;
    final l = context.l;
    final run = ++_run;
    FocusScope.of(context).unfocus();
    setState(() {
      _word = null;
      _asked = text;
      _answer = '';
      _verses = const [];
      _note = null;
      _waiting = true;
    });
    final store = ref.read(storeProvider);
    if (!await store.flag('rafiq_ai', fallback: true)) {
      if (mounted && run == _run) {
        setState(() {
          _waiting = false;
          _note = l.kidTaleAskOff;
        });
      }
      return;
    }
    final device = await rafiqDeviceId(store);
    if (!mounted || run != _run) return;
    final tale = widget.tale;
    var painted = '';
    var done = false;
    await for (final event in askRafiq(
      text: text,
      history: List.of(_history),
      map: const [],
      me: '',
      device: device,
      token: rafiqAccessToken(),
      tale: {'title': tale.title, 'lines': tale.tell, 'sources': tale.sources},
    )) {
      if (!mounted || run != _run) return;
      switch (event) {
        case RafiqDelta(text: final chunk):
          painted += chunk;
          setState(() {
            _waiting = false;
            _answer = withoutMarkers(painted).trim();
          });
        case RafiqReset():
          painted = '';
          setState(() => _answer = '');
        case RafiqDone(:final answer):
          done = true;
          setState(() {
            _waiting = false;
            _answer = answer.reply.isEmpty ? withoutMarkers(painted).trim() : answer.reply;
            _verses = answer.verses.take(1).toList();
          });
        case RafiqFailure():
          break;
      }
    }
    if (!mounted || run != _run) return;
    if (done && _answer.isNotEmpty) {
      _history
        ..add({'mine': true, 'text': text})
        ..add({'mine': false, 'text': _answer});
      if (_history.length > 8) _history.removeRange(0, _history.length - 8);
      _question.clear();
    }
    setState(() {
      _waiting = false;
      if (!done || _answer.isEmpty) {
        _answer = '';
        _note = l.kidTaleAskBusy;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final words = widget.tale.words;
    final word = _word;
    final quran = ref.watch(contentProvider).quran;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RafiqBot(size: 40.u, kid: AppColors.kidSky, mood: _waiting ? RafiqMood.talking : RafiqMood.greeting),
              SizedBox(width: 8.u),
              Expanded(child: _Text(l.kidTaleAskTitle, size: 12.5, bold: true)),
            ],
          ),
          if (words.isNotEmpty) ...[
            SizedBox(height: 8.u),
            _Text(l.kidTaleWordsHint, size: 10.5),
            SizedBox(height: 6.u),
            Wrap(
              spacing: 6.u,
              runSpacing: 6.u,
              children: [
                for (final (i, (w, _)) in words.indexed)
                  Pressable(
                    onTap: () => setState(() => _word = _word == i ? null : i),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.u, vertical: 6.u),
                      decoration: BoxDecoration(
                        color: word == i ? AppColors.kidSun : AppColors.kidSky.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(14.u),
                      ),
                      child: _Text(w, size: 11, bold: true),
                    ),
                  ),
              ],
            ),
            if (word != null && word < words.length) ...[
              SizedBox(height: 8.u),
              Container(
                padding: EdgeInsets.all(10.u),
                decoration: BoxDecoration(
                  color: AppColors.kidSun.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(14.u),
                ),
                child: _Text('${words[word].$1}: ${words[word].$2}', size: 11.5),
              ),
            ],
          ],
          SizedBox(height: 10.u),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _question,
                  maxLength: 200,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _ask(),
                  style: TextStyle(fontFamily: AppFonts.kid, fontSize: 12.u, color: AppColors.kidPlum),
                  decoration: InputDecoration(
                    hintText: l.kidTaleAskHint,
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.kidBackground,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12.u, vertical: 10.u),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14.u),
                      borderSide: const BorderSide(color: AppColors.kidBorder, width: 2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14.u),
                      borderSide: const BorderSide(color: AppColors.kidBorder, width: 2),
                    ),
                  ),
                ),
              ),
              SizedBox(width: 6.u),
              Pressable(
                onTap: _waiting ? null : _ask,
                semanticLabel: l.kidTaleAskSend,
                child: Container(
                  width: 40.u,
                  height: 40.u,
                  decoration: const BoxDecoration(color: AppColors.kidSun, shape: BoxShape.circle),
                  child: Icon(Ic.send, size: 17.u, color: AppColors.kidPlum),
                ),
              ),
            ],
          ),
          if (_asked.isNotEmpty && (_waiting || _answer.isNotEmpty || _note != null)) ...[
            SizedBox(height: 10.u),
            _Text(_asked, size: 10.5),
            SizedBox(height: 4.u),
            if (_waiting) _Text(l.kidTaleAskThinking, size: 11.5, bold: true),
            if (_answer.isNotEmpty) _Text(_answer, size: 12, bold: true),
            for (final (s, a) in _verses) ...[
              SizedBox(height: 6.u),
              QuranText(quran.ayah(s, a), size: 15),
              _Text(context.ayahLabel(s, a), size: 9, center: true),
            ],
          ],
          if (_note case final note?) ...[SizedBox(height: 6.u), _Text(note, size: 11)],
          SizedBox(height: 6.u),
          _Text(l.kidTaleAskNote, size: 9),
        ],
      ),
    );
  }
}

/// Which page of a tale the narration is reading now, by recording name.
final kidNarrationPageProvider = StateProvider.family<int?, String>((ref, _) => null);

/// A tale as a picture book: one moment per page, swiped or tapped through.
/// While the narrator reads, the book turns to the page being read.
class KidTaleBook extends ConsumerStatefulWidget {
  const KidTaleBook({required this.art, required this.lines, this.follow, super.key});

  final String art;
  final List<String> lines;

  /// The recording whose progress turns the pages.
  final String? follow;

  @override
  ConsumerState<KidTaleBook> createState() => _KidTaleBookState();
}

class _KidTaleBookState extends ConsumerState<KidTaleBook> {
  final _pages = PageController();
  int _at = 0;

  static const _tints = [AppColors.kidSky, AppColors.kidSun, AppColors.kidLeaf, AppColors.kidPink, AppColors.kidCoral];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(
    i.clamp(0, widget.lines.length - 1),
    duration: const Duration(milliseconds: 520),
    curve: Curves.easeInOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    if (widget.follow case final key?) {
      ref.listen(kidNarrationPageProvider(key), (_, page) {
        if (page != null && page != _at && _pages.hasClients) _go(page);
      });
    }
    final last = widget.lines.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 270.u,
          child: PageView.builder(
            controller: _pages,
            itemCount: widget.lines.length,
            onPageChanged: (i) => setState(() => _at = i),
            itemBuilder: (_, i) => Container(
              margin: EdgeInsets.symmetric(horizontal: 3.u),
              padding: EdgeInsets.fromLTRB(16.u, 14.u, 16.u, 14.u),
              decoration: BoxDecoration(
                color: _tints[i % _tints.length],
                borderRadius: BorderRadius.circular(22.u),
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: Column(
                children: [
                  KidArt(widget.art, size: 88),
                  SizedBox(height: 12.u),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Text(
                          widget.lines[i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppFonts.kid,
                            fontSize: 15.u,
                            height: 1.9,
                            wordSpacing: 2,
                            fontWeight: FontWeight.w800,
                            color: AppColors.kidPlum,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: 10.u),
        Row(
          children: [
            Pressable(
              onTap: _at > 0 ? () => _go(_at - 1) : null,
              child: Padding(
                padding: EdgeInsets.all(4.u),
                child: Icon(Ic.chevronRight, size: 26.u, color: _at > 0 ? AppColors.kidPlum : AppColors.kidBorder),
              ),
            ),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6.u,
                runSpacing: 6.u,
                children: [
                  for (var i = 0; i <= last; i++)
                    AnimatedContainer(
                      duration: Motion.medium,
                      width: i == _at ? 18.u : 8.u,
                      height: 8.u,
                      decoration: BoxDecoration(
                        color: i == _at ? AppColors.kidSunShade : AppColors.kidBorder,
                        borderRadius: BorderRadius.circular(4.u),
                      ),
                    ),
                ],
              ),
            ),
            Pressable(
              onTap: _at < last ? () => _go(_at + 1) : null,
              child: Padding(
                padding: EdgeInsets.all(4.u),
                child: Icon(Ic.chevronLeft, size: 26.u, color: _at < last ? AppColors.kidPlum : AppColors.kidBorder),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The recordings bundled with the app, by name. Read from the asset manifest,
/// so a recording that ships is always offered; the index is the fallback.
final kidNarratedProvider = FutureProvider<Set<String>>((ref) async {
  final bundle = ref.read(assetBundleProvider);
  const prefix = 'assets/kid_audio/';
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    final names = {
      for (final path in manifest.listAssets())
        if (path.startsWith(prefix) && path.endsWith('.mp3')) path.substring(prefix.length, path.length - 4),
    };
    if (names.isNotEmpty) return names;
  } on Object {
    // Falls through to the index.
  }
  try {
    final raw = await bundle.loadString('${prefix}index.json');
    return (jsonDecode(raw) as List).cast<String>().toSet();
  } on Object {
    return const {};
  }
});

/// Plays a tale's recorded narration, then the verses of the tale from a
/// reciter, and stops on a second tap. The narration never recites Quran.
class KidNarrationButton extends ConsumerStatefulWidget {
  const KidNarrationButton({required this.recording, this.verses, this.kid = true, this.tale, super.key});

  final String recording;
  final List<int>? verses;

  /// The tale being read, so its picture book can follow the narration.
  final KidTale? tale;

  /// Drawn as a children's button; false on the grown-up story pages.
  final bool kid;

  @override
  ConsumerState<KidNarrationButton> createState() => _KidNarrationButtonState();
}

class _KidNarrationButtonState extends ConsumerState<KidNarrationButton> {
  late final _audio = ref.read(audioServiceProvider);
  StreamSubscription<AudioStatus>? _sub;
  bool _playing = false;
  bool _versesNext = false;

  String get _asset => 'assets/kid_audio/${widget.recording}.mp3';

  @override
  void initState() {
    super.initState();
    _sub = _audio.status.listen((s) {
      final mine = s.tag == _asset;
      final playing = mine && (s.playing || s.loading);
      final ended =
          mine && !playing && s.duration != null && s.position >= s.duration! - const Duration(milliseconds: 600);
      if (ended && _versesNext) {
        _versesNext = false;
        final verses = widget.verses;
        // [surah, from, to] and, when given, how many times each verse is
        // recited, so a child can repeat a dua after the sheikh.
        if (verses != null && verses.length >= 3 && mounted) {
          unawaited(
            ref
                .read(quranAudioProvider)
                .playKidVerses(context, verses[0], verses[1], verses[2], repeatEach: verses.length > 3 ? verses[3] : 1),
          );
        }
      }
      if (mine && playing && s.duration != null) _follow(s.position, s.duration!);
      if (mounted && playing != _playing) setState(() => _playing = playing);
    });
  }

  /// The narration reads the title, then each line, then the lesson and the
  /// closing. Its pace is even, so a line's share of the letters is close to
  /// its share of the time, which is enough to keep the book on the page read.
  void _follow(Duration position, Duration duration) {
    final tale = widget.tale;
    if (tale == null || duration.inMilliseconds == 0) return;
    int weight(String text) => text.replaceAll(RegExp('[\u064B-\u0652\u0670]'), '').length + 12;
    final parts = [40, for (final l in tale.tell) weight(l), weight(tale.lesson), 60];
    final total = parts.reduce((a, b) => a + b);
    final reached = position.inMilliseconds / duration.inMilliseconds * total;
    var sum = parts.first;
    var page = 0;
    for (var i = 0; i < tale.tell.length; i++) {
      if (reached < sum) break;
      page = i;
      sum += parts[i + 1];
    }
    final notifier = ref.read(kidNarrationPageProvider(widget.recording).notifier);
    if (notifier.state != page) notifier.state = page;
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    if (_playing) unawaited(_audio.stop());
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      _versesNext = false;
      await _audio.stop();
    } else {
      setState(() {
        _playing = true;
        _versesNext = true;
      });
      await _audio.playAsset(_asset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = _playing ? context.l.kidStopTelling : context.l.kidListenNarrator;
    final icon = _playing ? Ic.square : Ic.headphones;
    if (!widget.kid) {
      return AppButton(label, icon: icon, tone: ButtonTone.soft, onTap: () => unawaited(_toggle()));
    }
    return KidButton(label, icon: icon, tone: _playing ? KidTone.coral : KidTone.sky, onTap: _toggle);
  }
}

/// The tale's verse or dua recited by the sheikh on its own, any time.
class KidVersesButton extends ConsumerWidget {
  const KidVersesButton({required this.verses, required this.dua, super.key});

  final List<int> verses;
  final bool dua;

  @override
  Widget build(BuildContext context, WidgetRef ref) => KidButton(
    dua ? context.l.kidListenDua : context.l.kidListenVerses,
    icon: Ic.bookOpen,
    tone: KidTone.leaf,
    onTap: () => ref
        .read(quranAudioProvider)
        .playKidVerses(context, verses[0], verses[1], verses[2], repeatEach: verses.length > 3 ? verses[3] : 1),
  );
}

/// The tale's verses written out as the sheikh recites them: the surah's name,
/// then each verse appearing when its recitation starts, the one being read
/// marked. What was recited stays on the page after the recitation ends.
class KidVersesFollow extends ConsumerStatefulWidget {
  const KidVersesFollow({required this.surah, required this.from, required this.to, super.key});

  final int surah;
  final int from;
  final int to;

  @override
  ConsumerState<KidVersesFollow> createState() => _KidVersesFollowState();
}

class _KidVersesFollowState extends ConsumerState<KidVersesFollow> {
  /// The last verse reached so far, or null before the recitation starts.
  int? _reached;

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(playingAyahProvider).valueOrNull;
    final current = now != null && now.surah == widget.surah && now.ayah >= widget.from && now.ayah <= widget.to
        ? now.ayah
        : null;
    if (current != null && (_reached == null || current > _reached! || current == widget.from)) {
      // A new start from the first verse clears the page and writes it again.
      _reached = current;
    }
    final reached = _reached;
    if (reached == null) return const SizedBox.shrink();
    final quran = ref.watch(contentProvider).quran;
    return Padding(
      padding: EdgeInsets.only(top: 10.u),
      child: _Card(
        child: AnimatedSize(
          duration: Motion.medium,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Ic.bookOpen, size: 14.u, color: AppColors.kidLeafShade),
                  SizedBox(width: 6.u),
                  Flexible(
                    child: _Text(
                      context.l.kidVersesFromSurah(quran.surah(widget.surah).name),
                      size: 12.5,
                      bold: true,
                      center: true,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 6.u),
              for (var a = widget.from; a <= reached; a++)
                TweenAnimationBuilder<double>(
                  key: ValueKey(a),
                  tween: Tween(begin: 0, end: 1),
                  duration: Motion.medium,
                  builder: (context, t, child) => Opacity(
                    opacity: t,
                    child: Transform.translate(offset: Offset(0, (1 - t) * 8.u), child: child),
                  ),
                  child: Container(
                    margin: EdgeInsets.only(bottom: 6.u),
                    padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 4.u),
                    decoration: BoxDecoration(
                      color: a == current ? AppColors.kidSun.withValues(alpha: 0.3) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12.u),
                    ),
                    child: QuranText(quran.range(widget.surah, a, a), size: 16),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// For the parent: where each part of the tale comes from, verse by verse.
class KidSourcesButton extends StatelessWidget {
  const KidSourcesButton({required this.sources, super.key});

  final List<String> sources;

  @override
  Widget build(BuildContext context) => Pressable(
    semanticLabel: context.l.kidSourcesTitle,
    onTap: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.u, 0, 16.u, 16.u),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Text(context.l.kidSourcesTitle, size: 14, bold: true),
              SizedBox(height: 3.u),
              _Text(context.l.kidSourcesNote, size: 10),
              SizedBox(height: 8.u),
              for (final s in sources)
                Padding(
                  padding: EdgeInsets.only(bottom: 6.u),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Ic.bookOpen, size: 13.u, color: AppColors.kidLeafShade),
                      SizedBox(width: 6.u),
                      Expanded(child: _Text(s, size: 11)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: 10.u, vertical: 5.u),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.u),
        border: Border.all(color: AppColors.kidLeafShade),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Ic.shieldCheck, size: 12.u, color: AppColors.kidLeafShade),
          SizedBox(width: 4.u),
          _Text(context.l.kidSourcesTitle, size: 10, bold: true),
        ],
      ),
    ),
  );
}
