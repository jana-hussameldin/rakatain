import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/recitation.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

final _wrongProvider = storeQuery((s, _) => s.wrongAttempts());
final _learnedForTestProvider = storeQuery((s, _) => s.hifzItems());

class TestHomeScreen extends ConsumerWidget {
  const TestHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wrong = ref.watch(_wrongProvider).valueOrNull ?? const [];
    final items = ref.watch(_learnedForTestProvider).valueOrNull ?? const <HifzItem>[];
    final quran = ref.watch(contentProvider).quran;
    final surah = ref.watch(_lastTestSurahProvider).valueOrNull ?? items.firstOrNull?.surah ?? 67;
    return AppScreen(
      title: context.l.testTitle,
      children: [
        Muted(context.l.testPrivate, size: 10),
        AppCard(
          onTap: () => context.push('/test/topics'),
          child: _row(context, Ic.circleHelp, context.l.testInfo, context.l.testInfoSub),
        ),
        AppCard(
          onTap: () async {
            final picked = await pickSurah(context, quran, initial: surah);
            if (picked == null || !context.mounted) return;
            unawaited(ref.read(storeProvider).setSetting('test_surah', '$picked'));
            context.push('/test/surah?surah=$picked');
          },
          child: _row(context, Ic.bookOpen, context.l.testHifzTitle, context.l.testHifzSub(quran.surah(surah).name)),
        ),
        AppCard(
          onTap: () => context.push('/test/meaning'),
          child: _row(context, Ic.lightbulb, context.l.meaningQuizTitle, context.l.meaningQuizSub),
        ),
        AppCard(
          onTap: () async {
            final picked = await pickSurah(context, quran, initial: surah);
            if (picked == null || !context.mounted) return;
            unawaited(ref.read(storeProvider).setSetting('test_surah', '$picked'));
            context.push('/test/recite?surah=$picked&ayah=1');
          },
          child: _row(context, Ic.mic, context.l.reciteVoice, context.l.testReciteSub),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.todayReview),
              Muted(wrong.isEmpty ? context.l.reviewNone : context.l.reviewWaiting(wrong.length)),
              if (wrong.isNotEmpty) ...[
                SizedBox(height: 5.u),
                AppButton(
                  context.l.reviewMistakes,
                  tone: ButtonTone.soft,
                  onTap: () => context.push('/test/quiz?retry=1'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, IconData icon, String title, String sub) => Row(
    children: [
      FeatureArt(icon, size: 12),
      SizedBox(width: 7.u),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Heading(title), Muted(sub)]),
      ),
      Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
    ],
  );
}

/// A sheet listing every surah; returns the one tapped.
Future<int?> pickSurah(BuildContext context, QuranData quran, {int? initial}) => showAppSheet<int>(
  context,
  (sheet) => ListView(
    shrinkWrap: true,
    children: [
      for (var n = 1; n <= 114; n++)
        Padding(
          padding: EdgeInsets.only(bottom: 4.u),
          child: OptionTile(
            quran.surah(n).name,
            sub: sheet.l.ayahCount(quran.surah(n).count),
            selected: n == initial,
            onTap: () => Navigator.pop(sheet, n),
          ),
        ),
    ],
  ),
);

final _lastTestSurahProvider = storeQuery((s, _) async => int.tryParse(await s.setting('test_surah') ?? ''));

/// The surah being tested, shown at the top of a test with the way to switch
/// to another. The choice is remembered for the next test.
class _SurahSwitch extends ConsumerWidget {
  const _SurahSwitch({required this.surah, required this.route});

  final int surah;

  /// Where the new surah opens, given its number.
  final String Function(int surah) route;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quran = ref.watch(contentProvider).quran;
    return Center(
      child: Pill(
        '${context.l.surahNamed(quran.surah(surah).name)} · ${context.l.pickSurah}',
        icon: Ic.chevronDown,
        onTap: () async {
          final picked = await pickSurah(context, quran, initial: surah);
          if (picked == null || picked == surah || !context.mounted) return;
          await ref.read(storeProvider).setSetting('test_surah', '$picked');
          if (context.mounted) context.pushReplacement(route(picked));
        },
      ),
    );
  }
}

