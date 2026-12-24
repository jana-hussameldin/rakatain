import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/kid/kid_screens.dart';
import 'package:rakatain/features/quran/quran_common.dart';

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

/// The told version of a tale for children, read aloud by the device voice.
/// Verses themselves are only ever played from a reciter.
class KidTale {
  KidTale.fromJson(Map<String, dynamic> j)
    : art = j['art'] as String,
      tell = (j['tell'] as List).cast<String>(),
      lesson = j['lesson'] as String,
      quiz = KidQuiz.fromJson(j['quiz'] as Map<String, dynamic>);

  final String art;
  final List<String> tell;
  final String lesson;
  final KidQuiz quiz;
}

final kidValuesProvider = FutureProvider<List<KidValue>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/kid_values.json');
  return [for (final v in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) KidValue.fromJson(v)];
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
    padding: EdgeInsets.all(10.u),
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

/// Reads [lines] aloud with the device voice, and stops when tapped again or
/// when the screen closes.
class NarrateButton extends ConsumerStatefulWidget {
  const NarrateButton(this.lines, {required this.label, this.tone = KidTone.sky, super.key});

  final List<String> lines;
  final String label;
  final KidTone tone;

  @override
  ConsumerState<NarrateButton> createState() => _NarrateButtonState();
}

class _NarrateButtonState extends ConsumerState<NarrateButton> {
  bool _speaking = false;
  late final _voice = ref.read(voiceServiceProvider);

  @override
  void dispose() {
    if (_speaking) unawaited(_voice.stop());
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_speaking) {
      await _voice.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    setState(() => _speaking = true);
    try {
      await _voice.speak(widget.lines.join(' '));
    } on Object {
      if (mounted) showNote(context, context.l.kidVoiceMissing);
    }
    if (mounted) setState(() => _speaking = false);
  }

  @override
  Widget build(BuildContext context) => KidButton(
    _speaking ? context.l.kidStopTelling : widget.label,
    icon: _speaking ? Ic.square : Ic.volume2,
    tone: _speaking ? KidTone.coral : widget.tone,
    onTap: _toggle,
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
            SizedBox(height: 8.u),
            NarrateButton(v.story, label: context.l.kidTellMe),
            SizedBox(height: 7.u),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final line in v.story) _Text(line, size: 13)],
              ),
            ),
            SizedBox(height: 7.u),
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
            SizedBox(height: 7.u),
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
            SizedBox(height: 7.u),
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
          _Text(context.l.kidMeaningSource, size: 8.5),
          SizedBox(height: 6.u),
          NarrateButton([meaning], label: context.l.kidHearMeaning, tone: KidTone.sun),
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
        Center(child: KidArt(tale.art, size: 110)),
        SizedBox(height: 7.u),
        NarrateButton(tale.tell, label: context.l.kidTellMe),
        SizedBox(height: 7.u),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final line in tale.tell) _Text(line, size: 13)],
          ),
        ),
        SizedBox(height: 7.u),
        _Card(
          child: Row(
            children: [
              Icon(Ic.sparkles, size: 15.u, color: AppColors.kidSunShade),
              SizedBox(width: 6.u),
              Expanded(child: _Text(tale.lesson, size: 12, bold: true)),
            ],
          ),
        ),
        SizedBox(height: 7.u),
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
