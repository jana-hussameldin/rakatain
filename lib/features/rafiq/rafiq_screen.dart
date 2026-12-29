import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/app/routes.dart';
import 'package:rakatain/core/content/share_texts.dart';
import 'package:rakatain/core/content/answers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/content/knowledge.dart';
import 'package:rakatain/core/content/reciters.dart';
import 'package:rakatain/core/content/verse_locator.dart';
import 'package:rakatain/core/content/search.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/domain/rafiq_intents.dart';
import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/domain/qiyam_plan.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/chapters.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/quran/quran_index_screens.dart';
import 'package:rakatain/features/rafiq/rafiq_rules.dart';
import 'package:rakatain/features/rafiq/topic_finder.dart';
import 'package:rakatain/features/rafiq/rafiq_stream.dart';
import 'package:rakatain/features/library/verse_screens.dart';
import 'package:rakatain/features/rafiq/reader_context.dart';
import 'package:rakatain/features/sahaba/sahaba_screens.dart';
import 'package:rakatain/features/worship/content_search.dart';

/// The kinds of question offered as buttons when Rafiq opens.
enum _Mode { verse, tafsir, listen, topic, hadith, dua, story, open, guide, fiqh, free }

({IconData icon, String title, String sub, String hint}) _modeInfo(BuildContext context, _Mode mode) {
  final l = context.l;
  return switch (mode) {
    _Mode.verse => (icon: Ic.search, title: l.modeVerse, sub: l.modeVerseSub, hint: l.modeVerseHint),
    _Mode.tafsir => (icon: Ic.bookOpen, title: l.modeTafsir, sub: l.modeTafsirSub, hint: l.modeTafsirHint),
    _Mode.listen => (icon: Ic.headphones, title: l.modeListen, sub: l.modeListenSub, hint: l.modeListenHint),
    _Mode.topic => (icon: Ic.bookMarked, title: l.modeTopic, sub: l.modeTopicSub, hint: l.modeTopicHint),
    _Mode.hadith => (icon: Ic.bookText, title: l.modeHadith, sub: l.modeHadithSub, hint: l.modeHadithHint),
    _Mode.dua => (icon: Ic.handHeart, title: l.modeDua, sub: l.modeDuaSub, hint: l.modeDuaHint),
    _Mode.story => (icon: Ic.library, title: l.modeStory, sub: l.modeStorySub, hint: l.modeStoryHint),
    _Mode.open => (icon: Ic.layoutGrid, title: l.modeOpen, sub: l.modeOpenSub, hint: l.modeOpenHint),
    _Mode.guide => (icon: Ic.compass, title: l.modeGuide, sub: l.modeGuideSub, hint: l.modeGuideHint),
    _Mode.fiqh => (icon: Ic.shieldCheck, title: l.modeFiqh, sub: l.modeFiqhSub, hint: l.modeFiqhHint),
    _Mode.free => (icon: Ic.messageCircle, title: l.modeFree, sub: l.modeFreeSub, hint: l.modeFreeHint),
  };
}

class _Action {
  const _Action(this.label, this.run);
  final String label;
  final FutureOr<void> Function() run;
}

enum _Miss { offline, limit, other }

class _Message {
  _Message.mine(this.text) : mine = true, actions = const [], extra = null;
  _Message.reply(this.text, {this.actions = const [], this.extra}) : mine = false;

  final bool mine;
  String text;
  List<_Action> actions;
  Widget? extra;

  /// Set when the message is added: its row id, when it was said, and for a
  /// reply the question it answered.
  String? id;
  int at = 0;
  String? ask;

  /// Loaded from the saved conversation rather than said in this session.
  bool restored = false;

  bool get rich => extra != null || actions.isNotEmpty;
}

/// Kept at the end of a saved reply: the verses it showed, so a restored
/// conversation shows them again instead of an introduction with nothing
/// after it.
final _versesMark = RegExp(r'\n?\u27E6([0-9:,\-]+)\u27E7$');

/// The verses shown inside a reply's cards, as "surah:ayah" or
/// "surah:ayah-to".
List<String> _versesIn(Widget? w) => switch (w) {
  null => const [],
  AyahCard(:final surah, :final ayah, :final to) => ['$surah:$ayah${to == null ? '' : '-$to'}'],
  Flex(:final children) => [for (final c in children) ..._versesIn(c)],
  Padding(:final Widget? child) ||
  Pressable(:final Widget? child) ||
  SizedBox(:final Widget? child) ||
  Align(:final Widget? child) ||
  Container(:final Widget? child) ||
  Flexible(:final Widget? child) => _versesIn(child),
  _ => const [],
};

Widget? _versesCard(List<String> refs) {
  final cards = <Widget>[];
  for (final r in refs) {
    final m = RegExp(r'^(\d+):(\d+)(?:-(\d+))?$').firstMatch(r);
    if (m == null) continue;
    cards.add(
      Padding(
        padding: EdgeInsets.only(bottom: 8.u),
        child: AyahCard(
          surah: int.parse(m[1]!),
          ayah: int.parse(m[2]!),
          to: m[3] == null ? null : int.parse(m[3]!),
          size: 12,
        ),
      ),
    );
  }
  if (cards.isEmpty) return null;
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: cards);
}

/// Every lesson in the app as passages Rafiq can answer from, offline.
final appKnowledgeProvider = FutureProvider((ref) async {
  final content = ref.watch(contentProvider);
  final bundle = ref.read(assetBundleProvider);
  final understand = jsonDecode(await bundle.loadString('assets/content/understand.json')) as Json;
  final sahaba = jsonDecode(await bundle.loadString('assets/content/sahaba.json')) as List;
  final topics = jsonDecode(await bundle.loadString('assets/content/topics.json')) as Json;
  final lexicon = content.rafiqLexicon;
  List<String> words(Object? list) => (list as List? ?? const []).cast<String>();
  return AppKnowledge.fromContent(
    fiqh: content.fiqh,
    seerah: content.seerah,
    tajweed: content.tajweed,
    quiz: content.quiz,
    understand: (understand['sections'] as List).cast<Json>(),
    sahaba: sahaba.cast<Json>(),
    ignore: [...words(topics['filler']), ...words(lexicon['knowledgeIgnore'])],
    alias: (lexicon['knowledgeAlias'] as Map? ?? const {}).cast<String, String>(),
    how: words(lexicon['knowledgeHow']),
    howHeads: words(lexicon['knowledgeHowHeads']),
    quizSkip: words(lexicon['knowledgeQuizSkip']),
  );
});

/// Answers from the reviewed topics, the mushaf and sound hadith only.
final localAnswererProvider = FutureProvider((ref) async {
  final content = ref.watch(contentProvider);
  final index = jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/topics.json')) as Json;
  final answerer = LocalAnswerer(
    subjects: [for (final j in (index['subjects'] as List).cast<Json>()) VerseSubject.fromJson(j)],
    quran: content.quran,
    soundHadith: {
      for (final h in content.hadith.values)
        if (!(h.grade ?? '').contains('\u0636\u0639\u064A\u0641')) h.id: h.text,
    },
    filler: (index['filler'] as List).cast<String>(),
    commit: (index['commit'] as List? ?? const []).cast<String>(),
  );
  // The word index over the whole mushaf is built once, in a background
  // isolate, instead of on the UI isolate during the first local search.
  answerer.primeMushafIndex(
    await compute(_mushafWords, [
      for (final s in content.quran.surahs)
        for (var a = 1; a <= s.count; a++) content.quran.ayah(s.number, a),
    ]),
  );
  return answerer;
});

/// The normalised, article-free words of every verse, in mushaf order.
List<List<String>> _mushafWords(List<String> ayahs) => [
  for (final ayah in ayahs) [for (final word in normalizeArabic(ayah).split(' ')) bareWord(word)],
];

final rafiqMatcherProvider = Provider((ref) {
  final content = ref.watch(contentProvider);
  return RafiqMatcher(content.quran.surahs.map((s) => s.name).toList(), content.rafiqLexicon);
});

/// The fixed commands are understood on the
/// device. Religious text always comes from the bundled content by id, never from
/// a model, and rulings are referred to people qualified to give them.
class RafiqScreen extends ConsumerStatefulWidget {
  const RafiqScreen({this.ask, super.key});

  /// A question to send as soon as the screen opens, from a shortcut.
  final String? ask;

  @override
  ConsumerState<RafiqScreen> createState() => _RafiqScreenState();
}

