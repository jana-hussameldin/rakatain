import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/app/routes.dart';
import 'package:rakatain/core/content/answers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/search.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/domain/rafiq_intents.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/rafiq/reader_context.dart';
import 'package:rakatain/features/worship/content_search.dart';

class _Action {
  const _Action(this.label, this.run);
  final String label;
  final FutureOr<void> Function() run;
}

class _Message {
  _Message.mine(this.text) : mine = true, actions = const [], extra = null;
  _Message.reply(this.text, {this.actions = const [], this.extra}) : mine = false;

  final bool mine;
  final String text;
  final List<_Action> actions;
  final Widget? extra;
}

/// Where Rafiq's model answers from. The web app calls its own host, so a
/// deployment answers from itself; the phone apps call the published site.
const _agentUrl = String.fromEnvironment('RAFIQ_URL', defaultValue: 'https://rakatain-website.vercel.app/api/rafiq');

/// A copy of the site without the API (such as GitHub Pages) asks the main one.
Uri get _agentEndpoint =>
    kIsWeb && Uri.base.host.endsWith('vercel.app') ? Uri.base.resolve('api/rafiq') : Uri.parse(_agentUrl);

/// One answer from the model: text, verses to show from the bundled mushaf,
/// an in-app route, and the pages the answer was grounded on.
class _AgentAnswer {
  const _AgentAnswer(this.reply, this.verses, this.routes, this.sources);

  factory _AgentAnswer.fromJson(Map<String, dynamic> json) => _AgentAnswer(
    json['reply'] as String,
    [
      for (final v in (json['verses'] as List? ?? const []).cast<List<dynamic>>()) (v[0] as int, v[1] as int),
    ],
    [
      ...(json['actions'] as List? ?? const []).cast<String>(),
      if (json['actions'] == null && json['route'] is String) json['route'] as String,
    ],
    [
      for (final s in (json['sources'] as List? ?? const []).cast<Map<String, dynamic>>())
        (s['title'] as String, s['url'] as String),
    ],
  );

  final String reply;
  final List<(int, int)> verses;

  /// Screens that help act on the answer, offered as buttons and never opened
  /// on their own.
  final List<String> routes;
  final List<(String, String)> sources;
}