final _topicStateProvider = storeQuery(
  (s, _) async => (
    mastered: await s.masteredQuestions(),
    today: await s.questionsAnsweredToday(),
    daily: int.tryParse(await s.setting('quiz_daily') ?? '') ?? 10,
  ),
);

/// Every subject of the question bank, how much of it is left, and how many
/// questions a day the reader wants.
class QuizTopicsScreen extends ConsumerWidget {
  const QuizTopicsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bank = ref.watch(contentProvider).quiz;
    final state = ref.watch(_topicStateProvider).valueOrNull;
    final topics = <String, int>{};
    final left = <String, int>{};
    for (final q in bank) {
      final t = q['topic'] as String? ?? '';
      topics[t] = (topics[t] ?? 0) + 1;
      if (!(state?.mastered.contains(q['q']) ?? false)) left[t] = (left[t] ?? 0) + 1;
    }
    final totalLeft = left.values.fold(0, (a, b) => a + b);
    return AppScreen(
      title: context.l.testInfo,
      children: [
        if (state != null)
          Muted(context.l.quizTodayCount(toArabicDigits(state.today), toArabicDigits(state.daily)), size: 9.8, center: true),
        AppCard(
          onTap: () => context.push('/test/quiz'),
          child: _TopicRow(context.l.quizAllTopics, totalLeft, bank.length),
        ),
        for (final t in topics.keys)
          AppCard(
            onTap: () => context.push('/test/quiz?topic=${Uri.encodeComponent(t)}'),
            child: _TopicRow(t, left[t] ?? 0, topics[t]!),
          ),
        AppCard(
          onTap: () => context.push('/test/meaning'),
          child: _TopicRow(context.l.meaningQuizTitle, null, null),
        ),
        SectionLabel(context.l.quizDailyLabel),
        Wrap(
          spacing: 4.u,
          runSpacing: 5.u,
          children: [
            for (final n in const [5, 10, 20, 30])
              Pill(
                context.l.quizDailyN(toArabicDigits(n)),
                selected: state?.daily == n,
                onTap: () => ref.read(storeProvider).setSetting('quiz_daily', '$n'),
              ),
          ],
        ),
        Muted(context.l.quizNoRepeat, size: 9.4),
      ],
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow(this.title, this.left, this.total);

  final String title;
  final int? left;
  final int? total;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Heading(title, size: 11)),
      if (left != null && total != null)
        Muted(context.l.quizLeftOf(toArabicDigits(left!), toArabicDigits(total!)), size: 9),
      SizedBox(width: 4.u),
      Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
    ],
  );
}