class _RafiqScreenState extends ConsumerState<RafiqScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final List<_Message> _messages = [];

  /// A new set of suggestion chips on every visit.
  final _seed = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  bool _listening = false;

  /// The kind of question picked from the buttons; kept until changed, so
  /// several verses can be looked up one after another.
  _Mode? _mode;

  void _pickMode(_Mode mode) {
    setState(() => _mode = mode);
    _focus.requestFocus();
  }

  Future<void> _showModes() async {
    final picked = await showModalBottomSheet<_Mode>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(11.u, 0, 11.u, 12.u),
          child: _ModeGrid(onPick: (m) => Navigator.of(sheet).pop(m)),
        ),
      ),
    );
    if (picked != null && mounted) _pickMode(picked);
  }

  bool _thinking = false;
  bool _talking = false;
  Timer? _talkTimer;

  /// Why the last model call failed, kept only for admins.
  String? _failure;

  /// What kept the model from answering the last question.
  _Miss _miss = _Miss.other;

  /// The id this install is known by when nobody is signed in.
  String? _device;

  RafiqMood get _mood => _listening
      ? RafiqMood.listening
      : _thinking
      ? RafiqMood.thinking
      : _talking
      ? RafiqMood.talking
      : _messages.isEmpty
      ? RafiqMood.greeting
      : RafiqMood.idle;

  @override
  void initState() {
    super.initState();
    // The device answerer (with its mushaf index) and the reader snapshot are
    // prepared while the reader types, not while they wait for a reply.
    unawaited(ref.read(localAnswererProvider.future));
    unawaited(ref.read(readerFactsProvider.future));
    _scroll.addListener(_watchScroll);
    unawaited(_restore());
  }

  /// The saved conversation comes back first, then any question this page was
  /// opened with joins it. Messages from the account's other devices arrive
  /// with the sync and are shown if the reader has not started typing.
  Future<void> _restore() async {
    final store = ref.read(storeProvider);
    _showHistory(await store.rafiqHistory());
    final ask = widget.ask?.trim();
    if (mounted && ask != null && ask.isNotEmpty && ask.length <= 900) unawaited(_send(ask));
    final before = _messages.length;
    await ref.read(syncServiceProvider).run().timeout(const Duration(seconds: 6), onTimeout: () {});
    if (!mounted || _messages.length != before || _messages.any((m) => !m.restored)) return;
    _showHistory(await store.rafiqHistory());
  }

  void _showHistory(List<DbRow> rows) {
    if (!mounted) return;
    final restored = [
      for (final row in rows)
        if (row['mine'] == 1)
          (_Message.mine(row['body']! as String)
            ..id = row['id']! as String
            ..at = row['at']! as int
            ..restored = true)
        else
          (_Message.reply(
              (row['body']! as String).replaceFirst(_versesMark, ''),
              extra: _versesCard(_versesMark.firstMatch(row['body']! as String)?.group(1)?.split(',') ?? const []),
              actions: [
                if (row['ask'] case final String ask when row['rich'] == 1)
                  _Action(context.l.rafiqShowAgain, () => _ask(ask)),
              ],
            )
            ..id = row['id']! as String
            ..at = row['at']! as int
            ..ask = row['ask'] as String?
            ..restored = true),
    ];
    for (final m in restored) {
      _saved[m.id!] = _signature(m);
    }
    setState(() {
      _messages
        ..removeWhere((m) => m.restored)
        ..insertAll(0, restored);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// What was last written for each message, so only changes are saved.
  final Map<String, String> _saved = {};

  /// The question being answered, attached to every reply it produces.
  String? _asking;

  String _signature(_Message m) => '${m.text.length}:${m.text.hashCode}:${m.rich}';

  /// Saves the messages that are new or changed. A reply still streaming is
  /// saved again when it finishes; an empty bubble is never saved.
  void _persist() {
    final store = ref.read(storeProvider);
    var wrote = false;
    for (final m in _messages) {
      final id = m.id;
      if (id == null || m.text.trim().isEmpty) continue;
      final signature = _signature(m);
      if (_saved[id] == signature) continue;
      _saved[id] = signature;
      wrote = true;
      final verses = m.mine ? const <String>[] : _versesIn(m.extra).take(8).toList();
      final body = verses.isEmpty ? m.text : '${m.text}\n\u27E6${verses.join(',')}\u27E7';
      unawaited(store.saveRafiqMessage(id: id, mine: m.mine, body: body, at: m.at, ask: m.ask, rich: m.rich));
    }
    if (wrote) unawaited(ref.read(syncServiceProvider).run());
  }

  /// Shown while the reader is more than a screen's worth above the end.
  bool _awayFromEnd = false;

  void _watchScroll() {
    if (!_scroll.hasClients) return;
    final away = _scroll.position.maxScrollExtent - _scroll.offset > 240;
    if (away != _awayFromEnd) setState(() => _awayFromEnd = away);
  }

  void _toEnd() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(_scroll.position.maxScrollExtent, duration: Motion.medium, curve: Motion.enter);
  }

  void _clearConversation() {
    setState(() {
      _messages.clear();
      _saved.clear();
    });
  }

  @override
  void dispose() {
    _talkTimer?.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _add(_Message m) {
    final store = ref.read(storeProvider);
    // Strictly increasing, so two messages added in the same millisecond keep
    // their order when the conversation is loaded again.
    final last = _messages.isEmpty ? 0 : _messages.last.at;
    m
      ..id ??= store.newId()
      ..at = m.at == 0 ? max(store.now.millisecondsSinceEpoch, last + 1) : m.at;
    if (!m.mine) m.ask ??= _asking;
    setState(() {
      _messages.add(m);
      if (!m.mine) _talking = true;
    });
    if (!m.mine) {
      _talkTimer?.cancel();
      _talkTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _talking = false);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients)
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: Motion.medium, curve: Motion.enter);
    });
  }

  /// The reader's question is answered on the device first: the fixed commands,
  /// the curated subjects, the app map and the content search all answer here.
  /// The model is the last resort, and only for what the rules could not settle.
  Future<void> _send(String raw, {bool chip = false}) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    _asking = text;
    try {
      await _answer(text, chip: chip);
    } finally {
      if (mounted) _persist();
    }
  }

  /// A suggestion tapped under a reply is a whole question already, so it is
  /// answered as written, not as a search in whichever mode is selected.
  Future<void> _ask(String question) => _send(question, chip: true);

  Future<void> _answer(String text, {bool chip = false}) async {
    _input.clear();
    _add(_Message.mine(text));
    if (_mode case final mode? when mode != _Mode.free && !chip) {
      await _answerInMode(mode, text);
      return;
    }
    await _resolve(text);
  }

  /// A question asked from one of the mode buttons: the reader has said what
  /// kind of answer they want, so it is not guessed from the words.
  Future<void> _answerInMode(_Mode mode, String text) async {
    final l = context.l;
    switch (mode) {
      case _Mode.verse:
        if (!_showFoundVerses(text, strict: false)) _add(_Message.reply(l.rafiqVerseNone));
      case _Mode.tafsir:
        if (!await _showTafsir(text, strict: false)) _add(_Message.reply(l.rafiqTafsirNone));
      case _Mode.listen:
        if (!await _playSurahNamed(text)) _add(_Message.reply(l.rafiqSurahNotFound));
      case _Mode.topic:
        await _resolve('${l.ayahStartTopic}$text');
      case _Mode.hadith:
        await _resolve('${l.modeHadithPrefix} $text');
      case _Mode.dua:
        await _resolve(l.duaFor(text));
      case _Mode.story:
        await _resolve('${l.modeStoryPrefix} $text');
      case _Mode.open:
        await _resolve('${l.modeOpenPrefix} $text');
      case _Mode.guide:
        await _resolve('${l.modeGuidePrefix} $text');
      case _Mode.fiqh:
      case _Mode.free:
        await _resolve(text);
    }
  }

  Future<void> _resolve(String text) async {
    // "Not what I meant": the question before is asked again of the model,
    // told that the last answer missed, so the reply is a different one.
    if (rafiqMissedPoint(text)) {
      final earlier = _messages.reversed.skip(1).where((m) => m.mine && !rafiqMissedPoint(m.text)).firstOrNull;
      if (earlier != null) {
        final retry =
            '${earlier.text}\n'
            '(The previous answer was not what I meant. Read my question again, think about what I most likely '
            'mean, and answer it differently and directly. Do not repeat the previous answer.)';
        if (await _askModel(retry)) return;
        if (!mounted) return;
      }
      _add(_Message.reply(context.l.rafiqMissedPoint));
      return;
    }

    // "شغلي سورة يس" plays the surah and "افتح يس" opens it, before any
    // search reads "يس" as letters to look for in verses.
    if (await _surahCommand(text)) return;
    if (!mounted) return;

    // Open requests are asked back with a few choices instead of guessed:
    // a verse to share with no subject, a dua for nothing named yet, a fiqh
    // question not asked yet.
    if (await _shareAnswer(text)) return;
    if (!mounted) return;

    // "معنى اسم الله المتين" asks for one of the divine names, even though a
    // verse also holds the word: the name's own page answers it.
    final divine = ref.read(contentProvider).rafiqLexicon['divineName'];
    if (divine is String &&
        normalizeArabic(text).contains(normalizeArabic(divine)) &&
        await _nameAnswer(const RafiqIntent(RafiqIntentType.unknown), text)) {
      return;
    }
    if (!mounted) return;

    // A verse quoted in the question is found before anything reads its words
    // as a subject: "قم الليل إلا قليلا" is Al-Muzzammil 2, not a talk about
    // night prayer.
    if (rafiqAsksTafsir(text) && await _showTafsir(text, strict: true)) return;
    if (!mounted) return;
    if (_showFoundVerses(text, strict: true)) return;
    if (rafiqBareAyahAsk(text)) {
      final l = context.l;
      _add(
        _Message.reply(
          l.rafiqAskAyah,
          actions: [
            _Action(l.ayahChoiceTopic, () => _prefill(l.ayahStartTopic)),
            _Action(l.ayahChoiceWhere, () => _prefill(l.ayahStartWhere)),
            _Action(l.ayahChoiceCount, () => _prefill(l.ayahStartCount)),
            _Action(l.ayahChoiceTafsir, () => _prefill(l.ayahStartTafsir)),
            _Action(l.ayahChoiceShare, () => _ask(l.ayahChoiceShare)),
          ],
        ),
      );
      return;
    }
    if (rafiqCountAsk(text) case final word?) {
      final found = ref.read(_verseLocatorProvider).countWord(word);
      final l = context.l;
      if (found.times == 0) {
        _add(_Message.reply(l.rafiqCountNone(word)));
        return;
      }
      final quran = ref.read(contentProvider).quran;
      final bySurah = <int, int>{};
      for (final v in found.verses) {
        bySurah[v.surah] = (bySurah[v.surah] ?? 0) + 1;
      }
      final top = bySurah.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      _add(
        _Message.reply(
          l.rafiqCountFound(
            word,
            toArabicDigits(found.times),
            toArabicDigits(found.verses.length),
            toArabicDigits(bySurah.length),
          ),
          extra: Stacked(
            children: [
              Muted(l.rafiqCountMost, size: 9),
              SizedBox(height: 3.u),
              Wrap(
                spacing: 4.u,
                runSpacing: 4.u,
                children: [
                  for (final e in top.take(6))
                    Pill(
                      '${quran.surah(e.key).name} (${toArabicDigits(e.value)})',
                      size: 9,
                      onTap: () => context.push('/mushaf?surah=${e.key}&visit=1'),
                    ),
                ],
              ),
              SizedBox(height: 8.u),
              for (final v in found.verses.take(3))
                Padding(
                  padding: EdgeInsets.only(bottom: 8.u),
                  child: AyahCard(surah: v.surah, ayah: v.ayah, size: 12),
                ),
              Muted(l.rafiqCountNote, size: 8.5),
            ],
          ),
        ),
      );
      return;
    }
    if (rafiqBareDuaAsk(text)) {
      final l = context.l;
      _add(
        _Message.reply(
          l.rafiqAskDuaFor,
          actions: [
            for (final c in [
              l.duaForRizq,
              l.duaForExams,
              l.duaForWorry,
              l.duaForSick,
              l.duaForTravel,
              l.duaForParents,
              l.duaForDead,
            ])
              _Action(c, () => _ask(l.duaFor(c))),
          ],
        ),
      );
      return;
    }
    if (rafiqBareTopic(text) case final bare?) {
      await _bareAnswer(bare, text);
      return;
    }
    if (rafiqBareFiqhAsk(text)) {
      final l = context.l;
      _add(
        _Message.reply(
          l.rafiqAskFiqh,
          actions: [
            for (final c in [l.fiqhPrayer, l.fiqhFasting, l.fiqhPurity, l.fiqhZakat, l.fiqhDealings, l.fiqhFamily])
              _Action(c, () => _prefill(l.fiqhAbout(c))),
          ],
        ),
      );
      return;
    }

    final intent = ref.read(rafiqMatcherProvider).match(text);

    // Safety and the reader's own log never leave the device.
    if (_local.contains(intent.type)) return _respond(intent, text);

    // A ruling is the one question where the model adds what the bundled
    // content cannot: it is asked with evidence search, and the scholars are
    // offered when it cannot answer.
    if (intent.type == RafiqIntentType.needsHuman) {
      if (await _knowledgeAnswer(text)) return;
      if (mounted) _referToScholars(text);
      return;
    }

    if (_routineAnswer(text)) return;
    if (await _howtoAnswer(text)) return;
    if (!mounted) return;
    if (await _qiyamAnswer(text)) return;
    if (!mounted) return;

    // Naming a child, a prophet's story, a surah and zakat each have an
    // answer of their own, read from the bundled, sourced content.
    if (await _namingAnswer(text)) return;
    if (!mounted) return;
    if (await _companionAnswer(text)) return;
    if (!mounted) return;
    if (await _storyAnswer(text)) return;
    if (!mounted) return;
    if (await _surahAnswer(intent, text)) return;
    if (!mounted) return;
    if (rafiqZakatRequest(text)) {
      _add(_Message.reply(context.l.rafiqZakat, actions: [_Action(context.l.zakatTitle, () => _visit('/zakat'))]));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _visit('/zakat');
      });
      return;
    }

    // A divine name written in full is an exact lookup, whatever else is said.
    if (await _nameAnswer(intent, text)) return;
    if (!mounted) return;

    // A screen named in full and asked for ("افتحلي خلق الأسبوع"), or named
    // alone, opens before any intent that shares one of its words.
    if (await _namedScreen(text)) return;
    if (!mounted) return;

    // Every fixed command, and every intent that has an answer of its own.
    if (intent.type != RafiqIntentType.unknown && (!_commands.contains(intent.type) || _isCommand(text))) {
      return _respond(intent, text);
    }

    // "Where do I find ..." is a lookup in the app map.
    if (await _guideAnswer(text)) return;
    if (!mounted) return;

    // "Which surahs mention Lut's people": every verse that names them, found in
    // the mushaf itself, so the list is complete and never guessed.
    if (await _mentionAnswer(text)) return;
    if (!mounted) return;

    // A phrase from the Quran, typed from memory: where it is, from the mushaf.
    if (_verseAnswer(text)) return;

    // "دعاء للمذاكرة", "دعاء السفر": the app's own sourced duas for that
    // situation, never a model's recollection of one.
    if (_situationDuas(text)) return;

    // "What does the Quran or the Sunnah say about sleep": the verses that use
    // the word and the hadith of the bundled collections, each with its source.
    if (await _topicAnswer(text)) return;
    if (!mounted) return;

    // A lesson of the app that covers the question: fiqh, seerah, tajweed,
    // the companions, the meaning of the prayer, the quiz answers.
    if (await _knowledgeAnswer(text)) return;
    if (!mounted) return;

    // The curated subjects and the mushaf's own words, when they are sure of
    // themselves; a question of "why" or "is it allowed" is not settled by a
    // word search, so it goes on to the model.
    final local = (await ref.read(localAnswererProvider.future)).answer(text);
    if (!mounted) return;
    final asksWhy = rafiqAsksQuestion(text) || rafiqConversational(text);
    final asksHow = rafiqAsksHow(text);
    if (!asksHow && !local.isEmpty && rafiqConfident(local) && (!asksWhy || local.subject != null)) {
      return _showLocal(local, text);
    }
    if (!asksWhy && _showSearch(text)) return;

    // What the rules could not settle is what the model is for.
    if (await _askModel(text)) return;
    if (!mounted) return;

    // Nothing answered: the best the device has, then an honest miss. A
    // greeting is greeted back, never answered with a text that shares a word.
    if (rafiqGreeting(text)) return _add(_Message.reply(context.l.rafiqGreetBack));
    // A question gets no text that merely shares a word with it: an honest
    // "not now" is better than a hadith about something else.
    if ((!asksWhy || (asksHow && local.subject != null)) && !local.isEmpty && rafiqConfident(local)) {
      return _showLocal(local, text);
    }
    if (!asksWhy && _showSearch(text)) return;
    _showMiss(text);
  }

  /// Handled on the device whatever the network: safety and the reader's own log.
  static const _local = {RafiqIntentType.distress, RafiqIntentType.logPrayer};

  /// Commands that open a screen, done at once when they are said briefly.
  static const _commands = {
    RafiqIntentType.openSurah,
    RafiqIntentType.openPage,
    RafiqIntentType.adhkar,
    RafiqIntentType.qibla,
    RafiqIntentType.prayerTimes,
  };

  static bool _isCommand(String text) => text.split(RegExp(r'\s+')).length <= 4;

  bool _seeksRuling(String text) {
    final words = ref.read(contentProvider).rafiqLexicon['ruling'];
    return words is List && words.cast<String>().any(normalizeArabic(text).contains);
  }

  bool _religious(String text) => rafiqReligious(ref.read(contentProvider).rafiqLexicon, text);

  /// A passage from one of the app's lessons, shown as it was reviewed, with
  /// its source and the lesson it came from. A question of a ruling also gets
  /// the scholars, since a lesson states the rule and not the reader's case.
  Future<bool> _knowledgeAnswer(String text) async {
    final AppKnowledge knowledge;
    try {
      knowledge = await ref.read(appKnowledgeProvider.future);
    } on Object {
      return false;
    }
    if (!mounted) return false;
    final hit = knowledge.best(text);
    if (hit == null) return false;
    final l = context.l;
    final ruling = _seeksRuling(text);
    _add(
      _Message.reply(
        [
          l.rafiqFromLesson(hit.section == null ? hit.title : '${hit.title}: ${hit.section}'),
          hit.text,
          if (hit.source case final source?) l.rafiqSourceLine(source),
          if (ruling) l.rafiqLessonRuling,
        ].join('\n\n'),
        actions: [
          _Action(l.open, () => context.push(hit.route)),
          if (ruling) ...[
            _Action(l.callIfta, () => ref.read(externalServiceProvider).call('107')),
            _Action(l.callAzhar, () => ref.read(externalServiceProvider).call('19906')),
          ],
        ],
      ),
    );
    return true;
  }

  /// A religious question the app cannot answer ends here, whatever the
  /// network or the daily limit: the scholars who answer for free and the
  /// sites where the reader can look.
  void _referToScholars(String text) {
    unawaited(_reportMiss(text));
    final admin = _failure;
    final open = ref.read(externalServiceProvider).open;
    _add(
      _Message.reply(
        context.l.rafiqAskScholars,
        extra: admin == null ? null : Muted(context.l.rafiqDiagnostic(admin), size: 8.4),
        actions: [
          _Action(context.l.callIfta, () => ref.read(externalServiceProvider).call('107')),
          _Action(context.l.callAzhar, () => ref.read(externalServiceProvider).call('19906')),
          _Action(context.l.rafiqOpenIftaSite, () => open('https://www.dar-alifta.org')),
          _Action(context.l.rafiqOpenDorar, () => open('https://dorar.net/hadith')),
          _Action(context.l.askTitle, () => context.push('/ask')),
        ],
      ),
    );
  }

  static const _private = {
    RafiqIntentType.distress,
    RafiqIntentType.needsHuman,
    RafiqIntentType.identity,
    RafiqIntentType.logPrayer,
    RafiqIntentType.weakHadith,
  };

  /// A divine name written in full is answered on the device with its meaning.
  /// Safety matches always pass through untouched.
  Future<bool> _nameAnswer(RafiqIntent intent, String text) async {
    if (_private.contains(intent.type)) return false;
    const nameTypes = {RafiqIntentType.explain, RafiqIntentType.unknown, RafiqIntentType.namesHelp};
    final name = nameTypes.contains(intent.type) ? _nameIn(text) : null;
    if (name == null) return false;
    final n = ref.read(contentProvider).names[name];
    final s = n['s'] as int?;
    _add(
      _Message.reply(
        context.l.rafiqNameMeaning(n['name'] as String, n['meaning'] as String),
        extra: s == null ? null : AyahCard(surah: s, ayah: n['a'] as int, size: 12),
        actions: [_Action(context.l.open, () => context.push('/names/$name'))],
      ),
    );
    return true;
  }

  /// "Where do I find ..." is answered from the app map, which knows every
  /// screen. A question about a subject is not turned into a trip to whichever
  /// screen shares a word with it.
  Future<bool> _guideAnswer(String text) async {
    final lexicon = ref.read(contentProvider).rafiqLexicon;
    final asksWhere =
        lexicon['where'] is List && (lexicon['where'] as List).cast<String>().any(normalizeArabic(text).contains);
    if (!asksWhere && !_asksToGo(text)) return false;
    final guide = await ref.read(guideProvider.future);
    final hit = guide.best(text);
    if (hit == null || !mounted) return false;
    _open(hit.title, hit.route, where: hit.where);
    return true;
  }

  Future<bool> _namedScreen(String text) async {
    // Named alone it must be the whole message, and more than one word: a
    // single word like "التوبة" is a subject to answer, not a screen to open.
    final words = normalizeArabic(text).split(' ');
    final go = _asksToGo(text);
    if (!go && (words.length < 2 || words.length > 3)) return false;
    final guide = await ref.read(guideProvider.future);
    final hit = guide.named(text);
    if (hit != null &&
        !go &&
        skeleton(hit.title) != skeleton(text) &&
        !hit.keywords.any((k) => skeleton(k) == skeleton(text))) {
      return false;
    }
    if (hit == null || !mounted) return false;
    _open(hit.title, hit.route, where: hit.where);
    return true;
  }

  /// Opens the screen right away and leaves a line in the chat to come back to.
  void _open(String title, String route, {String? where}) {
    _add(
      _Message.reply(
        where == null ? context.l.rafiqOpening(title) : context.l.rafiqOpeningWhere(title, where),
        actions: [_Action(context.l.openAgain, () => _visit(route))],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _visit(route);
    });
  }

  void _visit(String route) => openRoute(context, route);

  /// The listen button: whatever is typed is a surah's name or number.
  Future<bool> _playSurahNamed(String text) async {
    final content = ref.read(contentProvider);
    final aliases = {
      for (final MapEntry(:key, :value) in ((content.rafiqLexicon['surahAliases'] as Map?) ?? const {}).entries)
        key as String: value as int,
    };
    final found = content.quran.surahsNamed(text, aliases: aliases);
    if (found.isEmpty) return false;
    await _playSurah(found.first.number);
    return true;
  }

  Future<bool> _surahCommand(String text) async {
    final content = ref.read(contentProvider);
    final command = rafiqSurahCommand(content.quran, content.rafiqLexicon, text);
    if (command == null) return false;
    if (command.act == SurahAct.play) {
      await _playSurah(command.surah);
      return true;
    }
    final info = content.quran.surah(command.surah);
    _open(context.l.surahNamed(info.name), '/mushaf?surah=${info.number}');
    return true;
  }

  Future<void> _playSurah(int number) async {
    final info = ref.read(contentProvider).quran.surah(number);
    final mushaf = '/mushaf?surah=${info.number}';
    final reciter = reciterById(await ref.read(storeProvider).setting('reciter'));
    if (!mounted) return;
    _add(
      _Message.reply(
        context.l.rafiqPlayingSurah(info.name, reciterName(context, reciter.id)),
        actions: [
          _Action(context.l.playerTitle, () => _visit('/player')),
          _Action(context.l.surahNamed(info.name), () => _visit(mushaf)),
        ],
      ),
    );
    await ref.read(quranAudioProvider).playRange(context, info.number, 1, info.count);
  }

  bool _asksToGo(String text) {
    final verbs = ref.read(contentProvider).rafiqLexicon['go'];
    return verbs is List && verbs.cast<String>().any(normalizeArabic(text).contains);
  }

  /// Index of a divine name written in full in the text. The word "Allah" on
  /// its own is skipped since nearly every sentence carries it.
  int? _nameIn(String text) {
    // Matched on the letters as written, alif included: without it "الإسلام"
    // and "السلام" fold to the same word.
    final folded = ' ${rafiqWithoutPeace(text)} ';
    final names = ref.read(contentProvider).names;
    int? best;
    var bestLength = 0;
    for (var i = 1; i < names.length; i++) {
      final n = normalizeArabic(names[i]['name'] as String);
      if (n.length > bestLength && folded.contains(' $n ')) {
        best = i;
        bestLength = n.length;
      }
    }
    return best;
  }

  Future<void> _respond(RafiqIntent intent, String text) async {
    final quran = ref.read(contentProvider).quran;
    final store = ref.read(storeProvider);
    switch (intent.type) {
      case RafiqIntentType.openSurah:
        final s = quran.surah(intent.surah!);
        _open(context.l.surahNamed(s.name), '/mushaf?surah=${s.number}');
      case RafiqIntentType.openPage:
        final page = intent.page!.clamp(1, 604);
        _open(context.l.rafiqPage(toArabicDigits(page)), '/mushaf?page=$page');
      case RafiqIntentType.adhkar:
        _open(context.l.adhkarTitle, '/adhkar/${intent.adhkarKey}/run');
      case RafiqIntentType.prayerTimes when _asksToGo(text):
        _open(context.l.prayerTitle, '/worship');
      case RafiqIntentType.prayerTimes:
        final next = ref.read(scheduleProvider).next(store.now);
        _add(
          _Message.reply(
            context.l.rafiqNextPrayer(prayerName(context, next.prayer), clock(next.at)),
            actions: [_Action(context.l.prayerTitle, () => context.go('/worship'))],
          ),
        );
      case RafiqIntentType.qibla:
        _open(context.l.qiblaOpen, '/qibla');
      case RafiqIntentType.logPrayer:
        final profile = await store.activeProfile();
        final prayer = Prayer.values[intent.prayerIndex!];
        if (profile != null) await store.logPrayer(profile.id, store.now, prayer.index, PrayerState.onTime);
        await ref.read(remindersProvider).prayerLogged(store.now, prayer.index);
        if (mounted) _add(_Message.reply(context.l.rafiqLogged(prayerName(context, prayer))));
      case RafiqIntentType.dua:
        if (!_showSearch(text)) {
          _add(
            _Message.reply(
              context.l.rafiqDuaPick,
              actions: [_Action(context.l.anotherDua, () => context.push('/duas'))],
            ),
          );
        }
      case RafiqIntentType.whatNow:
        await _whatNow();
      case RafiqIntentType.weekReport when _asksToGo(text):
        _open(context.l.myProgress, '/progress');
      case RafiqIntentType.weekReport:
        await _week();
      case RafiqIntentType.explain:
        final position = await store.readPosition();
        final s = position?['surah'] as int? ?? 67;
        final a = position?['ayah'] as int? ?? 1;
        if (mounted)
          _add(
            _Message.reply(
              context.l.rafiqExplain,
              extra: AyahCard(surah: s, ayah: a, size: 12),
              actions: [
                _Action(context.l.actExplain, () => context.push('/ayah/$s/$a/explain')),
                _Action(context.l.repeatIt, () => context.push('/ayah/$s/$a/repeat')),
              ],
            ),
          );
      case RafiqIntentType.testMe:
        final items = await store.hifzItems();
        // "اختبرني في سورة يس" tests Yasin; otherwise what the reader is
        // memorising; with neither, the test page lets them pick the surah.
        final surah = ref.read(rafiqMatcherProvider).surahIn(text) ?? items.firstOrNull?.surah;
        if (mounted)
          _add(
            _Message.reply(
              context.l.rafiqTest(items.length),
              actions: surah == null
                  ? [_Action(context.l.pickSurah, () => context.push('/test'))]
                  : [
                      _Action(context.l.reciteVoice, () => context.push('/test/recite?surah=$surah&ayah=1')),
                      _Action(context.l.questionsWords, () => context.push('/test/surah?surah=$surah')),
                      _Action(context.l.pickSurah, () => context.push('/test')),
                    ],
            ),
          );
      case RafiqIntentType.lighten:
        _add(
          _Message.reply(
            context.l.rafiqLighten,
            actions: [
              _Action(context.l.agreeShort, () async {
                await store.setSetting(
                  'plan_light_until',
                  store.now.add(Duration(days: (DateTime.friday - store.now.weekday) % 7 + 1)).toIso8601String(),
                );
                if (mounted) _add(_Message.reply(context.l.rafiqLightDone));
              }),
            ],
          ),
        );
      case RafiqIntentType.distress:
        _add(
          _Message.reply(
            context.l.rafiqCare,
            extra: const AyahCard(surah: 20, ayah: 25, size: 12),
            actions: [
              _Action(context.l.calmSurahs, () => context.push('/collections/calm')),
              _Action(context.l.needSomeone, () => context.push('/support')),
            ],
          ),
        );
      case RafiqIntentType.needsHuman:
        _add(
          _Message.reply(
            context.l.rafiqNoFatwa,
            actions: [
              _Action(context.l.callAzhar, () => ref.read(externalServiceProvider).call('19906')),
              _Action(context.l.callIfta, () => ref.read(externalServiceProvider).call('107')),
              _Action(context.l.askTitle, () => context.push('/ask')),
            ],
          ),
        );
      case RafiqIntentType.identity:
        _add(_Message.reply(context.l.rafiqIdentity));
      case RafiqIntentType.weakHadith:
        _add(
          _Message.reply(
            context.l.rafiqWeakIntro,
            extra: Stacked(
              children: [
                InfoCard(
                  color: context.tone.amberLight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Heading(context.l.weakListing), Muted(context.l.weakSource)],
                  ),
                ),
                SizedBox(height: 4.u),
                Muted(context.l.weakNotShown),
                SizedBox(height: 4.u),
                const HadithCard('names', size: 11),
              ],
            ),
            actions: [_Action(context.l.callIfta, () => context.push('/ask'))],
          ),
        );
      case RafiqIntentType.namesHelp:
        _add(
          _Message.reply(context.l.rafiqYes, actions: [_Action(context.l.namesTitle, () => context.push('/names'))]),
        );
      case RafiqIntentType.unknown:
        _showMiss(text);
    }
  }

  Future<void> _whatNow() async {
    final store = ref.read(storeProvider);
    final profile = await store.activeProfile();
    final reviews = (await store.dueReviews()).length;
    final qada = await store.setting('qada_plan');
    final library = await ref.read(libraryProvider.future);
    final (topic, verse) = library.verseOfDay(store.now);
    final logs = await store.prayerLogs(store.now, store.now);
    final schedule = ref.read(scheduleProvider);
    final day = schedule.day(store.now);
    final due = Prayer.values
        .where((p) => !day.timeOf(p).isAfter(store.now) && !logs.containsKey('${dateKey(store.now)}:${p.index}'))
        .lastOrNull;
    if (!mounted) return;
    _add(
      _Message.reply(
        due == null ? context.l.rafiqNowFree : context.l.rafiqNowDue(prayerName(context, due)),
        actions: [
          if (due != null && profile != null)
            _Action(
              context.l.prayedNamed(prayerName(context, due)),
              () => store.logPrayer(profile.id, store.now, due.index, PrayerState.onTime),
            ),
          _Action(context.l.openLastPage, () => context.push('/mushaf')),
          _Action(context.l.adhkarEvening, () => context.push('/adhkar')),
          if (reviews > 0) _Action(context.l.todayReviews(reviews), () => context.push('/hifz')),
          if (qada != null) _Action(context.l.qadaTitle, () => context.push('/qada')),
          _Action(context.l.verseOfDay, () => context.push('/verse/${topic.key}/${topic.verses.indexOf(verse)}')),
        ],
      ),
    );
  }

  Future<void> _week() async {
    final p = await ref.read(storeProvider).progress(7);
    if (!mounted) return;
    _add(
      _Message.reply(
        context.l.rafiqWeek,
        extra: AppCard(
          child: Column(
            children: [
              KeyValueRow(context.l.prayerFajr, context.l.nDays(p.fajr)),
              KeyValueRow(context.l.werdLabel, context.l.nPagesRead(p.pages)),
              KeyValueRow(context.l.hifzLabel, context.l.nAyahs(p.ayahs)),
            ],
          ),
        ),
        actions: [_Action(context.l.myProgress, () => context.push('/progress'))],
      ),
    );
  }

  /// The honest miss: nothing in the app, and nothing from the model.
  /// A question Rafiq could not answer. A religious one goes to the scholars;
  /// any other is told why, by what stopped it, with a way to try again.
  void _showMiss(String text) {
    if (_religious(text)) return _referToScholars(text);
    final l = context.l;
    final admin = _failure;
    _add(
      _Message.reply(
        switch (_miss) {
          _Miss.offline => l.rafiqNeedsInternet,
          _Miss.limit => l.rafiqLimitToday,
          _Miss.other => l.rafiqNotSure,
        },
        extra: admin == null ? null : Muted(l.rafiqDiagnostic(admin), size: 8.4),
        actions: [if (_miss != _Miss.limit) _Action(l.retry, () => _askMore(text))],
      ),
    );
  }

  /// A religious question the app could not answer is still sent, in the
  /// background, so it joins the list of questions to add reviewed answers
  /// for. The server refers it without asking any model.
  Future<void> _reportMiss(String text) async {
    try {
      final device = await _deviceId();
      await askRafiq(
        text: scrubPersonalData(text),
        history: const [],
        map: const [],
        me: '',
        device: device,
        token: rafiqAccessToken(),
      ).drain<void>();
    } on Object {
      // A list of misses is a convenience; the reader already has the referral.
    }
  }

  /// Asks the model with identifiers removed, writing the answer into the chat
  /// as it arrives. Returns whether anything came back, so the caller can fall
  /// back to the device.
  Future<bool> _askModel(String text) async {
    _failure = null;
    _miss = _Miss.other;
    // A question about the religion is never written by a model: it is
    // answered from the app's reviewed content or referred to the scholars.
    if (_religious(text)) return false;
    if (!await ref.read(storeProvider).flag('rafiq_ai', fallback: true) || !mounted) return false;
    final token = rafiqAccessToken();
    final device = await _deviceId();
    if (!mounted) return false;

    final history = [
      for (final m in _messages.reversed.skip(1).take(8).toList().reversed) {'mine': m.mine, 'text': m.text},
    ];
    final guide = await ref.read(guideProvider.future);
    final facts = await ref.read(readerFactsProvider.future);
    final me = describeReader(facts, now: ref.read(storeProvider).now, schedule: ref.read(scheduleProvider));
    if (!mounted) return false;

    final message = _Message.reply('');
    _add(message);
    setState(() => _thinking = true);

    var painted = '';
    var written = false;
    var finished = false;
    var lastPaint = DateTime.fromMillisecondsSinceEpoch(0);
    String? reason;

    await for (final event in askRafiq(
      text: scrubPersonalData(text),
      history: history,
      map: guide.map,
      me: me,
      device: device,
      token: token,
    )) {
      if (!mounted) return finished;
      switch (event) {
        case RafiqDelta(text: final chunk):
          painted += chunk;
          written = true;
          if (_thinking) setState(() => _thinking = false);
          // Repainting on every token is what makes a stream feel slow.
          final tick = DateTime.now();
          if (tick.difference(lastPaint) > const Duration(milliseconds: 60)) {
            lastPaint = tick;
            setState(() => message.text = withoutMarkers(painted));
          }
        case RafiqReset():
          painted = '';
          written = false;
          setState(() => message.text = '');
        case RafiqDone(:final answer):
          finished = true;
          _finish(message, answer, painted);
        case RafiqFailure(reason: final why):
          reason = why;
          // No status code means the request never reached the server.
          _miss = why.startsWith('429')
              ? _Miss.limit
              : RegExp(r'^\d{3} ').hasMatch(why) || why.contains('Timeout')
              ? _Miss.other
              : _Miss.offline;
      }
    }

    if (mounted) setState(() => _thinking = false);
    // Answers asked from a button rather than typed are saved here too.
    if (mounted) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _persist() : null);
    // The reason a model did not answer is shown to admins only, to diagnose.
    if (reason != null && (ref.read(isAdminProvider).valueOrNull ?? false)) _failure = reason;
    if (finished) return true;
    // A partial answer is still an answer; an empty bubble is taken away and
    // the device answers instead.
    if (written && message.text.trim().length >= 40) return true;
    if (mounted) setState(() => _messages.remove(message));
    return false;
  }

  /// A button that asks for more: the model when it may answer, the scholars
  /// when it may not or does not.
  Future<void> _askMore(String text) async {
    if (!await _askModel(text) && mounted) _showMiss(text);
  }

  Future<String> _deviceId() async => _device ??= await rafiqDeviceId(ref.read(storeProvider));

  /// The finished answer: the parsed text replaces what was painted, and the
  /// verses, sources and buttons the server worked out are added below it.
  void _finish(_Message message, RafiqAnswer answer, String painted) {
    final quran = ref.read(contentProvider).quran;
    final verses = [
      for (final (surah, ayah) in answer.verses)
        if (quran.isValid(surah, ayah)) (surah, ayah),
    ];
    final sources = answer.sources;
    final guide = ref.read(guideProvider).valueOrNull;
    setState(() {
      message.text = answer.reply.isEmpty ? painted : answer.reply;
      message.extra = verses.isEmpty && sources.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (surah, ayah) in verses)
                  Padding(
                    padding: EdgeInsets.only(bottom: 8.u),
                    child: AyahCard(surah: surah, ayah: ayah, size: 12),
                  ),
                if (sources.isNotEmpty) ...[
                  // A referral lists where to look, not what the answer rests on.
                  Muted(answer.model == 'referral' ? context.l.rafiqLookHere : context.l.rafiqSources, size: 8.6),
                  SizedBox(height: 3.u),
                  Wrap(
                    spacing: 4.u,
                    runSpacing: 4.u,
                    children: [
                      for (final (title, url) in sources)
                        Pill(
                          title,
                          icon: Ic.bookOpen,
                          size: 9,
                          onTap: () => ref.read(externalServiceProvider).open(url),
                        ),
                    ],
                  ),
                ],
              ],
            );
      message.actions = [
        for (final choice in answer.choices) _Action(choice, () => _ask(choice)),
        for (final route in answer.routes)
          if (guide?.entries.where((e) => e.route == route).firstOrNull case final entry?)
            _Action(entry.title, () => _visit(entry.route)),
      ];
    });
  }

  Future<bool> _mentionAnswer(String text) async {
    final words = normalizeArabic(text).split(' ');
    if (!words.any((w) => rafiqWhereWords.contains(rafiqStem(w)) || rafiqWhereWords.contains(w))) return false;
    final mentions = await ref.read(_mentionsProvider.future);
    if (!mounted) return false;
    final stems = {for (final w in words) rafiqStem(w), ...words};
    // صالح and عاد are also everyday words, so they count only beside a word
    // that makes them a prophet or a people.
    const ambiguous = {'صالح', 'عاد'};
    final prophetic = stems.any(const {'نبي', 'سيدنا', 'قوم', 'ثمود', 'رسول'}.contains);
    final hit = mentions.values
        .where(
          (m) => (m['match'] as List).cast<String>().any(
            (name) => stems.contains(name) && (!ambiguous.contains(name) || prophetic),
          ),
        )
        .firstOrNull;
    if (hit == null) return false;

    final quran = ref.read(contentProvider).quran;
    final bySurah = <int, List<int>>{};
    for (final p in (hit['places'] as List).cast<List>()) {
      bySurah.putIfAbsent(p[0] as int, () => []).add(p[1] as int);
    }
    _add(
      _Message.reply(
        context.l.rafiqMentionedIn(hit['name'] as String, toArabicDigits(bySurah.length)),
        extra: Stacked(
          children: [
            for (final MapEntry(key: surah, value: ayahs) in bySurah.entries)
              Padding(
                padding: EdgeInsets.only(bottom: 8.u),
                child: Pressable(
                  onTap: () => context.push('/mushaf?surah=$surah&ayah=${ayahs.first}&visit=1'),
                  child: AppCard(
                    child: Row(
                      children: [
                        Expanded(child: Heading(context.l.surahNamed(quran.surah(surah).name), size: 10.5)),
                        Muted(context.l.rafiqAyahList(_ranges(ayahs)), size: 9),
                      ],
                    ),
                  ),
                ),
              ),
            Muted(context.l.rafiqMentionNote, center: true, size: 8.6),
          ],
        ),
      ),
    );
    return true;
  }

  /// How to pray a prayer or do an act of worship, step by step, each step
  /// with its source, from the reviewed guide rather than the model.
  Future<bool> _howtoAnswer(String text) async {
    final entries = await ref.read(_howtoProvider.future);
    if (!mounted) return false;
    final entry = rafiqHowto(text, entries);
    if (entry == null) return false;
    final steps = (entry['steps'] as List).cast<Json>();
    _add(
      _Message.reply(
        entry['intro'] as String,
        extra: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(entry['title'] as String, size: 11),
              for (final (i, step) in steps.indexed) ...[
                SizedBox(height: 6.u),
                Body('${toArabicDigits(i + 1)}. ${step['t']}', size: 10),
                if ((step['src'] as String? ?? '').isNotEmpty) Muted(step['src'] as String, size: 8.6),
              ],
            ],
          ),
        ),
        actions: [
          for (final a in (entry['actions'] as List).cast<Json>())
            _Action(a['label'] as String, () => context.push(a['route'] as String)),
          _Action(context.l.rafiqAskMore, () => _askMore(text)),
        ],
      ),
    );
    return true;
  }

  /// A day's routine as steps, each with its source and the screen that does it.
  bool _routineAnswer(String text) {
    final which = rafiqRoutine(text);
    if (which == null) return false;
    final steps = ((ref.read(contentProvider).rafiqLexicon['routines'] as Json)[which] as List).cast<Json>();
    final seen = <String>{};
    _add(
      _Message.reply(
        which == 'night' ? context.l.rafiqRoutineNight : context.l.rafiqRoutineMorning,
        extra: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, step) in steps.indexed) ...[
                if (i > 0) SizedBox(height: 6.u),
                Heading('${toArabicDigits(i + 1)}. ${step['title']}', size: 10.5),
                Muted(step['why'] as String, size: 9.2),
              ],
            ],
          ),
        ),
        actions: [
          for (final step in steps)
            if (step['route'] case final String route when seen.add(route))
              _Action(step['label'] as String, () => context.push(route))
            else if (step['ask'] case final String ask when seen.add(ask))
              _Action(step['label'] as String, () => _ask(ask)),
        ],
      ),
    );
    return true;
  }

  /// "أسمي بنتي إيه": names with a root in the Quran or the Sunnah, each with
  /// the verse or the hadith it comes from.
  Future<bool> _namingAnswer(String text) async {
    final request = rafiqNamingRequest(text);
    if (request == null) return false;
    final names = await ref.read(_babyNamesProvider.future);
    if (!mounted) return false;
    Widget group(String title, List<Json> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(title),
        for (final n in list)
          Padding(
            padding: EdgeInsets.only(bottom: 8.u),
            child: AppCard(
              onTap: n['q'] == null
                  ? null
                  : () => context.push('/mushaf?surah=${(n['q'] as List)[0]}&ayah=${(n['q'] as List)[1]}&visit=1'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(n['name'] as String, size: 11),
                  Body(n['why'] as String, size: 9.6),
                  if (n['h'] != null) Body(n['h'] as String, size: 9.6),
                  Muted(_nameSource(n), size: 8.6),
                ],
              ),
            ),
          ),
      ],
    );
    _add(
      _Message.reply(
        context.l.rafiqNamesIntro,
        extra: Stacked(
          children: [
            if (request.girls) group(context.l.rafiqNamesGirls, names['girls']!),
            if (request.boys) group(context.l.rafiqNamesBoys, names['boys']!),
          ],
        ),
      ),
    );
    return true;
  }

  String _nameSource(Json n) {
    final q = n['q'] as List?;
    if (q == null) return n['src'] as String;
    final quran = ref.read(contentProvider).quran;
    return '${context.l.surahNamed(quran.surah(q[0] as int).name)} ${toArabicDigits(q[1] as int)}';
  }

  /// "احكيلي قصة يوسف"، "إبراهيم عليه السلام": the prophet's story from the
  /// app's own chapters, which retell the verses with their references.
  /// "I want to pray qiyam with a thousand verses": tonight's reading planned
  /// for what was asked, the reader's own record in a line, and the page.
  Future<bool> _qiyamAnswer(String text) async {
    final ask = rafiqQiyamAsk(text);
    if (ask == null) return false;
    final facts = await ref.read(readerFactsProvider.future);
    if (!mounted) return false;
    final l = context.l;
    final standing = facts.qiyam;
    final rakaat = ask.rakaat ?? standing?.suggestedRakaat ?? 2;
    final verses = ask.verses ?? standing?.suggestedVerses ?? 10;
    final quran = ref.read(contentProvider).quran;
    final plan = planQiyam(
      counts: [for (final s in quran.surahs) s.count],
      rakaat: rakaat,
      verses: verses,
      night: CompanionPlanner.dayNumber(nightOf(ref.read(storeProvider).now)),
    );
    final mood = switch (standing?.mood) {
      QiyamMood.prayedLastNight => l.qiyamMoodPrayed,
      QiyamMood.meantToYesterday => l.qiyamMoodMeant,
      QiyamMood.slipped => l.qiyamMoodSlipped,
      QiyamMood.away => l.qiyamMoodAway,
      _ => l.qiyamMoodStart,
    };
    String part(QiyamPart p) {
      final s = quran.surah(p.surah);
      return p.from == 1 && p.to == s.count ? s.name : '${s.name} ${toArabicDigits(p.from)}–${toArabicDigits(p.to)}';
    }

    _add(
      _Message.reply(
        mood,
        extra: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(
                '${l.qiyamVersesLabel}: ${toArabicDigits(plan.verses)}  ·  ${l.qiyamRakaatLabel}: ${toArabicDigits(plan.rakaat.length)}',
                size: 10.5,
              ),
              SizedBox(height: 4.u),
              for (final (i, r) in plan.rakaat.indexed)
                Muted('${l.qiyamRakahN(toArabicDigits(i + 1))}: ${r.map(part).join('، ')}', size: 9.5),
            ],
          ),
        ),
        actions: [_Action(l.qiyamWhy, () => _visit('/qiyam?rakaat=$rakaat&verses=$verses'))],
      ),
    );
    return true;
  }

  /// With the box empty: beginnings of questions to finish in one's own words,
  /// and a few whole questions from the app's content, new on every visit.
  List<(String, VoidCallback)> _starters(BuildContext context, List<String> pool) {
    final l = context.l;
    final starts = [
      l.startAyah,
      l.startDua,
      l.startFiqh,
      l.startStory,
      l.startHow,
      l.startQiyam,
      l.startMeaning,
      l.startOpen,
    ];
    final rnd = Random(_seed);
    final whole = pool.isEmpty ? const <String>[] : [for (var i = 0; i < 4; i++) pool[rnd.nextInt(pool.length)]];
    return [
      for (final (i, s) in starts.indexed) ...[
        (s, () => _prefill(s)),
        if (i.isOdd && i ~/ 2 < whole.length) (whole[i ~/ 2], () => _ask(whole[i ~/ 2])),
      ],
    ];
  }

  /// While typing: whole questions from the app that contain what was typed.
  List<(String, VoidCallback)> _completions(String typed, List<String> pool) {
    final words = normalizeArabic(typed).split(' ').where((w) => w.length >= 2).toList();
    if (words.isEmpty) return const [];
    final hits = <String>[];
    for (final p in pool) {
      final folded = normalizeArabic(p);
      if (words.every(folded.contains)) hits.add(p);
      if (hits.length >= 8) break;
    }
    return [for (final h in hits) (h, () => _ask(h))];
  }

  /// Puts the start of a question in the box for the reader to finish.
  void _prefill(String start) {
    _input
      ..text = start
      ..selection = TextSelection.collapsed(offset: start.length);
    _focus.requestFocus();
  }

  /// "عايز آية أنزلها ستوري": a few verses on the subject named, each ready to
  /// share, a different few each time; with no subject, the subjects to pick.
  /// A kind named with nothing chosen yet: a few real picks from the app's
  /// own content, a different few each time, and the whole shelf.
  Future<void> _bareAnswer(RafiqBare bare, String text) async {
    final l = context.l;
    final random = Random();
    List<T> some<T>(List<T> all, int n) => (List.of(all)..shuffle(random)).take(n).toList();
    final stories = await ref.read(sahabaProvider.future);
    if (!mounted) return;
    String short(Json c) => (c['aka'] as List?)?.cast<String>().firstOrNull ?? c['name'] as String;
    List<_Action> storyPicks(Set<String> groups, String? shelf) => [
      for (final c in some([
        for (final c in stories)
          if (groups.contains(c['group'] ?? 'sahaba')) c,
      ], 5))
        _Action(short(c), () => _ask(l.sugStory(short(c)))),
      if (shelf != null) _Action(l.bareAll, () => context.push('/sahaba?group=$shelf')),
    ];
    switch (bare) {
      case RafiqBare.story:
        _add(
          _Message.reply(
            l.bareStoryAsk,
            actions: [
              _Action(l.bareKindProphets, () => _ask(l.bareKindProphets)),
              _Action(l.bareKindCompanions, () => _ask(l.bareKindCompanions)),
              _Action(l.bareKindBattles, () => _ask(l.bareKindBattles)),
              _Action(l.bareKindWomen, () => _ask(l.bareKindWomen)),
              ...storyPicks({'quran', 'figures'}, null).take(2),
              _Action(l.bareAll, () => context.push('/stories')),
            ],
          ),
        );
      case RafiqBare.prophet:
        _add(_Message.reply(l.bareProphetAsk, actions: storyPicks({'prophets', 'figures'}, 'prophets')));
      case RafiqBare.companion:
        _add(_Message.reply(l.bareCompanionAsk, actions: storyPicks({'sahaba', 'family'}, 'sahaba')));
      case RafiqBare.battle:
        _add(_Message.reply(l.bareBattleAsk, actions: storyPicks({'battles'}, 'battles')));
      case RafiqBare.women:
        _add(_Message.reply(l.bareWomenAsk, actions: storyPicks({'women'}, 'women')));
      case RafiqBare.surah:
        final quran = ref.read(contentProvider).quran;
        _add(
          _Message.reply(
            l.bareSurahAsk,
            actions: [
              for (final n in some([18, 36, 67, 55, 12, 19, 1, 112, 56, 32, 76, 2, 3, 24, 49, 31, 71, 110, 93, 94], 5))
                _Action(quran.surah(n).name, () => _ask(l.sugSurah(quran.surah(n).name))),
              _Action(l.ayahChoiceWhere, () => _prefill(l.ayahStartWhere)),
            ],
          ),
        );
      case RafiqBare.hadith:
        final all = ref.read(contentProvider).hadith.values.where((h) => !h.isDua && h.text.length < 260).toList();
        if (all.isEmpty) return;
        final h = all[random.nextInt(all.length)];
        _add(
          _Message.reply(
            l.bareHadithHere,
            extra: HadithCard(h.id, size: 11.5),
            actions: [
              _Action(l.bareHadithExplain, () {
                context.push(
                  '/explain/hadith?src=${Uri.encodeComponent(h.sources.join('، '))}&text=${Uri.encodeComponent(h.text)}',
                );
              }),
              _Action(l.bareAnother, () => _ask(text)),
              _Action(l.bareHadithTopic, () => _prefill(l.bareHadithTopicStart)),
            ],
          ),
        );
      case RafiqBare.prayer:
        final howto = await ref.read(_howtoProvider.future);
        if (!mounted) return;
        _add(
          _Message.reply(
            l.barePrayerAsk,
            actions: [
              _Action(l.barePrayerTimes, () => context.go('/worship')),
              _Action(l.barePrayerUnderstand, () => context.push('/prayer/understand')),
              for (final e in some([
                for (final e in howto)
                  if ((e['title'] as String).contains('صل')) e,
              ], 3))
                _Action(e['title'] as String, () => _ask(l.sugHowto(e['title'] as String))),
              _Action(l.fiqhPrayer, () => _prefill(l.fiqhAbout(l.fiqhPrayer))),
            ],
          ),
        );
      case RafiqBare.adhkar:
        _add(
          _Message.reply(
            l.bareAdhkarAsk,
            actions: [
              _Action(l.adhkarMorning, () => context.push('/adhkar/morning')),
              _Action(l.adhkarEvening, () => context.push('/adhkar/evening')),
              _Action(l.bareAdhkarSleep, () => context.push('/adhkar/sleep')),
              _Action(l.bareAdhkarPrayer, () => context.push('/adhkar/prayer')),
              _Action(l.bareAdhkarTasbih, () => context.push('/tasbih')),
              _Action(l.bareAll, () => context.push('/adhkar')),
            ],
          ),
        );
      case RafiqBare.name:
        final names = ref.read(contentProvider).names.skip(1).take(99).toList();
        _add(
          _Message.reply(
            l.bareNameAsk,
            actions: [
              for (final n in some(names, 5)) _Action(n['name'] as String, () => _ask(l.sugName2(n['name'] as String))),
              _Action(l.bareAll, () => context.push('/names')),
            ],
          ),
        );
    }
  }

  Future<bool> _shareAnswer(String text) async {
    final rest = rafiqShareAsk(text);
    if (rest == null) return false;
    final l = context.l;
    final raw = jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/topics.json')) as Json;
    if (!mounted) return false;
    final subjects = (raw['subjects'] as List).cast<Json>();
    Json? subject;
    for (final w in rest) {
      subject = subjects.where((s) {
        final keys = [s['title'] as String, ...(s['keys'] as List).cast<String>()].map(normalizeArabic);
        return keys.any((k) => k == w || k == 'ال$w' || 'ال$k' == w || (k.length > 3 && w.contains(k)));
      }).firstOrNull;
      if (subject != null) break;
    }
    if (subject == null) {
      const picks = [
        'الرزق',
        'السعي والعمل',
        'النعم',
        'الصبر',
        'الأمل وعدم اليأس',
        'التوكل',
        'الشكر',
        'الرحمة',
        'التوبة',
        'بر الوالدين',
        'الجنة',
        'الصحبة',
      ];
      _add(
        _Message.reply(
          l.rafiqAskShareTopic,
          actions: [
            for (final t in picks)
              if (subjects.any((s) => s['title'] == t)) _Action(t, () => _ask(l.shareVerseAbout(t))),
          ],
        ),
      );
      return true;
    }
    final verses = (subject['verses'] as List).cast<Json>();
    final start = DateTime.now().millisecondsSinceEpoch ~/ 1000 % verses.length;
    final picked = [for (var i = 0; i < min(3, verses.length); i++) verses[(start + i) % verses.length]];
    final quran = ref.read(contentProvider).quran;
    _add(
      _Message.reply(
        l.rafiqShareFound(subject['title'] as String),
        extra: Stacked(
          children: [
            for (final v in picked) ...[
              AyahCard(surah: v['s'] as int, ayah: v['a'] as int, to: v['b'] as int?, size: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Pill(
                  l.shareVerse,
                  icon: Ic.share2,
                  size: 9,
                  onTap: () => shareStory(
                    context,
                    text: forSystemFont(
                      [
                        for (var a = v['a'] as int; a <= (v['b'] as int? ?? v['a'] as int); a++)
                          quran.ayah(v['s'] as int, a),
                      ].join(' '),
                    ),
                    reference: context.ayahLabel(v['s'] as int, v['a'] as int),
                  ),
                ),
              ),
              SizedBox(height: 6.u),
            ],
          ],
        ),
        actions: [_Action(l.shareMore, () => _ask(l.shareVerseAbout(subject!['title'] as String)))],
      ),
    );
    return true;
  }

  /// A companion named in the question ("احكيلي عن بلال", "مين أبو هريرة")
  /// is answered from the companions' stories: who they were, the first
  /// stations, and the whole story to hear.
  Future<bool> _companionAnswer(String text) async {
    final t = ' ${normalizeArabic(text)} ';
    final list = await ref.read(sahabaProvider.future);
    if (!mounted) return false;
    for (final c in list) {
      final names = [c['name'] as String, ...(c['aka'] as List? ?? const []).cast<String>()];
      if (!names.any((n) => t.contains(' ${normalizeArabic(n)} '))) continue;
      final stations = (c['stations'] as List).cast<Json>();
      _add(
        _Message.reply(
          '${c['name']}: ${c['line']}',
          extra: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c['about'] case final String about) ...[
                  Heading(whoTitle(context, c), size: 10.5),
                  SizedBox(height: 2.u),
                  Body(about, size: 10),
                  SizedBox(height: 6.u),
                ],
                for (final st in stations.take(2)) ...[
                  Heading(st['t'] as String, size: 10.5),
                  SizedBox(height: 2.u),
                  Body(st['text'] as String, size: 10),
                  Muted(context.l.sahabaSource(st['src'] as String), size: 8.5),
                  SizedBox(height: 6.u),
                ],
                for (final st in stations.skip(2)) Muted('• ${st['t']}', size: 9),
              ],
            ),
          ),
          actions: [_Action(context.l.storyOpen, () => _visit('/sahaba/${c['key']}'))],
        ),
      );
      return true;
    }
    return false;
  }

  Future<bool> _storyAnswer(String text) async {
    final words = normalizeArabic(text).split(' ');
    final stems = {...words, for (final w in words) rafiqStem(w)};
    if (stems.any(rafiqWhereOnly.contains) || stems.contains('سوره')) return false;
    final peace = rafiqWithoutPeace(text) != normalizeArabic(text);
    final asked =
        stems.any(rafiqStoryCues.contains) ||
        words.length <= 2 ||
        ((peace || stems.any(rafiqWhoCues.contains)) && words.length <= 5);
    if (!asked) return false;
    final mentions = await ref.read(_mentionsProvider.future);
    final chapters = await ref.read(chaptersProvider.future);
    final stories = ref.read(contentProvider).stories;
    if (!mounted) return false;
    const ambiguous = {'صالح', 'عاد'};
    final prophetic = peace || stems.any(const {'نبي', 'سيدنا', 'قوم', 'ثمود', 'رسول', 'قصه'}.contains);
    for (final MapEntry(:key, :value) in mentions.entries) {
      final match = (value['match'] as List).cast<String>();
      if (!match.any((name) => stems.contains(name) && (!ambiguous.contains(name) || prophetic))) continue;
      final parts = chapters['stories']?[key];
      final story = stories.where((s) => s['key'] == key).firstOrNull;
      if (parts == null || parts.isEmpty || story == null) continue;
      final first = parts.first;
      final verses = first.verses;
      _add(
        _Message.reply(
          context.l.rafiqStoryIntro(story['title'] as String, toArabicDigits(parts.length)),
          extra: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(first.title, size: 11),
                SizedBox(height: 3.u),
                Body(first.body, size: 10),
                if (verses != null) ...[SizedBox(height: 4.u), AyahCard(surah: verses[0], ayah: verses[1], size: 12)],
                SizedBox(height: 4.u),
                for (final c in parts.skip(1)) Muted('• ${c.title}', size: 9),
              ],
            ),
          ),
          actions: [
            _Action(context.l.rafiqStoryRead, () => context.push('/stories/$key')),
            _Action(context.l.rafiqStoryWhere, () => _ask('${context.l.rafiqStoryWhere} ${value['name']}')),
          ],
        ),
      );
      return true;
    }
    return false;
  }

  /// "معلومات عن سورة الفجر"، "سبب نزول سورة عبس": what the mushaf counts and
  /// the cited facts, with the occasion only where a sound report gives one.
  Future<bool> _surahAnswer(RafiqIntent intent, String text) async {
    if (_asksToGo(text)) return false;
    final surah = ref.read(rafiqMatcherProvider).surahIn(text);
    if (surah == null) return false;
    final words = normalizeArabic(text).split(' ').map(rafiqStem).toSet();
    if (!words.any(rafiqSurahAbout.contains) && !rafiqAsksOccasion(text)) return false;
    final facts = (await ref.read(surahFactsProvider.future))[surah - 1];
    if (!mounted) return false;
    final info = ref.read(contentProvider).quran.surah(surah);
    final occasion = facts['occasion'] as Json?;
    final prophets = (facts['prophets'] as List?)?.cast<String>();
    final asksOccasion = rafiqAsksOccasion(text);
    _add(
      _Message.reply(
        context.l.rafiqSurahIntro(
          info.name,
          toArabicDigits(surah),
          info.revelation,
          toArabicDigits(info.count),
          toArabicDigits(facts['order'] as int),
        ),
        extra: Stacked(
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(context.l.surahAbout, size: 10.5),
                  SizedBox(height: 3.u),
                  Body(facts['theme'] as String, size: 10),
                  if (prophets != null) Muted(context.l.surahProphets(prophets.join('، ')), size: 9),
                ],
              ),
            ),
            if (facts['touch'] case final Json touch)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Heading(context.l.surahTouchTitle, size: 10.5),
                    SizedBox(height: 3.u),
                    Body(touch['text'] as String, size: 10),
                  ],
                ),
              ),
            if (occasion != null)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Heading(context.l.surahOccasion, size: 10.5),
                    SizedBox(height: 3.u),
                    Body(occasion['text'] as String, size: 10),
                    Muted((occasion['src'] as List).cast<String>().join('، '), size: 8.6),
                  ],
                ),
              )
            else if (asksOccasion)
              Muted(context.l.rafiqNoOccasion, size: 9),
          ],
        ),
        actions: [
          _Action(context.l.surahStoryTitle, () => context.push('/surah-story/$surah')),
          if (facts['touch'] case final Json touch)
            _Action(
              context.l.shareSurahTouch,
              () => ref
                  .read(externalServiceProvider)
                  .share(surahTouchShare(context.l, ref.read(contentProvider).quran, surah, touch)),
            ),
          _Action(context.l.openInMushaf, () => context.push('/mushaf?surah=$surah&visit=1')),
          if (occasion == null && asksOccasion) _Action(context.l.rafiqSearchOccasion, () => _askMore(text)),
        ],
      ),
    );
    return true;
  }

  /// Finds the verse a reader quotes, with or without a question around it:
  /// "في أي سورة ورد قوله لكي لا تأسوا على ما فاتكم", or just the words. With a
  /// question word one word is enough; bare text must be a few words long so
  /// ordinary sentences are not mistaken for verses.
  List<VersePlace> _quotedVerses(String text, {required bool strict}) {
    final named = rafiqNamedVerses(ref.read(contentProvider).rafiqLexicon, text);
    if (named.isNotEmpty) return named;
    return rafiqQuotedVerses(ref.read(_verseLocatorProvider), text, strict: strict);
  }

  /// Shows where the verses a message quotes are. False when none is found.
  bool _showFoundVerses(String text, {required bool strict}) {
    final places = _quotedVerses(text, strict: strict);
    if (places.isEmpty) return false;
    final first = places.first;
    final last = places.last;
    final run =
        places.length > 1 && places.every((p) => p.surah == first.surah) && last.ayah - first.ayah == places.length - 1;
    if (!run) {
      _showVerseHits(text, places);
      return true;
    }
    final quran = ref.read(contentProvider).quran;
    _add(
      _Message.reply(
        context.l.rafiqVerseRange(quran.surah(first.surah).name, toArabicDigits(first.ayah), toArabicDigits(last.ayah)),
        extra: Pressable(
          onTap: () => context.push('/mushaf?surah=${first.surah}&ayah=${first.ayah}&visit=1'),
          child: AyahCard(surah: first.surah, ayah: first.ayah, to: last.ayah, size: 13),
        ),
        actions: [_Action(context.l.rafiqTafsirOf, () => _showTafsirOf(first.surah, first.ayah, last.ayah))],
      ),
    );
    return true;
  }

  /// "تفسير قم الليل إلا قليلا" or "تفسير البقرة 255": the verse, then its
  /// meaning from al-Muyassar, read from the phone.
  Future<bool> _showTafsir(String text, {required bool strict}) async {
    final byNumber = _surahAndNumber(text);
    if (byNumber != null) {
      await _showTafsirOf(byNumber.surah, byNumber.ayah, byNumber.ayah);
      return true;
    }
    final places = _quotedVerses(text, strict: strict);
    if (places.isEmpty) return false;
    final first = places.first;
    final same = places.where((p) => p.surah == first.surah && p.ayah - first.ayah < 5).toList();
    await _showTafsirOf(first.surah, first.ayah, same.last.ayah);
    return true;
  }

  ({int surah, int ayah})? _surahAndNumber(String text) {
    // "تفسير البقرة 255" or "سورة الفجر آية 2", but not "شرح صلاة الفجر 2 ركعة":
    // the surah must be named as one, or be nearly all that was typed.
    final words = normalizeArabic(westernDigits(text))
        .split(' ')
        .where((w) => w.isNotEmpty && !RegExp(r'^\d+$').hasMatch(w))
        .where((w) => !rafiqTafsirCues.contains(w) && !const {'ايه', 'الايه', 'رقم', 'سوره'}.contains(w))
        .toList();
    final named = normalizeArabic(text).split(' ').contains('سوره');
    if (!named && words.length > 2) return null;
    final surah = ref.read(rafiqMatcherProvider).surahIn(text);
    if (surah == null) return null;
    final digits = RegExp(r'\d+').firstMatch(westernDigits(text))?.group(0);
    final ayah = int.tryParse(digits ?? '');
    if (ayah == null || ayah < 1 || ayah > ref.read(contentProvider).quran.surah(surah).count) return null;
    return (surah: surah, ayah: ayah);
  }

  Future<void> _showTafsirOf(int surah, int from, int to) async {
    final tafsir = await ref.read(tafsirProvider(surah).future);
    if (!mounted) return;
    final quran = ref.read(contentProvider).quran;
    _add(
      _Message.reply(
        context.l.rafiqVerseFoundOne(quran.surah(surah).name, toArabicDigits(from)),
        extra: Stacked(
          children: [
            AyahCard(surah: surah, ayah: from, to: to == from ? null : to, size: 13),
            SizedBox(height: 8.u),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(context.l.rafiqTafsirOf, size: 10.5),
                  SizedBox(height: 3.u),
                  for (var a = from; a <= to; a++)
                    if (tafsir[a] case final meaning? when meaning.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(bottom: 4.u),
                        child: Body(to == from ? meaning : '(${toArabicDigits(a)}) $meaning', size: 10.2),
                      ),
                  Muted(context.l.muyassarSource, size: 8.4),
                ],
              ),
            ),
          ],
        ),
        actions: [_Action(context.l.rafiqTafsirMore, () => _visit('/ayah/$surah/$from/explain'))],
      ),
    );
  }

  bool _verseAnswer(String text) {
    final words = text
        .replaceAll(RegExp('[«»"“”؟?!.,،:]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return false;
    final folded = [for (final w in words) normalizeArabic(w)];
    final asksWhere = folded.any(rafiqVerseCues.contains) || folded.any(rafiqWhereWords.contains);

    final candidates = <String>[];
    final quoted = RegExp('[«"“](.+?)[»"”]').firstMatch(text)?.group(1);
    if (quoted != null) candidates.add(quoted);
    final lastCue = folded.lastIndexWhere(rafiqVerseCues.contains);
    if (lastCue >= 0 && lastCue < words.length - 1) {
      candidates.add(
        [
          for (var i = lastCue + 1; i < words.length; i++)
            if (!rafiqVerseFiller.contains(folded[i])) words[i],
        ].join(' '),
      );
    }
    candidates.add(
      [
        for (var i = 0; i < words.length; i++)
          if (!rafiqVerseCues.contains(folded[i]) && !rafiqVerseFiller.contains(folded[i])) words[i],
      ].join(' '),
    );

    final locator = ref.read(_verseLocatorProvider);
    for (final phrase in candidates) {
      final hits = locator.find(phrase, minLetters: asksWhere ? 3 : 10);
      if (hits.isEmpty) continue;
      _showVerseHits(phrase, hits);
      return true;
    }
    return false;
  }

  void _showVerseHits(String phrase, List<VersePlace> hits) {
    final quran = ref.read(contentProvider).quran;
    const shown = 6;
    final first = hits.first;
    _add(
      _Message.reply(
        hits.length == 1
            ? context.l.rafiqVerseFoundOne(quran.surah(first.surah).name, toArabicDigits(first.ayah))
            : context.l.rafiqVerseFoundMany(toArabicDigits(hits.length)),
        extra: Stacked(
          children: [
            for (final h in hits.take(shown))
              Padding(
                padding: EdgeInsets.only(bottom: 8.u),
                child: Pressable(
                  onTap: () => context.push('/mushaf?surah=${h.surah}&ayah=${h.ayah}&visit=1'),
                  child: AyahCard(surah: h.surah, ayah: h.ayah, size: 13),
                ),
              ),
            if (hits.length > shown) Muted(context.l.rafiqVerseMore(toArabicDigits(hits.length - shown)), center: true),
          ],
        ),
        actions: [
          _Action(
            context.l.openInMushaf,
            () => context.push('/mushaf?surah=${first.surah}&ayah=${first.ayah}&visit=1'),
          ),
          _Action(context.l.rafiqExplainVerse, () => context.push('/ayah/${first.surah}/${first.ayah}')),
        ],
      ),
    );
  }

  Future<bool> _topicAnswer(String text) async {
    final folded = normalizeArabic(
      text.replaceAll(RegExp('[؟?!.,،:«»"]'), ' '),
    ).split(' ').where((w) => w.isNotEmpty).toList();
    if (!folded.any(rafiqTopicCues.contains)) return false;
    final keywords = [
      for (final w in folded)
        if (!rafiqTopicCues.contains(w) &&
            !rafiqTopicFiller.contains(w) &&
            !rafiqVerseFiller.contains(w) &&
            rafiqStem(w).length >= 3)
          w,
    ];
    if (keywords.isEmpty) return false;
    final locator = ref.read(_verseLocatorProvider);
    final finder = await ref.read(_topicFinderProvider.future);
    if (!mounted) return false;
    for (final word in keywords.take(2)) {
      final verses = locator.findWord(word);
      final found = finder.find(word);
      if (verses.isEmpty && found.hadith.isEmpty && found.books.isEmpty) continue;
      _showTopic(word, verses, found.hadith, found.books);
      return true;
    }
    return false;
  }

  void _showTopic(String word, List<VersePlace> verses, List<TopicHadith> hadith, List<TopicBook> books) {
    const shownVerses = 4;
    _add(
      _Message.reply(
        context.l.rafiqTopicFound(word),
        extra: Stacked(
          children: [
            if (verses.isNotEmpty) ...[
              SectionLabel(context.l.rafiqTopicQuran(toArabicDigits(verses.length))),
              for (final v in verses.take(shownVerses))
                Padding(
                  padding: EdgeInsets.only(bottom: 8.u),
                  child: Pressable(
                    onTap: () => context.push('/mushaf?surah=${v.surah}&ayah=${v.ayah}&visit=1'),
                    child: AyahCard(surah: v.surah, ayah: v.ayah, size: 12.5),
                  ),
                ),
              if (verses.length > shownVerses)
                Muted(context.l.rafiqVerseMore(toArabicDigits(verses.length - shownVerses)), center: true, size: 8.6),
            ],
            if (hadith.isNotEmpty) ...[
              SectionLabel(context.l.rafiqTopicSunnah),
              for (final h in hadith)
                Padding(
                  padding: EdgeInsets.only(bottom: 8.u),
                  child: AppCard(
                    onTap: () => context.push(h.route),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          h.text.length > 320 ? '${h.text.substring(0, 320)}…' : h.text,
                          style: TextStyle(
                            fontFamily: AppFonts.naskh,
                            fontSize: 11.5.u,
                            height: 1.8,
                            color: context.tone.ink,
                          ),
                        ),
                        SizedBox(height: 3.u),
                        Muted(h.source, size: 8.6),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
        actions: [
          for (final b in books.take(3))
            _Action(context.l.rafiqOpenBook(b.title, b.collection), () => context.push(b.route)),
          _Action(context.l.rafiqAskMore, () => _askMore(word)),
        ],
      ),
    );
  }

  /// 77، 78، 79، 81 becomes ٧٧–٧٩، ٨١.
  static String _ranges(List<int> ayahs) {
    final parts = <String>[];
    var start = ayahs.first;
    var prev = start;
    void flush() =>
        parts.add(start == prev ? toArabicDigits(start) : '${toArabicDigits(start)}–${toArabicDigits(prev)}');
    for (final a in ayahs.skip(1)) {
      if (a == prev + 1) {
        prev = a;
        continue;
      }
      flush();
      start = prev = a;
    }
    flush();
    return parts.join('، ');
  }

  /// Shows the bundled duas for a situation the reader names after asking for
  /// a dua or dhikr. Study and exams use the study adhkar, which carry every
  /// source; other situations use the dua topics. Reports whether it did.
  bool _situationDuas(String text) {
    final words = normalizeArabic(text).split(' ');
    if (!words.any(rafiqDuaRequest.contains)) return false;
    final stems = {for (final w in words) rafiqStem(w)}..removeWhere((w) => w.length < 3);
    final content = ref.read(contentProvider);

    if (stems.any(rafiqStudyWords.contains)) {
      final items = content.adhkar['study'] ?? const <Dhikr>[];
      if (items.isEmpty) return false;
      _add(
        _Message.reply(
          context.l.rafiqStudyDuas,
          extra: Stacked(children: [for (final z in items) _DhikrCard(z)]),
          actions: [_Action(context.l.rafiqOpenStudyAdhkar, () => _visit('/adhkar/study'))],
        ),
      );
      return true;
    }

    for (final topic in content.duas) {
      final key = topic['key'] as String;
      final keyStems = {for (final w in normalizeArabic(key).split(' ')) rafiqStem(w)}
        ..removeWhere((w) => w.length < 3);
      final named = stems.any((w) => keyStems.contains(w) || keyStems.contains(rafiqSynonyms[w]));
      if (!named) continue;
      final items = (topic['items'] as List).cast<Json>();
      _add(
        _Message.reply(
          context.l.rafiqDuasFor(key),
          extra: Stacked(
            children: [
              for (final item in items)
                Padding(
                  padding: EdgeInsets.only(bottom: 8.u),
                  child: DuaItemCard(item),
                ),
            ],
          ),
          actions: [_Action(context.l.anotherDua, () => context.push('/duas'))],
        ),
      );
      return true;
    }
    return false;
  }

  /// Looks the words up across every dua, dhikr and sound hadith. Shows what
  /// it found, or offers the corrected spelling, and reports whether it did.
  bool _showSearch(String text) {
    final result = ref.read(contentSearchProvider).search(text, limit: 3);
    final suggestion = result.suggestion;
    if (result.hits.isEmpty) return false;
    _add(
      _Message.reply(
        suggestion != null ? context.l.searchDidYouMean(suggestion) : context.l.rafiqFoundThese,
        extra: SearchResultsView(
          result: SearchResult(result.hits),
          query: text,
          limit: 3,
          onSituation: (_) => context.push('/duas'),
        ),
        actions: [
          _Action(context.l.rafiqAskMore, () => _askMore(text)),
          _Action(context.l.anotherDua, () => context.push('/duas')),
        ],
      ),
    );
    return true;
  }

  void _showLocal(LocalAnswer local, String text) {
    final subject = local.subject;
    final first = local.verses.firstOrNull;
    _add(
      _Message.reply(
        subject != null
            ? context.l.rafiqAboutSubject(subject)
            : local.verses.isNotEmpty
            ? context.l.rafiqVersesWith(local.terms.join(' '))
            : context.l.rafiqHadithFound,
        extra: Stacked(
          children: [
            for (final (surah, from, to) in local.verses)
              Padding(
                padding: EdgeInsets.only(bottom: 8.u),
                child: AyahCard(surah: surah, ayah: from, to: to == from ? null : to, size: 12),
              ),
            for (final id in local.hadith)
              Padding(
                padding: EdgeInsets.only(bottom: 8.u),
                child: HadithCard(id, size: 11),
              ),
          ],
        ),
        actions: [
          if (local.wantsHabit) _Action(context.l.rafiqBuildHabit, () => context.push('/habit/pick')),
          for (final (route, label) in local.go) _Action(label, () => context.push(route)),
          if (first != null)
            _Action(context.l.openInMushaf, () => context.push('/mushaf?surah=${first.$1}&ayah=${first.$2}&visit=1')),
          if (first != null) _Action(context.l.rafiqExplainVerse, () => context.push('/ayah/${first.$1}/${first.$2}')),
          // The rules answered; the reader can still ask the model for more.
          _Action(context.l.rafiqAskMore, () => _askMore(text)),
        ],
      ),
    );
  }

  Future<void> _toggleMic() async {
    final speech = ref.read(speechServiceProvider);
    if (_listening) {
      await speech.stop();
      return;
    }
    if (!await speech.available()) {
      if (mounted) showNote(context, context.l.speechUnavailable);
      return;
    }
    setState(() => _listening = true);
    await speech.listen(
      onResult: (words, done) {
        if (!mounted) return;
        _input.text = words;
        if (done) {
          setState(() => _listening = false);
          if (words.isEmpty) {
            noteSpeechMiss(context, speech.lastMiss);
          } else {
            unawaited(_send(words));
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pool = ref.watch(_suggestionsProvider).valueOrNull ?? const <String>[];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(11.u, 3.u, 11.u, 3.u),
              child: TopBar(
                title: context.l.rafiqTitle,
                trailing: BarIcon(
                  Ic.settings2,
                  label: context.l.rafiqPrivacy,
                  onTap: () async {
                    final cleared = await context.push<bool>('/rafiq/privacy');
                    if (cleared ?? false) _clearConversation();
                  },
                ),
              ),
            ),
            if (_messages.isNotEmpty) _AgentStrip(mood: _mood),
            Expanded(
              child: Stack(
                children: [
                  ListView(
                    controller: _scroll,
                    padding: EdgeInsets.symmetric(horizontal: 11.u, vertical: 4.u),
                    children: [
                      if (_messages.isEmpty) _Capabilities(onPick: _pickMode, mood: _mood),
                      for (final m in _messages)
                        Padding(
                          padding: EdgeInsets.only(bottom: m.mine ? 10.u : 16.u),
                          child: Reveal(child: _MessageView(m)),
                        ),
                      if (_thinking)
                        Row(
                          children: [
                            const RafiqArt(size: 30, mood: RafiqMood.thinking),
                            SizedBox(width: 6.u),
                            Expanded(child: Muted(context.l.rafiqSearching)),
                          ],
                        ),
                    ],
                  ),
                  // Back to the latest message after scrolling up through the
                  // conversation.
                  if (_awayFromEnd)
                    PositionedDirectional(
                      bottom: 8.u,
                      end: 11.u,
                      child: Semantics(
                        button: true,
                        label: context.l.rafiqToLatest,
                        child: Material(
                          color: context.tone.pine,
                          shape: const CircleBorder(),
                          elevation: 3,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _toEnd,
                            child: Padding(
                              padding: EdgeInsets.all(7.u),
                              child: Icon(Ic.chevronDown, size: 15.u, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // A surah started from here can be paused or stopped without
            // leaving the conversation.
            const ListeningBar(),
            ValueListenableBuilder(
              valueListenable: _input,
              builder: (context, value, _) {
                final typed = value.text.trim();
                final chips = typed.isEmpty ? _starters(context, pool) : _completions(typed, pool);
                if (chips.isEmpty) return const SizedBox.shrink();
                return TourAnchor(
                  id: 'rafiqChips',
                  child: SizedBox(
                    height: 26.u,
                    child: HorizontalRail(
                      padding: EdgeInsets.symmetric(horizontal: 11.u),
                      children: [
                        for (final (label, onTap) in chips)
                          Padding(
                            padding: EdgeInsetsDirectional.only(end: 4.u),
                            child: Pill(label, onTap: onTap),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (_mode case final mode?)
              Padding(
                padding: EdgeInsets.fromLTRB(11.u, 4.u, 11.u, 0),
                child: Row(
                  children: [
                    Icon(_modeInfo(context, mode).icon, size: 12.u, color: context.tone.pineText),
                    SizedBox(width: 4.u),
                    Expanded(child: Heading(_modeInfo(context, mode).title, size: 10)),
                    Pressable(
                      onTap: () => setState(() => _mode = null),
                      semanticLabel: context.l.rafiqModeOff,
                      child: Padding(
                        padding: EdgeInsets.all(4.u),
                        child: Icon(Ic.x, size: 13.u, color: context.tone.muted),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(11.u, 4.u, 11.u, 8.u),
              child: Row(
                children: [
                  TourAnchor(
                    id: 'rafiqModesButton',
                    child: Pressable(
                      onTap: _showModes,
                      semanticLabel: context.l.rafiqModesOpen,
                      child: Container(
                        width: 30.u,
                        height: 30.u,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: context.tone.pine.withValues(alpha: 0.55), width: 1.2),
                        ),
                        child: Icon(Ic.layoutGrid, size: 14.u, color: context.tone.pineText),
                      ),
                    ),
                  ),
                  SizedBox(width: 5.u),
                  ValueListenableBuilder(
                    valueListenable: _input,
                    builder: (context, value, _) {
                      final typed = !_listening && value.text.trim().isNotEmpty;
                      return Pressable(
                        onTap: typed ? () => _send(value.text) : _toggleMic,
                        semanticLabel: typed ? context.l.send : context.l.micLabel,
                        child: AnimatedContainer(
                          duration: Motion.fast,
                          width: 30.u,
                          height: 30.u,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _listening ? context.tone.amber : context.tone.pine,
                          ),
                          child: Icon(typed ? Ic.send : Ic.mic, size: 14.u, color: Colors.white),
                        ),
                      );
                    },
                  ),
                  SizedBox(width: 5.u),
                  Expanded(
                    child: TourAnchor(
                      id: 'rafiqInput',
                      child: TextField(
                        controller: _input,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        focusNode: _focus,
                        decoration: InputDecoration(
                          hintText: _listening
                              ? context.l.sayRafiq
                              : _mode == null
                              ? context.l.typeOrSpeak
                              : _modeInfo(context, _mode!).hint,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who is answering and what he is doing right now.
class _AgentStrip extends StatelessWidget {
  const _AgentStrip({required this.mood});

  final RafiqMood mood;

  @override
  Widget build(BuildContext context) {
    final status = switch (mood) {
      RafiqMood.thinking => context.l.rafiqSearching,
      RafiqMood.listening => context.l.rafiqListening,
      _ => context.l.rafiqOnline,
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(11.u, 0, 11.u, 4.u),
      child: Row(
        children: [
          RafiqArt(size: 30, mood: mood),
          SizedBox(width: 6.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(context.l.rafiqAgentName, size: 10.5),
                Row(
                  children: [
                    Container(
                      width: 5.u,
                      height: 5.u,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: context.tone.pineText),
                    ),
                    SizedBox(width: 3.u),
                    Flexible(child: Muted(status, size: 8.6)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What Rafiq is and is not, said before the first question: an AI assistant
/// that leads to the information and names its source, never a mufti or a
/// tafsir of its own, with the two fatwa lines one tap away.
class RafiqAboutCard extends ConsumerWidget {
  const RafiqAboutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final phone = ref.read(externalServiceProvider);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.info, size: 12.u, color: context.tone.pine),
              SizedBox(width: 5.u),
              Expanded(child: Heading(l.rafiqAboutTitle, size: 10.5)),
            ],
          ),
          SizedBox(height: 3.u),
          Muted(l.rafiqAboutBody, size: 9.2),
          SizedBox(height: 5.u),
          Wrap(
            spacing: 5.u,
            runSpacing: 5.u,
            children: [
              Pill(l.callIfta, size: 9, onTap: () => phone.call('107')),
              Pill(l.callAzhar, size: 9, onTap: () => phone.call('19906')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Capabilities extends StatelessWidget {
  const _Capabilities({required this.onPick, required this.mood});
  final ValueChanged<_Mode> onPick;
  final RafiqMood mood;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(child: RafiqArt(size: 56, mood: mood)),
      SizedBox(height: 4.u),
      Heading(context.l.rafiqModesTitle, size: 14, center: true),
      SizedBox(height: 2.u),
      Muted(context.l.rafiqModesSub, size: 9.4, center: true),
      SizedBox(height: 8.u),
      TourAnchor(
        id: 'rafiqModes',
        child: _ModeGrid(onPick: onPick),
      ),
      SizedBox(height: 8.u),
      const TourAnchor(id: 'rafiqAbout', child: RafiqAboutCard()),
    ],
  );
}

/// The question kinds as large buttons, two to a row: what each does is said
/// on the button, so the reader knows before tapping.
class _ModeGrid extends StatelessWidget {
  const _ModeGrid({required this.onPick});
  final ValueChanged<_Mode> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final gap = 7.u;
      final width = (box.maxWidth - gap) / 2;
      // Rows of two, each as tall as its taller button, so larger text never
      // overflows a fixed tile.
      final modes = _Mode.values;
      return Column(
        children: [
          for (var i = 0; i < modes.length; i += 2)
            Padding(
              padding: EdgeInsets.only(bottom: gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (i + 1 < modes.length) ...[
                      SizedBox(width: width, child: _tile(context, modes[i])),
                      SizedBox(width: gap),
                      SizedBox(width: width, child: _tile(context, modes[i + 1])),
                    ] else
                      SizedBox(width: box.maxWidth, child: _tile(context, modes[i])),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _tile(BuildContext context, _Mode mode) {
    final info = _modeInfo(context, mode);
    return Semantics(
      button: true,
      child: AppCard(
        onTap: () => onPick(mode),
        padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 9.u),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28.u,
              height: 28.u,
              decoration: BoxDecoration(color: context.tone.sage, borderRadius: BorderRadius.circular(8.u)),
              child: Icon(info.icon, size: 15.u, color: context.tone.pineText),
            ),
            SizedBox(height: 5.u),
            Heading(info.title, size: 10.8),
            SizedBox(height: 1.u),
            Muted(info.sub, size: 8.6),
          ],
        ),
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView(this.message);
  final _Message message;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bubble(message.text, mine: message.mine),
        if (message.extra != null)
          Padding(
            padding: EdgeInsets.only(top: 8.u),
            child: message.extra,
          ),
        if (message.actions.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 8.u),
            child: Wrap(
              spacing: 6.u,
              runSpacing: 6.u,
              children: [
                for (final a in message.actions) Pill(a.label, selected: true, size: 10, onTap: () => a.run()),
              ],
            ),
          ),
      ],
    );
  }
}

class RafiqPrivacyScreen extends ConsumerWidget {
  const RafiqPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(_aiAllowedProvider).valueOrNull ?? true;
    return AppScreen(
      title: context.l.rafiqPrivacy,
      rafiq: false,
      children: [
        OptionTile(
          context.l.micOnTap,
          selected: true,
          trailing: Icon(Ic.lock, size: 12.u, color: context.tone.muted),
        ),
        OptionTile(
          context.l.aiAllowed,
          sub: context.l.aiAllowedSub,
          multi: true,
          selected: allowed,
          onTap: () => ref.read(storeProvider).setFlag('rafiq_ai', !allowed),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.neverReaches), Muted(context.l.neverReachesBody, size: 10)],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.conversationsLabel), Muted(context.l.conversationsBody, size: 10)],
          ),
        ),
        AppButton(
          context.l.rafiqClearChat,
          tone: ButtonTone.soft,
          onTap: () async {
            await ref.read(storeProvider).clearRafiqHistory();
            unawaited(ref.read(syncServiceProvider).run());
            if (context.mounted) {
              showNote(context, context.l.rafiqChatCleared);
              context.pop(true);
            }
          },
        ),
      ],
    );
  }
}

final _aiAllowedProvider = storeQuery((s, _) => s.flag('rafiq_ai', fallback: true));

/// Human support entry shown whenever someone says they need to talk to a person.
class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final external = ref.read(externalServiceProvider);
    return AppScreen(
      title: context.l.supportTitle,
      rafiq: false,
      children: [
        Body(context.l.supportBody),
        AppCard(
          onTap: () => external.call('16328'),
          child: Row(
            children: [
              Icon(Ic.phone, size: 15.u, color: context.tone.pine),
              SizedBox(width: 7.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.mentalHotline), Muted(context.l.hotlineNote)],
                ),
              ),
            ],
          ),
        ),
        Muted(context.l.hotlineAbroad),
      ],
    );
  }
}

/// One dhikr as the adhkar screens show it: the verse from the mushaf, or the
/// text with its sources, and its virtue when it has one.
class _DhikrCard extends StatelessWidget {
  const _DhikrCard(this.z);

  final Dhikr z;

  @override
  Widget build(BuildContext context) {
    final surah = z.surah;
    return Padding(
      padding: EdgeInsets.only(bottom: 6.u),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (surah != null)
            AyahCard(surah: surah, ayah: z.from!, to: z.from == z.to ? null : z.to, size: 13)
          else
            AppCard(
              child: Column(
                children: [
                  Text(
                    z.text!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 13.u, height: 1.9, color: context.tone.pine),
                  ),
                  if (z.sources.isNotEmpty) RefLine(context.citation(z.sources)),
                ],
              ),
            ),
          if (z.virtue != null) Muted(z.virtue!, center: true, size: 8.8),
        ],
      ),
    );
  }
}

/// Every verse that names a prophet or people, worked out from the mushaf
/// text when the content was built.
final _mentionsProvider = FutureProvider<Map<String, Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/quran_mentions.json');
  return (jsonDecode(raw) as Map<String, dynamic>).cast<String, Json>();
});

/// Every prompt Rafiq is sure to answer from the app's own content, kept only
/// when the handler that answers it recognises it. Typing filters it into
/// suggestions for finishing the question.
final _suggestionsProvider = FutureProvider<List<String>>((ref) async {
  final l = lookupAppLocalizations(const Locale('ar'));
  final content = ref.read(contentProvider);
  final stories = await ref.read(sahabaProvider.future);
  final howto = await ref.read(_howtoProvider.future);
  final guide = await ref.read(guideProvider.future);
  String short(Json c) => ((c['aka'] as List?)?.cast<String>().firstOrNull ?? c['name'] as String);
  List<String> storiesOf(Set<String> groups) => [
    for (final c in stories)
      if (groups.contains(c['group'] ?? 'sahaba')) l.sugStory(short(c)),
  ];
  final howtoPrompts = [
    for (final e in howto)
      for (final p in [l.sugHowto(e['title'] as String)])
        if (rafiqHowto(p, howto)?['key'] == e['key']) p,
  ];
  final screens = [
    for (final e in guide.entries)
      if (!e.route.startsWith('/admin') && guide.named(l.sugOpen(e.title))?.route == e.route) l.sugOpen(e.title),
  ];
  final surahs = [
    for (final n in const [18, 36, 67, 55, 12, 19, 2, 1, 112, 56, 32, 76]) l.sugSurah(content.quran.surah(n).name),
  ];
  final names = [for (final n in content.names.skip(1).take(99)) l.sugName2(n['name'] as String)];
  final topicsRaw = jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/topics.json')) as Json;
  final topics = [for (final t in (topicsRaw['subjects'] as List).cast<Json>()) t['title'] as String];
  return [
    storiesOf({'prophets', 'quran'}),
    storiesOf({'sahaba', 'family'}),
    howtoPrompts,
    [l.sugQiyam10, l.sugQiyam100, l.sugQiyam1000, l.sugWitr],
    [
      for (final p in [l.bareKindProphets, l.bareKindCompanions, l.bareKindBattles, l.bareKindWomen])
        if (rafiqBareTopic(p) != null) p,
    ],
    screens,
    storiesOf({'women'}),
    surahs,
    [l.sugToday, l.sugWeek, l.sugMorning, l.sugNight],
    names,
    [for (final t in topics) l.ayahAbout(t)],
    [
      for (final w in const ['الصبر', 'الجنة', 'الرحمة', 'الصلاة', 'الدنيا', 'النور']) l.countOf(w),
    ],
  ].expand((p) => p).toSet().toList();
});

final _howtoProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/howto.json');
  return (jsonDecode(raw) as List).cast<Json>();
});

final _babyNamesProvider = FutureProvider<Map<String, List<Json>>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/baby_names.json');
  return {
    for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries)
      key: (value as List).cast<Json>(),
  };
});

final _verseLocatorProvider = Provider<VerseLocator>((ref) => VerseLocator(ref.watch(contentProvider).quran));

final _topicFinderProvider = FutureProvider<TopicFinder>((ref) => TopicFinder.load(ref.read(assetBundleProvider)));