/// Answers from the reviewed topics, the mushaf and sound hadith only.
final localAnswererProvider = FutureProvider((ref) async {
  final content = ref.watch(contentProvider);
  final index = jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/topics.json')) as Json;
  return LocalAnswerer(
    subjects: [for (final j in (index['subjects'] as List).cast<Json>()) VerseSubject.fromJson(j)],
    quran: content.quran,
    soundHadith: {
      for (final h in content.hadith.values)
        if (!(h.grade ?? '').contains('\u0636\u0639\u064A\u0641')) h.id: h.text,
    },
    filler: (index['filler'] as List).cast<String>(),
    commit: (index['commit'] as List? ?? const []).cast<String>(),
  );
});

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
  final _scroll = ScrollController();
  final List<_Message> _messages = [];
  bool _listening = false;
  bool _thinking = false;
  bool _talking = false;
  Timer? _talkTimer;

  /// Why the last model call failed, kept only for admins.
  String? _failure;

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
    final ask = widget.ask?.trim();
    if (ask != null && ask.isNotEmpty && ask.length <= 200) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_send(ask));
      });
    }
  }

  @override
  void dispose() {
    _talkTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _add(_Message m) {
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

  /// Every message is answered by the model first, so Rafiq replies to what
  /// was actually said. Only a few things stay on the device: a call for help,
  /// logging a prayer, and short explicit commands such as "open Ya-Sin". When
  /// the model cannot be reached, the on-device answers take over.
  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    _input.clear();
    _add(_Message.mine(text));
    final intent = ref.read(rafiqMatcherProvider).match(text);
    if (_local.contains(intent.type) || (_commands.contains(intent.type) && _isCommand(text))) {
      if (await _assist(intent, text)) return;
      return _respond(intent, text);
    }
    final answer = await _fetchAgent(text);
    if (!mounted) return;
    if (answer != null) return _showAgent(answer);
    if (await _assist(intent, text)) return;
    if (_seeksRuling(text)) return _referToScholars();
    await _respond(intent, text, askedModel: true);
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

  /// When no model answers a question about a ruling, the reader is pointed
  /// to the scholars rather than left with a guess.
  void _referToScholars() {
    final admin = _failure;
    _add(
      _Message.reply(
        context.l.rafiqAskScholars,
        extra: admin == null ? null : Muted(context.l.rafiqDiagnostic(admin), size: 8.4),
        actions: [
          _Action(context.l.callAzhar, () => ref.read(externalServiceProvider).call('19906')),
          _Action(context.l.callIfta, () => ref.read(externalServiceProvider).call('107')),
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

  /// Commands that already know their screen; the app map must not reroute them.
  static const _handledDirectly = {
    RafiqIntentType.openSurah,
    RafiqIntentType.openPage,
    RafiqIntentType.adhkar,
    RafiqIntentType.qibla,
    RafiqIntentType.whatNow,
    RafiqIntentType.testMe,
  };

  /// Answers the "what does this name mean" and "where do I find" questions
  /// on the device. Safety matches always pass through untouched.
  Future<bool> _assist(RafiqIntent intent, String text) async {
    if (_private.contains(intent.type)) return false;
    const nameTypes = {RafiqIntentType.explain, RafiqIntentType.unknown, RafiqIntentType.namesHelp};
    final name = nameTypes.contains(intent.type) ? _nameIn(text) : null;
    if (name != null) {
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
    final asksWhere =
        ref.read(contentProvider).rafiqLexicon['where'] is List &&
        (ref.read(contentProvider).rafiqLexicon['where'] as List).cast<String>().any(normalizeArabic(text).contains);
    if (_handledDirectly.contains(intent.type)) return false;
    // A question about a subject ("what is the virtue of ...") is answered,
    // not turned into a trip to whichever screen shares a word with it.
    if (!asksWhere && !_asksToGo(text)) return false;
    final guide = await ref.read(guideProvider.future);
    final hit = guide.best(text);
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

  bool _asksToGo(String text) {
    final verbs = ref.read(contentProvider).rafiqLexicon['go'];
    return verbs is List && verbs.cast<String>().any(normalizeArabic(text).contains);
  }

  /// Index of a divine name written in full in the text. The word "Allah" on
  /// its own is skipped since nearly every sentence carries it.
  int? _nameIn(String text) {
    final folded = ' ${skeleton(text)} ';
    final names = ref.read(contentProvider).names;
    int? best;
    var bestLength = 0;
    for (var i = 1; i < names.length; i++) {
      final n = skeleton(names[i]['name'] as String);
      if (n.length > bestLength && folded.contains(' $n ')) {
        best = i;
        bestLength = n.length;
      }
    }
    return best;
  }

  Future<void> _respond(RafiqIntent intent, String text, {bool askedModel = false}) async {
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
        if (mounted)
          _add(
            _Message.reply(
              context.l.rafiqTest(items.length),
              actions: [
                _Action(
                  context.l.reciteVoice,
                  () => context.push(
                    '/test/recite?surah=${items.firstOrNull?.surah ?? 67}&ayah=${items.firstOrNull?.ayah ?? 1}',
                  ),
                ),
                _Action(
                  context.l.questionsWords,
                  () => context.push('/test/surah?surah=${items.firstOrNull?.surah ?? 67}'),
                ),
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
            extra: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
        await _askGateway(text, askedModel: askedModel);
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

  /// Free questions go to the server gateway with identifiers removed, only if
  /// the user allowed it. The answer may reference content ids, never quote text.
  Future<void> _askGateway(String text, {bool askedModel = false}) async {
    // The curated subjects, matched on single words, answer when the model
    // cannot be reached or is turned off.
    final local = (await ref.read(localAnswererProvider.future)).answer(text);
    if (!mounted) return;
    if (!askedModel) {
      final answer = await _fetchAgent(text);
      if (!mounted) return;
      if (answer != null) return _showAgent(answer);
    }
    if (local.subject != null || !local.isEmpty) return _showLocal(local);
    if (_showSearch(text)) return;
    _add(
      _Message.reply(
        context.l.rafiqNotFound,
        extra: _failure == null ? null : Muted(context.l.rafiqDiagnostic(_failure!), size: 8.4),
        actions: [
          // Outside sources are the reader's call: it opens their browser,
          // and the reply says plainly the results were not reviewed here.
          _Action(
            context.l.rafiqSearchWeb,
            () => ref
                .read(externalServiceProvider)
                .open('https://www.google.com/search?q=${Uri.encodeQueryComponent(text)}'),
          ),
        ],
      ),
    );
  }

  /// The model's answer, or null when it is turned off or cannot be reached.
  Future<_AgentAnswer?> _fetchAgent(String text) async {
    _failure = null;
    if (!await ref.read(storeProvider).flag('rafiq_ai', fallback: true) || !mounted) return null;
    setState(() => _thinking = true);
    _AgentAnswer? answer;
    String? reason;
    try {
      final guide = await ref.read(guideProvider.future);
      final me = await describeReader(ref);
      final history = [
        for (final m in _messages.reversed.skip(1).take(8).toList().reversed) {'mine': m.mine, 'text': m.text},
      ];
      final response = await http
          .post(
            _agentEndpoint,
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({'text': scrubPersonalData(text), 'history': history, 'map': guide.map, 'me': me}),
          )
          .timeout(const Duration(seconds: 32));
      final body = utf8.decode(response.bodyBytes);
      if (response.statusCode == 200) {
        answer = _AgentAnswer.fromJson(jsonDecode(body) as Map<String, dynamic>);
      } else {
        reason = '${response.statusCode} ${body.length > 220 ? body.substring(0, 220) : body}';
      }
    } on Object catch (error) {
      reason = '$error';
    }
    // The reason a model did not answer is shown to admins only, to diagnose.
    if (reason != null && (ref.read(isAdminProvider).valueOrNull ?? false)) _failure = reason;
    if (mounted) setState(() => _thinking = false);
    return answer;
  }

  void _showAgent(_AgentAnswer answer) {
    final reply = answer.reply;
    final quran = ref.read(contentProvider).quran;
    final verses = [
      for (final (surah, ayah) in answer.verses)
        if (quran.isValid(surah, ayah)) (surah, ayah),
    ];
    final guide = ref.read(guideProvider).valueOrNull;
    final sources = answer.sources;
    _add(
      _Message.reply(
        reply,
        extra: verses.isEmpty && sources.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (surah, ayah) in verses)
                    Padding(
                      padding: EdgeInsets.only(bottom: 5.u),
                      child: AyahCard(surah: surah, ayah: ayah, size: 12),
                    ),
                  if (sources.isNotEmpty) ...[
                    Muted(context.l.rafiqSources, size: 8.6),
                    SizedBox(height: 3.u),
                    Wrap(
                      spacing: 4.u,
                      runSpacing: 4.u,
                      children: [
                        for (final (title, url) in sources)
                          Pill(title, icon: Ic.bookOpen, size: 9, onTap: () => ref.read(externalServiceProvider).open(url)),
                      ],
                    ),
                  ],
                ],
              ),
        actions: [
          for (final route in answer.routes)
            if (guide?.entries.where((e) => e.route == route).firstOrNull case final entry?)
              _Action(entry.title, () => _visit(entry.route)),
        ],
      ),
    );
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
        actions: [_Action(context.l.anotherDua, () => context.push('/duas'))],
      ),
    );
    return true;
  }

  void _showLocal(LocalAnswer local) {
    final subject = local.subject;
    final first = local.verses.firstOrNull;
    _add(
      _Message.reply(
        subject != null
            ? context.l.rafiqAboutSubject(subject)
            : local.verses.isNotEmpty
            ? context.l.rafiqVersesWith(local.terms.join(' '))
            : context.l.rafiqHadithFound,
        extra: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (surah, from, to) in local.verses)
              Padding(
                padding: EdgeInsets.only(bottom: 5.u),
                child: AyahCard(surah: surah, ayah: from, to: to == from ? null : to, size: 12),
              ),
            for (final id in local.hadith)
              Padding(padding: EdgeInsets.only(bottom: 5.u), child: HadithCard(id, size: 11)),
          ],
        ),
        actions: [
          if (local.wantsHabit) _Action(context.l.rafiqBuildHabit, () => context.push('/habit/pick')),
          for (final (route, label) in local.go) _Action(label, () => context.push(route)),
          if (first != null)
            _Action(context.l.openInMushaf, () => context.push('/mushaf?surah=${first.$1}&ayah=${first.$2}&visit=1')),
          if (first != null) _Action(context.l.rafiqExplainVerse, () => context.push('/ayah/${first.$1}/${first.$2}')),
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
    final suggestions = [
      context.l.sugToday,
      context.l.sugWhere,
      context.l.sugName,
      context.l.sugOpenYasin,
      context.l.sugWeek,
      context.l.sugTest,
    ];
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
                  onTap: () => context.push('/rafiq/privacy'),
                ),
              ),
            ),
            if (_messages.isNotEmpty) _AgentStrip(mood: _mood),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: EdgeInsets.symmetric(horizontal: 11.u, vertical: 4.u),
                children: [
                  if (_messages.isEmpty) _Capabilities(onPick: _send, mood: _mood),
                  for (final m in _messages)
                    Padding(
                      padding: EdgeInsets.only(bottom: 6.u),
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
            ),
            SizedBox(
              height: 26.u,
              child: HorizontalRail(
                padding: EdgeInsets.symmetric(horizontal: 11.u),
                children: [
                  for (final s in suggestions)
                    Padding(
                      padding: EdgeInsetsDirectional.only(end: 4.u),
                      child: Pill(s, onTap: () => _send(s)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(11.u, 4.u, 11.u, 8.u),
              child: Row(
                children: [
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
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(hintText: _listening ? context.l.sayRafiq : context.l.typeOrSpeak),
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

class _Capabilities extends StatelessWidget {
  const _Capabilities({required this.onPick, required this.mood});
  final ValueChanged<String> onPick;
  final RafiqMood mood;

  @override
  Widget build(BuildContext context) {
    final items = [
      (context.l.capDo, context.l.capDoSub, context.l.sugOpenYasin),
      (context.l.capGuide, context.l.capGuideSub, context.l.sugWhatNow),
      (context.l.capExplain, context.l.capExplainSub, context.l.capExplainAsk),
      (context.l.capTest, context.l.capTestSub, context.l.sugTest),
      (context.l.capPlan, context.l.capPlanSub, context.l.capPlanAsk),
      (context.l.capCare, context.l.capCareSub, context.l.capCareAsk),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: RafiqArt(size: 64, mood: mood)),
        SizedBox(height: 4.u),
        Heading(context.l.rafiqHelpQ, size: 14, center: true),
        SizedBox(height: 7.u),
        TileGrid(
          children: [
            for (final (title, sub, ask) in items)
              AppCard(
                onTap: () => onPick(ask),
                padding: EdgeInsets.symmetric(horizontal: 7.u, vertical: 8.u),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [Heading(title, size: 10), Muted(sub, size: 8.4)],
                ),
              ),
          ],
        ),
      ],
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
            padding: EdgeInsets.only(top: 4.u),
            child: message.extra,
          ),
        if (message.actions.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 4.u),
            child: Wrap(
              spacing: 4.u,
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