/// Wrong answers come back at the end of the same run.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({this.retry = false, this.questions, this.topic = 'info', this.subject, super.key});

  final bool retry;
  final List<Json>? questions;
  final String topic;

  /// Only questions of this subject, such as fiqh or the Quran; null for all.
  final String? subject;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  static const _roundSize = 10;

  late List<Json> _queue;
  int _index = 0;
  int? _picked;
  int _correct = 0;
  bool _ready = false;
  final Set<String> _missedOnce = {};

  /// Today's set number of questions is done; the reader may still ask for more.
  bool _restingToday = false;
  bool _allMastered = false;
  bool _extra = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    var all = widget.questions ?? ref.read(contentProvider).quiz;
    if (widget.retry) {
      final wrong = (await ref.read(storeProvider).wrongAttempts()).map((r) => r['question']).toSet();
      all = all.where((q) => wrong.contains(q['q'])).toList();
    } else if (widget.questions == null) {
      // A question answered correctly once does not come back, and each day
      // offers only the number of questions the reader chose.
      final store = ref.read(storeProvider);
      final mastered = await store.masteredQuestions();
      final pool = [
        for (final q in all)
          if ((widget.subject == null || q['topic'] == widget.subject) && !mastered.contains(q['q'])) q,
      ];
      final daily = int.tryParse(await store.setting('quiz_daily') ?? '') ?? _roundSize;
      final left = _extra ? _roundSize : daily - await store.questionsAnsweredToday();
      _allMastered = pool.isEmpty;
      _restingToday = !_allMastered && left <= 0;
      all = (pool..shuffle()).take(left.clamp(0, _roundSize)).toList();
    }
    if (mounted)
      setState(() {
        _queue = List.of(all);
        _ready = true;
      });
  }

  Future<void> _answer(int option) async {
    if (_picked != null) return;
    final q = _queue[_index];
    final right = option == q['answer'];
    setState(() {
      _picked = option;
      if (right) _correct++;
    });
    await ref.read(storeProvider).saveAttempt(widget.topic, q['q'] as String, right, retry: widget.retry);
    if (!right && _missedOnce.add(q['q'] as String)) _queue.add(q);
  }

  Future<void> _next() async {
    if (_index >= _queue.length - 1) {
      await ref.read(storeProvider).logEvent('quiz');
      if (mounted) context.pushReplacement('/test/retake?correct=$_correct&total=${_queue.length}');
      return;
    }
    setState(() {
      _index++;
      _picked = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const LoadingScreen();
    if (_queue.isEmpty)
      return AppScreen(
        title: context.l.testInfo,
        children: [
          EmptyNote(
            _restingToday
                ? context.l.quizRestToday
                : (_allMastered ? context.l.quizAllMastered : context.l.reviewNone),
            icon: Ic.partyPopper,
          ),
          if (_restingToday)
            AppButton(
              context.l.quizMore,
              tone: ButtonTone.soft,
              onTap: () {
                setState(() {
                  _extra = true;
                  _ready = false;
                });
                _prepare();
              },
            ),
        ],
      );
    final q = _queue[_index];
    final options = (q['options'] as List).cast<String>();
    final answered = _picked != null;
    final right = _picked == q['answer'];
    return AppScreen(
      title: (q['topic'] as String?) ?? context.l.testInfo,
      rafiq: false,
      footer:
          answered ? AppButton(right ? context.l.nextQuestion : context.l.understood, onTap: _next) : null,
      children: [
        ProgressBar((_index + (answered ? 1 : 0)) / _queue.length, height: 4),
        SizedBox(height: 6.u),
        Heading(q['q'] as String, size: 14),
        if (q['s'] case final int s) AyahCard(surah: s, ayah: q['a'] as int, size: 12.5),
        SizedBox(height: 4.u),
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: 5.u),
            child: OptionTile(
              options[i],
              selected: answered && i == q['answer'],
              onTap: () => _answer(i),
              trailing:
                  answered && i == _picked && !right ? Icon(Ic.x, size: 13.u, color: context.tone.clay) : null,
            ),
          ),
        if (answered)
          Reveal(
            child: InfoCard(
              color: right ? context.tone.sage : context.tone.amberLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(right ? context.l.correctWord : context.l.almost),
                  Body(q['explain'] as String, size: 10),
                  if (!right) Muted(context.l.comesBack),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Complete, order, and next-ayah questions built from mushaf text.
class SurahTestScreen extends ConsumerStatefulWidget {
  const SurahTestScreen({required this.surah, super.key});

  final int surah;

  @override
  ConsumerState<SurahTestScreen> createState() => _SurahTestScreenState();
}

class _SurahTestScreenState extends ConsumerState<SurahTestScreen> {
  int _mode = 0;
  int _ayah = 1;
  int? _picked;
  bool _hint = false;
  List<int> _orderPicked = [];

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final info = quran.surah(widget.surah);
    return AppScreen(
      title: context.l.surahNamed(info.name),
      rafiq: false,
      footer: AppButton(
        context.l.nextQuestion,
        onTap: () {
          setState(() {
            _ayah = _ayah >= info.count - 1 ? 1 : _ayah + 1;
            _picked = null;
            _hint = false;
            _orderPicked = [];
          });
        },
      ),
      children: [
        _SurahSwitch(surah: widget.surah, route: (n) => '/test/surah?surah=$n'),
        Segmented(
          items: [context.l.modeComplete, context.l.modeOrder, context.l.modeNext],
          selected: _mode,
          onChanged:
              (v) => setState(() {
                _mode = v;
                _picked = null;
                _orderPicked = [];
              }),
        ),
        ...switch (_mode) {
          0 => _complete(quran, info),
          1 => _order(quran, info),
          _ => _nextAyah(quran, info),
        },
        Muted(context.l.fromMushaf, center: true),
      ],
    );
  }

  List<Widget> _complete(QuranData quran, SurahInfo info) {
    final words = quran.ayah(widget.surah, _ayah).split(' ');
    final gap = words.length > 3 ? words.length ~/ 2 : words.length - 1;
    final answer = words[gap];
    final otherAyah = _ayah < info.count ? _ayah + 1 : 1;
    final others = quran.ayah(widget.surah, otherAyah).split(' ');
    final options = {answer, others.first, others.last}.toList()..sort();
    return [
      AppCard(
        child: Column(
          children: [
            QuranText(
              '${words.take(gap).join(' ')} \u0640\u0640\u0640\u0640\u0640 ${words.skip(gap + 1).join(' ')}',
              size: 14,
            ),
            RefLine(context.ayahLabel(widget.surah, _ayah)),
          ],
        ),
      ),
      for (var i = 0; i < options.length; i++)
        OptionTile(
          options[i],
          quran: true,
          selected: _picked != null && options[i] == answer,
          onTap: () async {
            setState(() => _picked = i);
            await ref
                .read(storeProvider)
                .saveAttempt('surah', '${widget.surah}:$_ayah:$gap', options[i] == answer);
          },
          trailing:
              _picked == i && options[i] != answer ? Icon(Ic.x, size: 13.u, color: context.tone.clay) : null,
        ),
      if (!_hint)
        AppButton(context.l.hint, tone: ButtonTone.text, onTap: () => setState(() => _hint = true))
      else
        Muted(context.l.hintFirstLetter(normalizeArabic(answer).characters.first), center: true),
    ];
  }

  List<Widget> _order(QuranData quran, SurahInfo info) {
    final start = _ayah;
    final span = [for (var a = start; a < start + 3 && a <= info.count; a++) a];
    final shuffled = [...span]..sort((a, b) => (a * 7 % 5).compareTo(b * 7 % 5));
    final done = _orderPicked.length == span.length;
    final right = done && List.generate(span.length, (i) => _orderPicked[i] == span[i]).every((v) => v);
    return [
      Heading(context.l.orderAsk),
      for (final a in shuffled)
        OptionTile(
          quran.slice(widget.surah, a, 0, quran.ayah(widget.surah, a).split(' ').length.clamp(0, 5)),
          quran: true,
          selected: _orderPicked.contains(a),
          trailing: _orderPicked.contains(a) ? Text('${_orderPicked.indexOf(a) + 1}') : null,
          onTap:
              () => setState(() {
                if (!_orderPicked.remove(a)) _orderPicked.add(a);
              }),
        ),
      if (done)
        InfoCard(
          color: right ? context.tone.sage : context.tone.amberLight,
          child: Body(right ? context.l.correctWord : context.l.orderTryAgain, size: 10),
        ),
    ];
  }

  List<Widget> _nextAyah(QuranData quran, SurahInfo info) {
    final next = _ayah < info.count ? _ayah + 1 : 1;
    return [
      Heading(context.l.nextAyahAsk),
      AyahCard(surah: widget.surah, ayah: _ayah, size: 13),
      if (_picked == null)
        AppButton(context.l.showNextAyah, tone: ButtonTone.soft, onTap: () => setState(() => _picked = 0))
      else ...[
        AyahCard(surah: widget.surah, ayah: next, size: 13),
        Row(
          children: [
            Expanded(
              child: AppButton(
                context.l.iKnewIt,
                tone: ButtonTone.soft,
                onTap:
                    () => ref.read(storeProvider).saveAttempt('surah', '${widget.surah}:$_ayah:next', true),
              ),
            ),
            SizedBox(width: 5.u),
            Expanded(
              child: AppButton(
                context.l.iDidnt,
                tone: ButtonTone.outline,
                onTap:
                    () => ref.read(storeProvider).saveAttempt('surah', '${widget.surah}:$_ayah:next', false),
              ),
            ),
          ],
        ),
      ],
    ];
  }
}

/// Uses the device's speech recognition, so the voice stays local.
/// It reports which words matched; tajweed judgement is left to a qualified
/// reader, and the screen is explicit about that.
class ReciteScreen extends ConsumerStatefulWidget {
  const ReciteScreen({required this.surah, required this.ayah, super.key});

  final int surah;
  final int ayah;

  @override
  ConsumerState<ReciteScreen> createState() => _ReciteScreenState();
}

class _ReciteScreenState extends ConsumerState<ReciteScreen> {
  bool _listening = false;
  bool _hide = false;
  String _heard = '';
  bool _finished = false;
  late final SpeechService _speech;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechServiceProvider);
  }

  Future<void> _toggle() async {
    if (_listening) {
      // Stopping closes the session through onResult, which settles the state.
      await _speech.stop();
      return;
    }
    if (!await _speech.available()) {
      if (mounted) showNote(context, context.l.speechUnavailable);
      return;
    }
    setState(() {
      _listening = true;
      _heard = '';
      _finished = false;
    });
    await _speech.listen(
      onResult: (words, done) {
        if (!mounted) return;
        setState(() {
          _heard = words;
          if (done) {
            _listening = false;
            _finished = words.isNotEmpty;
          }
        });
        if (done && words.isEmpty) noteSpeechMiss(context, _speech.lastMiss);
      },
    );
  }

  @override
  void dispose() {
    unawaited(_speech.stop());
    super.dispose();
  }

  Future<void> _save(int correct, int total) async {
    final store = ref.read(storeProvider);
    final items = await store.hifzItems();
    final item = items.where((i) => i.id == '${widget.surah}:${widget.ayah}').firstOrNull;
    if (item != null) await store.reviewAyah(item, correct: correct == total, source: 'speech');
    if (mounted)
      context.pushReplacement(
        '/test/result?surah=${widget.surah}&ayah=${widget.ayah}&correct=$correct&total=$total&heard=${Uri.encodeComponent(_heard)}',
      );
  }

  @override
  Widget build(BuildContext context) {
    final words = ref.watch(contentProvider).quran.ayah(widget.surah, widget.ayah).split(' ');
    final states = alignRecitation(words, _heard);
    final correct = states.where((s) => s == WordState.correct).length;
    return AppScreen(
      title: context.l.reciteVoice,
      rafiq: false,
      footer:
          _finished
              ? AppButton(context.l.seeResult, onTap: () => _save(correct, words.length))
              : AppButton(
                _listening ? context.l.finishRecite : context.l.startRecite,
                icon: _listening ? Ic.square : Ic.mic,
                onTap: _toggle,
              ),
      children: [
        _SurahSwitch(surah: widget.surah, route: (n) => '/test/recite?surah=$n&ayah=1'),
        Center(child: Pill(context.l.voiceStaysLocal, icon: Ic.lock)),
        AppCard(
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                textDirection: TextDirection.rtl,
                spacing: 6.u,
                runSpacing: 4.u,
                children: [
                  for (var i = 0; i < words.length; i++)
                    AnimatedDefaultTextStyle(
                      duration: Motion.fast,
                      style: TextStyle(
                        fontFamily: AppFonts.quran,
                        fontSize: 16.u,
                        height: 1.9,
                        color: switch (states[i]) {
                          WordState.correct => context.tone.pine,
                          WordState.missed => context.tone.clay,
                          WordState.pending => _hide ? Colors.transparent : context.tone.muted,
                        },
                      ),
                      child: Text(words[i]),
                    ),
                ],
              ),
              RefLine(context.ayahLabel(widget.surah, widget.ayah)),
            ],
          ),
        ),
        Muted(context.l.wordsColor, center: true),
        AppButton(
          _hide ? context.l.showAyat : context.l.hideAyat,
          tone: ButtonTone.soft,
          onTap: () => setState(() => _hide = !_hide),
        ),
      ],
    );
  }
}

class ReciteResultScreen extends ConsumerWidget {
  const ReciteResultScreen({
    required this.surah,
    required this.ayah,
    required this.correct,
    required this.total,
    required this.heard,
    super.key,
  });

  final int surah;
  final int ayah;
  final int correct;
  final int total;
  final String heard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(contentProvider).quran.ayah(surah, ayah).split(' ');
    final states = alignRecitation(words, heard);
    final missed = [
      for (var i = 0; i < words.length; i++)
        if (states[i] != WordState.correct) words[i],
    ];
    return AppScreen(
      title: context.l.resultTitle,
      rafiq: false,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              context.l.correctAndRetry,
              onTap: () => context.pushReplacement('/test/recite?surah=$surah&ayah=$ayah'),
            ),
          ),
          SizedBox(width: 5.u),
          Expanded(
            child: AppButton(
              context.l.showToReader,
              tone: ButtonTone.outline,
              onTap: () => context.push('/maqraa'),
            ),
          ),
        ],
      ),
      children: [
        Center(child: Pill(context.ayahLabel(surah, ayah))),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Heading(context.l.memorization)),
                  SizedBox(width: 6.u),
                  Heading(context.l.xOfY(correct, total), size: 12),
                ],
              ),
              SizedBox(height: 4.u),
              ProgressBar(total == 0 ? 0 : correct / total),
              SizedBox(height: 3.u),
              Muted(missed.isEmpty ? context.l.allInPlace : context.l.wordsToReview),
              if (missed.isNotEmpty)
                Wrap(
                  spacing: 6.u,
                  runSpacing: 6.u,
                  children: [
                    for (final w in missed)
                      Text(
                        w,
                        style: TextStyle(
                          fontFamily: AppFonts.quran,
                          fontSize: 14.u,
                          height: 1.9,
                          color: context.tone.clay,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                context.l.sheikhVoice,
                icon: Ic.volume2,
                tone: ButtonTone.soft,
                onTap: () => ref.read(quranAudioProvider).playAyah(context, surah, ayah),
              ),
            ),
            SizedBox(width: 5.u),
            Expanded(
              child: AppButton(
                context.l.repeat3,
                icon: Ic.repeat,
                tone: ButtonTone.soft,
                onTap: () => ref.read(quranAudioProvider).playAyah(context, surah, ayah, repeat: 3),
              ),
            ),
          ],
        ),
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.pronunciationTajweed), Body(context.l.tajweedHonest, size: 9.8)],
          ),
        ),
      ],
    );
  }
}

class RetakeScreen extends ConsumerWidget {
  const RetakeScreen({required this.correct, required this.total, super.key});

  final int correct;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppScreen(
      title: context.l.retakeTitle,
      rafiq: false,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              context.l.retakeAgain,
              onTap: () => context.pushReplacement('/test/quiz?retry=1'),
            ),
          ),
          SizedBox(width: 5.u),
          Expanded(
            child: AppButton(
              context.l.enoughToday,
              tone: ButtonTone.outline,
              onTap: () => context.go('/home'),
            ),
          ),
        ],
      ),
      children: [
        Muted(context.l.retakeSub, size: 10),
        AppCard(
          child: Column(children: [KeyValueRow(context.l.thisAttempt, context.l.xOfY(correct, total))]),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.willReview), Muted(context.l.reviewSchedule, size: 10)],
          ),
        ),
        Muted(context.l.savedInLog, center: true),
      ],
    );
  }
}
