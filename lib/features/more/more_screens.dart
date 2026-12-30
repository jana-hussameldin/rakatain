import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/flow/flow_screen.dart';
import 'package:rakatain/features/library/chapters.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/home/home_screen.dart' show maybeStartTour;
import 'package:rakatain/features/learn/day_facts.dart';
import 'package:rakatain/features/sahaba/sahaba_screens.dart';

/// Approved charities, fetched once while the screen is open
/// rather than again on every rebuild.
final _charitiesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.read(accountServiceProvider).select('charities', where: {'status': 'approved'}),
);

/// Approved audio lessons, fetched once while the screen is open
/// rather than again on every rebuild.
final _audioLessonsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.read(accountServiceProvider).select('audio_lessons', where: {'status': 'approved'}),
);

class _Group {
  const _Group(this.icon, this.title, this.items);
  final IconData icon;
  final String title;
  final List<(String, VoidCallback)> items;
}

/// Screen 30.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void go(String r) => context.push(r);
    final groups = [
      _Group(Ic.bookOpen, context.l.moreQuran, [
        (context.l.identifyTitle, () => go('/identify')),
        (context.l.similarTitle, () => go('/similar')),
        (context.l.journalTitle, () => go('/journal')),
        (context.l.verseForYou, () => go('/verse')),
        (context.l.testTitle, () => context.openWithIntro(ref, 'test', '/test')),
      ]),
      _Group(Ic.headphones, context.l.moreListen, [
        (context.l.recitationsTitle, () => go('/recitations')),
        (context.l.sleepTitle, () => go('/sleep')),
        (context.l.listenTitle, () => go('/listen')),
      ]),
      _Group(Ic.calendarCheck, context.l.moreWorship, [
        (context.l.hisnTitle, () => go('/hisn')),
        (context.l.catIstighfar, () => go('/adhkar/istighfar')),
        (context.l.catSalawat, () => go('/adhkar/salawat')),
        (context.l.catTasbih, () => go('/adhkar/tasbih')),
        (context.l.qadaTitle, () => go('/qada')),
        (context.l.excusedTitle, () => go('/excused')),
        (context.l.travelTitle, () => go('/travel')),
      ]),
      _Group(Ic.graduationCap, context.l.moreLearn, [
        (context.l.sunnahTitle, () => go('/sunnah')),
        (context.l.namesTitle, () => go('/names')),
        (context.l.strengthsTitle, () => go('/strengths')),
        (context.l.peopleTitle, () => go('/people')),
        (context.l.storiesTitle, () => context.openWithIntro(ref, 'stories', '/stories')),
        (context.l.seerahTitle, () => go('/seerah')),
        (context.l.fiqhTitle, () => go('/fiqh')),
        (context.l.dailyFiqhTitle, () => go('/daily-fiqh')),
        (context.l.tajweedTitle, () => go('/tajweed')),
        (context.l.learnReadTitle, () => go('/learn-read')),
        (context.l.newMuslimTitle, () => go('/new-muslim')),
      ]),
      _Group(Ic.handHeart, context.l.moreGood, [
        (context.l.zakatTitle, () => go('/zakat')),
        (context.l.piggyTitle, () => context.openWithIntro(ref, 'give', '/piggy')),
        (context.l.charitiesTitle, () => go('/charities')),
        (context.l.pointToGood, () => go('/refer')),
      ]),
      _Group(Ic.calendarHeart, context.l.moreSeasons, [
        (context.l.seasonsTitle, () => go('/seasons')),
        (context.l.ramadanMode, () => go('/ramadan')),
        (context.l.cardsTitle, () => go('/cards')),
      ]),
      _Group(Ic.messagesSquare, context.l.moreCommunity, [
        (context.l.askTitle, () => go('/ask')),
        (context.l.pleaseMakeDua, () => go('/pray-for-me')),
        (context.l.youthQuestions, () => go('/youth')),
      ]),
      _Group(Ic.user, context.l.moreYou, [
        (context.l.myProgress, () => go('/progress')),
        (context.l.weekReportTitle, () => go('/week-report')),
        (context.l.savedTitle, () => go('/saved')),
        (context.l.widgetsTitle, () => go('/widgets')),
        (context.l.settingsTitle, () => go('/settings')),
        (
          context.l.tourAgain,
          () {
            context.go('/home');
            unawaited(maybeStartTour(context, ref, again: true));
          },
        ),
      ]),
    ];
    final admin = ref.watch(isAdminProvider).valueOrNull ?? false;
    return AppScreen(
      back: false,
      title: context.l.tabMore,
      trailing: admin
          ? BarIcon(Ic.plus, label: context.l.settingsBroadcast, onTap: () => context.push('/admin/broadcast'))
          : null,
      children: [
        Pressable(
          onTap: () => go('/search'),
          semanticLabel: context.l.searchAll,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 8.u),
            decoration: BoxDecoration(
              color: surfaceOf(context),
              borderRadius: BorderRadius.circular(12.u),
              border: Border.all(color: context.tone.inputLine),
            ),
            child: Row(
              children: [
                Icon(Ic.search, size: 13.u, color: context.tone.muted),
                SizedBox(width: 6.u),
                Expanded(child: Muted(context.l.searchAllHint, size: 10)),
                FeatureArt(Ic.messageCircle, size: 12),
              ],
            ),
          ),
        ),
        for (final (i, g) in groups.indexed) Reveal(index: i, child: _GroupCard(g)),
      ],
    );
  }
}

class _GroupCard extends StatefulWidget {
  const _GroupCard(this.group);
  final _Group group;

  @override
  State<_GroupCard> createState() => _GroupCardState();
}

class _GroupCardState extends State<_GroupCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    return AppCard(
      onTap: g.items.length == 1 ? g.items.first.$2 : () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(g.icon, size: 12),
              SizedBox(width: 7.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(g.title), Muted(g.items.map((e) => e.$1).take(4).join('\u060C '), size: 8.8)],
                ),
              ),
              AnimatedRotation(
                turns: _open ? 0.25 : 0,
                duration: Motion.fast,
                child: Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
              ),
            ],
          ),
          AnimatedSize(
            duration: Motion.medium,
            curve: Motion.enter,
            child: _open
                ? Padding(
                    padding: EdgeInsets.only(top: 6.u),
                    child: Wrap(
                      spacing: 4.u,
                      runSpacing: 6.u,
                      children: [for (final (label, onTap) in g.items) Pill(label, size: 10, onTap: onTap)],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// "عايز قصة مين؟": a name typed here goes to Rafiq, who opens that story.
class _AskStoryCard extends StatefulWidget {
  const _AskStoryCard();

  @override
  State<_AskStoryCard> createState() => _AskStoryCardState();
}

class _AskStoryCardState extends State<_AskStoryCard> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final ask = t.contains('قص') || t.contains('احكي') ? t : context.l.sugStory(t);
    _text.clear();
    context.push('/rafiq?ask=${Uri.encodeComponent(ask)}');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return AppCard(
      child: Row(
        children: [
          const RafiqArt(size: 30),
          SizedBox(width: 7.u),
          Expanded(
            child: TextField(
              controller: _text,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _go(),
              decoration: InputDecoration(hintText: l.storiesAskHint, labelText: l.storiesAskTitle),
            ),
          ),
          SizedBox(width: 5.u),
          BarIcon(Ic.send, label: l.storiesAskTitle, onTap: _go),
        ],
      ),
    );
  }
}

class StoriesScreen extends ConsumerStatefulWidget {
  const StoriesScreen({super.key});

  @override
  ConsumerState<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends ConsumerState<StoriesScreen> {
  int _tab = 0;

  /// Each shelf: the told stories (in chapters) of these groups, then the
  /// verse stories of these categories that no told story already covers.
  static const _shelves = [
    ({
      'groups': {'prophets'},
      'cats': {'prophets'},
      'keys': <String>{},
    }),
    ({
      'groups': {'sahaba', 'family'},
      'cats': <String>{},
      'keys': <String>{},
    }),
    ({
      'groups': {'battles'},
      'cats': <String>{},
      'keys': <String>{},
    }),
    ({
      'groups': {'women', 'quran', 'family'},
      'cats': {'women'},
      'keys': <String>{},
    }),
    ({
      'groups': {'figures'},
      'cats': <String>{},
      'keys': {'luqman', 'qarun', 'talut', 'habil', 'jannatayn'},
    }),
    ({
      'groups': <String>{},
      'cats': {'animals'},
      'keys': {'kahf', 'khidr', 'ukhdud', 'jannah', 'qarya', 'fil'},
    }),
  ];

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final stories = ref.watch(contentProvider).stories;
    final told = ref.watch(sahabaProvider).valueOrNull ?? const <Json>[];
    final shelf = _shelves[_tab];
    final tellings = [
      for (final c in told)
        if (shelf['groups']!.contains(c['group'] ?? 'sahaba')) c,
    ];
    final covered = {for (final c in told) c['verses']};
    final verseStories = [
      for (final s in stories)
        if ((shelf['cats']!.contains(s['cat']) || shelf['keys']!.contains(s['key'])) && !covered.contains(s['key'])) s,
    ];
    final tabs = [
      l.catProphets,
      l.groupSahaba,
      l.groupBattles,
      l.catWomenStories,
      l.groupFigures,
      l.catQuranStories,
      l.catSeerah,
    ];
    return AppScreen(
      title: l.storiesTitle,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, name) in tabs.indexed) ...[
                Pill(
                  name,
                  selected: _tab == i,
                  onTap: () => i == tabs.length - 1 ? context.push('/seerah') : setState(() => _tab = i),
                ),
                SizedBox(width: 5.u),
              ],
            ],
          ),
        ),
        Muted(switch (_tab) {
          0 => l.groupProphetsIntro,
          1 => l.sahabaIntro,
          2 => l.groupBattlesIntro,
          3 => l.groupWomenAllIntro,
          4 => l.groupFiguresIntro,
          _ => l.groupQuranStoriesIntro,
        }, size: 9.8),
        if (_tab == 0) ...[const StoryInviteCard(), const _AskStoryCard(), const DayFactCard(DayFactKind.stories)],
        for (final c in tellings) StoryCoverCard(c),
        if (tellings.isNotEmpty && verseStories.isNotEmpty) SectionLabel(l.storiesFromVerses),
        for (final s in verseStories)
          AppCard(
            onTap: () => context.push('/stories/${s['key']}'),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Heading(s['title'] as String), Muted(_refs(context, ref, s))],
                  ),
                ),
                ReadTick('stories:${s['key']}'),
                SizedBox(width: 4.u),
                Muted(l.minutesShort(s['minutes']!)),
              ],
            ),
          ),
        Muted(l.storiesNote, center: true),
      ],
    );
  }

  String _refs(BuildContext context, WidgetRef ref, Json s) {
    final quran = ref.read(contentProvider).quran;
    return (s['refs'] as List)
        .cast<List<dynamic>>()
        .map((r) => '${quran.surah(r[0] as int).name} ${r[1]}${r[1] == r[2] ? '' : '-${r[2]}'}')
        .join(' · ');
  }
}

/// Screen 31: the chapter is the verses themselves, read or heard.
class StoryScreen extends ConsumerWidget {
  const StoryScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(contentProvider).stories.firstWhere((e) => e['key'] == id);
    final refs = (s['refs'] as List).cast<List<dynamic>>();
    final chapters = ref.watch(chaptersProvider).valueOrNull?['stories']?[id];
    return AppScreen(
      title: s['title'] as String,
      night: true,
      rafiq: false,
      footer: AppButton(
        context.l.listen,
        icon: Ic.play,
        onTap: () async {
          final r = refs.first;
          await ref.read(quranAudioProvider).playRange(context, r[0] as int, r[1] as int, r[2] as int);
          if (context.mounted) context.push('/player');
        },
      ),
      children: [
        if (chapters != null) ...[
          Muted(context.l.storyChaptersIntro, size: 9.8),
          ChapterList(chapters),
        ] else
          for (final r in refs)
            AyahCard(
              surah: r[0] as int,
              ayah: r[1] as int,
              to: r[1] == r[2] ? null : r[2] as int,
              size: 12.5,
              mark: true,
            ),
        ReadToggle('stories:$id'),
        Muted(context.l.noDepiction, center: true),
      ],
    );
  }
}

final _seerahProgressProvider = storeQuery((s, _) async => int.tryParse(await s.setting('seerah_at') ?? '') ?? 0);

class SeerahScreen extends ConsumerWidget {
  const SeerahScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(contentProvider).seerah;
    final at = ref.watch(_seerahProgressProvider).valueOrNull ?? 0;
    return AppScreen(
      title: context.l.seerahTitle,
      footer: at < events.length
          ? AppButton(context.l.continueNamed(events[at]['title'] as String), onTap: () => context.push('/seerah/$at'))
          : null,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Muted(context.l.reachedEvent(at, events.length), size: 10)),
            SizedBox(width: 6.u),
            Heading('${(at / events.length * 100).round()}%', size: 10),
          ],
        ),
        ProgressBar(at / events.length),
        for (final (i, e) in events.indexed)
          OptionTile(
            context.l.eventTitle(e['title'] as String, e['sub'] as String),
            selected: i < at,
            sub: [
              if (e['text'] != null) e['text'] as String,
              if (e['s'] != null) context.ayahLabel(e['s'] as int, e['a'] as int, e['b'] as int),
            ].join('\n'),
            onTap: () => context.push('/seerah/$i'),
          ),
        Muted(context.l.seerahNote, center: true),
      ],
    );
  }
}

/// One event of the seerah told in full, in order, with its sources and the
/// verses that speak of it.
class SeerahEventScreen extends ConsumerWidget {
  const SeerahEventScreen({required this.index, super.key});

  final int index;

  Future<void> _reached(WidgetRef ref, int next) async {
    final store = ref.read(storeProvider);
    final at = int.tryParse(await store.setting('seerah_at') ?? '') ?? 0;
    if (next > at) await store.setSetting('seerah_at', '$next');
    ref.invalidate(_seerahProgressProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final events = ref.watch(contentProvider).seerah;
    final i = index.clamp(0, events.length - 1);
    final e = events[i];
    final last = i == events.length - 1;
    return AppScreen(
      title: e['title'] as String,
      footer: AppButton(
        last ? l.finish : l.continueNamed(events[i + 1]['title'] as String),
        onTap: () async {
          await _reached(ref, i + 1);
          if (!context.mounted) return;
          last ? context.pop() : context.pushReplacement('/seerah/${i + 1}');
        },
      ),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Pill(e['sub'] as String)),
            SizedBox(width: 6.u),
            Muted(l.lessonOf(i + 1, events.length), size: 9),
          ],
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (n, p) in (e['details'] as List? ?? [e['text']]).cast<String>().indexed) ...[
                if (n > 0) SizedBox(height: 7.u),
                Body(p, size: 10.8),
              ],
            ],
          ),
        ),
        if (e['s'] != null)
          AyahCard(surah: e['s'] as int, ayah: e['a'] as int, to: e['b'] == e['a'] ? null : e['b'] as int, size: 12.5),
        if (e['srcs'] case final List srcs)
          InfoCard(
            color: context.tone.sage,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(l.sourcesLabel, size: 10),
                SizedBox(height: 2.u),
                Body(srcs.cast<String>().join('، '), size: 9.6),
              ],
            ),
          ),
      ],
    );
  }
}

/// Three questions a day, drawn from the reviewed quiz bank.
class DailyFiqhScreen extends ConsumerStatefulWidget {
  const DailyFiqhScreen({super.key});

  @override
  ConsumerState<DailyFiqhScreen> createState() => _DailyFiqhScreenState();
}

class _DailyFiqhScreenState extends ConsumerState<DailyFiqhScreen> {
  int _i = 0;
  int? _picked;

  @override
  Widget build(BuildContext context) {
    // Every fiqh and prayer question in the bank, in a fixed shuffled order:
    // three new ones each day, and none comes back until all have been asked.
    final topics = {context.l.quizTopicFiqh, context.l.quizTopicPrayer};
    final all = [
      for (final q in ref.watch(contentProvider).quiz)
        if (topics.contains(q['topic'])) q,
    ]..shuffle(Random(7));
    final day = DateTime.now().difference(DateTime(2026)).inDays;
    final q = all[(day * 3 + _i) % all.length];
    final options = (q['options'] as List).cast<String>();
    return AppScreen(
      title: context.l.dailyFiqhTitle,
      footer: _picked != null
          ? AppButton(
              _i < 2 ? context.l.nextQuestion : context.l.finish,
              onTap: () {
                if (_i < 2) {
                  setState(() {
                    _i++;
                    _picked = null;
                  });
                } else {
                  context.pop();
                }
              },
            )
          : null,
      children: [
        Muted(context.l.questionOf3(_i + 1), size: 10),
        Heading(q['q'] as String, size: 14),
        for (var o = 0; o < options.length; o++)
          OptionTile(
            options[o],
            selected: _picked != null && o == q['answer'],
            onTap: _picked != null ? null : () => setState(() => _picked = o),
          ),
        if (_picked != null)
          Reveal(
            child: InfoCard(
              color: _picked == q['answer'] ? context.tone.sage : context.tone.amberLight,
              child: Body(q['explain'] as String, size: 10),
            ),
          ),
      ],
    );
  }
}

/// A guided path through what already exists in the app.
class NewMuslimScreen extends StatelessWidget {
  const NewMuslimScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final steps = [
      (context.l.nmShahada, ''),
      (context.l.nmWudu, '/fiqh/0'),
      (context.l.nmPrayer, '/prayer/understand'),
      (context.l.nmFatiha, '/mushaf?surah=1&visit=1'),
      (context.l.nmFast, '/fiqh/2'),
      (context.l.nmQuestions, '/ask'),
    ];
    return AppScreen(
      title: context.l.newMuslimTitle,
      children: [
        Heading(context.l.nmWelcome, size: 13),
        Muted(context.l.nmSub, size: 10),
        for (final (i, (title, route)) in steps.indexed)
          AppCard(
            onTap: route.isEmpty ? () => _shahada(context) : () => context.push(route),
            child: Row(
              children: [
                Avatar('${i + 1}', size: 20),
                SizedBox(width: 7.u),
                Expanded(child: Heading(title)),
              ],
            ),
          ),
      ],
    );
  }
}

void _shahada(BuildContext context) {
  showAppSheet<void>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(context.l.shahadaText, size: 13, center: true),
        SizedBox(height: 5.u),
        Body(context.l.shahadaMeaning, size: 10, center: true),
        SizedBox(height: 5.u),
        const AyahCard(surah: 47, ayah: 19, until: 6, size: 12),
      ],
    ),
  );
}

/// A playlist of whole surahs or passages, ready-made or built by the reader.
class ListenTrack {
  const ListenTrack({required this.title, required this.passages, this.sub, this.source});

  static const key = 'listen_tracks';

  final String title;
  final String? sub;
  final String? source;
  final List<(int, int, int)> passages;

  static List<(int, int, int)> _passages(Object? raw) => [
    for (final p in (raw as List).cast<List<dynamic>>()) (p[0] as int, p[1] as int, p[2] as int),
  ];

  factory ListenTrack.fromJson(Json j) => ListenTrack(
    title: j['title'] as String,
    sub: j['sub'] as String?,
    source: j['src'] as String?,
    passages: _passages(j['passages']),
  );

  static String encode(List<ListenTrack> list) => jsonEncode([
    for (final t in list)
      {
        'title': t.title,
        'passages': [
          for (final (s, a, b) in t.passages) [s, a, b],
        ],
      },
  ]);
}

final _tracksProvider = FutureProvider<List<ListenTrack>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/tracks.json');
  return [for (final j in (jsonDecode(raw) as List).cast<Json>()) ListenTrack.fromJson(j)];
});

final _myTracksProvider = storeQuery((s, _) async {
  final raw = await s.setting(ListenTrack.key);
  return raw == null
      ? const <ListenTrack>[]
      : [for (final j in (jsonDecode(raw) as List).cast<Json>()) ListenTrack.fromJson(j)];
});

Future<void> _playTrack(BuildContext context, WidgetRef ref, List<(int, int, int)> passages) async {
  await ref.read(quranAudioProvider).playPassages(context, passages);
  if (context.mounted) await context.push('/player');
}

/// The reader names a track and picks its surahs in the order they tap them.
Future<void> _addTrack(BuildContext context, WidgetRef ref) async {
  final quran = ref.read(contentProvider).quran;
  final name = TextEditingController();
  final picked = <int>[];
  final ok = await showAppSheet<bool>(
    context,
    (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(sheet.l.trackAdd, size: 13),
          SizedBox(height: 4.u),
          TextField(
            controller: name,
            maxLength: 40,
            decoration: InputDecoration(hintText: sheet.l.trackNameHint),
          ),
          Muted(picked.isEmpty ? sheet.l.trackPick : picked.map((s) => quran.surah(s).name).join(' · '), size: 9.5),
          SizedBox(height: 4.u),
          SizedBox(
            height: 260.u,
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 4.u,
                runSpacing: 4.u,
                children: [
                  for (var n = 1; n <= 114; n++)
                    Pill(
                      quran.surah(n).name,
                      selected: picked.contains(n),
                      onTap: () => setSheet(() => picked.contains(n) ? picked.remove(n) : picked.add(n)),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: 6.u),
          AppButton(sheet.l.save, onTap: picked.isEmpty ? null : () => Navigator.pop(sheet, true)),
        ],
      ),
    ),
  );
  final title = name.text.trim();
  name.dispose();
  if (ok != true || picked.isEmpty || !context.mounted) return;
  final track = ListenTrack(
    title: title.isEmpty ? picked.map((s) => quran.surah(s).name).join(' · ') : title,
    passages: [for (final s in picked) (s, 1, quran.surah(s).count)],
  );
  final list = [...ref.read(_myTracksProvider).valueOrNull ?? const <ListenTrack>[], track];
  await ref.read(storeProvider).setSetting(ListenTrack.key, ListenTrack.encode(list));
}

class _TrackCard extends StatelessWidget {
  const _TrackCard({required this.title, required this.onTap, this.sub, this.source, this.onDelete});

  final String title;
  final String? sub;
  final String? source;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          FeatureArt(Ic.play, size: 12),
          SizedBox(width: 7.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Heading(title), if (sub != null) Muted(sub!), if (source != null) Muted(source!, size: 8.5)],
            ),
          ),
          if (onDelete != null)
            IconButton(
              tooltip: context.l.trackDelete,
              icon: Icon(Ic.trash, size: 13.u, color: context.tone.muted),
              onPressed: onDelete,
            ),
        ],
      ),
    );
  }
}

/// Screen 32. Anything recorded plays only after its rights are confirmed, so the
/// list is read from the reviewed table; routes built on the Quran work today.
class ListenScreen extends ConsumerWidget {
  const ListenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppScreen(
      title: context.l.listenTitle,
      children: [
        Heading(context.l.readyRoutes),
        AppCard(
          onTap: () => context.push('/recitations'),
          child: Row(
            children: [
              FeatureArt(Ic.headphones, size: 12),
              SizedBox(width: 7.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.recitationsTitle), Muted(context.l.recitationsSub)],
                ),
              ),
            ],
          ),
        ),
        AppCard(
          onTap: () => context.push('/reciters'),
          child: Row(
            children: [
              FeatureArt(Ic.car, size: 12),
              SizedBox(width: 7.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.roadMode), Muted(context.l.roadModeSub)],
                ),
              ),
            ],
          ),
        ),
        for (final t in ref.watch(_tracksProvider).valueOrNull ?? const <ListenTrack>[])
          _TrackCard(title: t.title, sub: t.sub, source: t.source, onTap: () => _playTrack(context, ref, t.passages)),
        Row(
          children: [
            Expanded(child: Heading(context.l.myTracks)),
            BarIcon(Ic.plus, label: context.l.trackAdd, onTap: () => _addTrack(context, ref)),
          ],
        ),
        if ((ref.watch(_myTracksProvider).valueOrNull ?? const []).isEmpty)
          Pressable(onTap: () => _addTrack(context, ref), child: Muted(context.l.myTracksEmpty, size: 9.8)),
        for (final (i, t) in (ref.watch(_myTracksProvider).valueOrNull ?? const <ListenTrack>[]).indexed)
          _TrackCard(
            title: t.title,
            sub: t.passages.map((p) => ref.read(contentProvider).quran.surah(p.$1).name).join(' · '),
            onTap: () => _playTrack(context, ref, t.passages),
            onDelete: () async {
              final list = [...ref.read(_myTracksProvider).valueOrNull ?? const <ListenTrack>[]]..removeAt(i);
              await ref.read(storeProvider).setSetting(ListenTrack.key, list.isEmpty ? null : ListenTrack.encode(list));
            },
          ),
        Heading(context.l.lessonsLabel),
        FutureBuilder(
          future: ref.watch(_audioLessonsProvider.future),
          builder: (context, snap) {
            final rows = snap.data ?? const [];
            if (rows.isEmpty) return EmptyNote(context.l.lessonsEmpty, icon: Ic.headphones);
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.only(bottom: 5.u),
                    child: AppCard(
                      onTap: () => ref.read(externalServiceProvider).open(r['url'] as String),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Heading(r['title'] as String), Muted(r['subtitle'] as String? ?? '')],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Screen 34. Estimate only; the threshold and special cases stay with reviewers.
class ZakatScreen extends ConsumerStatefulWidget {
  const ZakatScreen({super.key});

  @override
  ConsumerState<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends ConsumerState<ZakatScreen> {
  final _grams = TextEditingController();
  final _price = TextEditingController();
  final _savings = TextEditingController();
  int _karat = 21;
  bool _yearPassed = true;

  /// 0: gold, 1: saved money.
  int _kind = 0;

  @override
  void dispose() {
    _grams.dispose();
    _price.dispose();
    _savings.dispose();
    super.dispose();
  }

  Widget _cash(BuildContext context) {
    final savings = double.tryParse(_savings.text) ?? 0;
    final price = double.tryParse(_price.text) ?? 0;
    final result = cashZakat(savings: savings, pricePerGram21k: price);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _savings,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.zakatSavings),
        ),
        SizedBox(height: 6.u),
        TextField(
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.gramPrice21),
        ),
        SizedBox(height: 6.u),
        OptionTile(
          context.l.yearPassed,
          multi: true,
          selected: _yearPassed,
          onTap: () => setState(() => _yearPassed = !_yearPassed),
        ),
        SizedBox(height: 6.u),
        AppCard(
          child: Column(
            children: [
              Muted(context.l.zakatRate, center: true),
              SizedBox(height: 3.u),
              if (price <= 0)
                Body(context.l.zakatNeedPrice, center: true)
              else ...[
                Muted(context.l.zakatNisabValue(result.nisabValue.toStringAsFixed(0)), center: true),
                if (!_yearPassed)
                  Body(context.l.zakatNoYear, center: true)
                else if (savings > 0 && !result.reachesNisab)
                  Body(context.l.zakatCashBelow, center: true)
                else if (savings > 0)
                  Heading(context.l.zakatCashDue(result.due.toStringAsFixed(0)), size: 15, center: true),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final grams = double.tryParse(_grams.text) ?? 0;
    final price = double.tryParse(_price.text);
    final result = goldZakat(grams: grams, karat: _karat, pricePerGram: price);
    return AppScreen(
      title: context.l.zakatTitle,
      children: [
        Segmented(
          items: [context.l.zakatGold, context.l.zakatMoney],
          selected: _kind,
          onChanged: (v) => setState(() => _kind = v),
        ),
        if (_kind == 1) ...[
          _cash(context),
          InfoCard(color: context.tone.amberLight, child: Body(context.l.zakatNote, size: 9.6)),
          const HadithCard('zakat', size: 10.5),
          AppButton(context.l.askIfta, tone: ButtonTone.soft, onTap: () => context.push('/ask')),
        ] else ...[
          TextField(
            controller: _grams,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: context.l.weightGrams),
          ),
          Wrap(
            spacing: 4.u,
            runSpacing: 6.u,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(end: 2.u),
                child: Muted(context.l.karatLabel, size: 10),
              ),
              for (final k in const [18, 21, 24])
                Pill('$k', size: 11, selected: _karat == k, onTap: () => setState(() => _karat = k)),
            ],
          ),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: context.l.gramPrice),
          ),
          OptionTile(
            context.l.yearPassed,
            multi: true,
            selected: _yearPassed,
            onTap: () => setState(() => _yearPassed = !_yearPassed),
          ),
          AppCard(
            child: Column(
              children: [
                Muted(context.l.zakatRate, center: true),
                SizedBox(height: 3.u),
                if (!_yearPassed)
                  Body(context.l.zakatNoYear, center: true)
                else if (grams > 0 && !result.reachesNisab)
                  Body(context.l.zakatBelow, center: true)
                else ...[
                  Heading(context.l.zakatGrams(result.dueGrams.toStringAsFixed(2), _karat), size: 15, center: true),
                  if (result.dueValue != null)
                    Muted(context.l.zakatValue(result.dueValue!.toStringAsFixed(0)), size: 10, center: true),
                ],
              ],
            ),
          ),
          InfoCard(color: context.tone.amberLight, child: Body(context.l.zakatNote, size: 9.6)),
          const HadithCard('zakat', size: 10.5),
          AppButton(context.l.askIfta, tone: ButtonTone.soft, onTap: () => context.push('/ask')),
        ],
      ],
    );
  }
}

final _piggyProvider = storeQuery((s, _) => s.jsonSetting('piggy'));

/// A number that reminds, never money held by the app.
class PiggyScreen extends ConsumerWidget {
  const PiggyScreen({super.key});

  Future<void> _add(WidgetRef ref, Map<String, dynamic> piggy, int amount) => ref.read(storeProvider).setJsonSetting(
    'piggy',
    {...piggy, 'total': ((piggy['total'] as int?) ?? 0) + amount, 'days': ((piggy['days'] as int?) ?? 0) + 1},
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final piggy = ref.watch(_piggyProvider).valueOrNull ?? const <String, dynamic>{};
    final total = (piggy['total'] as int?) ?? 0;
    return AppScreen(
      title: context.l.piggyTitle,
      footer: AppButton(context.l.sendToCharity, tone: ButtonTone.soft, onTap: () => context.push('/charities')),
      children: [
        Muted(context.l.piggyIntent, size: 10, center: true),
        AnimatedValue(
          value: total.toDouble(),
          builder: (context, v) => Text(
            context.l.nPounds(v.round()),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 28.u, fontWeight: FontWeight.w700, color: context.tone.pine),
          ),
        ),
        AppButton(context.l.addPoundToday, onTap: () => _add(ref, piggy, 1)),
        Row(
          children: [
            Expanded(
              child: AppButton(context.l.nPounds(5), tone: ButtonTone.soft, onTap: () => _add(ref, piggy, 5)),
            ),
            SizedBox(width: 5.u),
            Expanded(
              child: AppButton(context.l.nPounds(10), tone: ButtonTone.soft, onTap: () => _add(ref, piggy, 10)),
            ),
          ],
        ),
        _PiggyAmount(onAdd: (amount) => _add(ref, piggy, amount)),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.noMoneyToday),
              const HadithCard('maruf', size: 11, boxed: false),
              Muted(context.l.smileHelp, center: true),
            ],
          ),
        ),
        Muted(context.l.piggyHonest, center: true),
      ],
    );
  }
}

/// Any amount typed in, for days that are not one, five or ten pounds.
class _PiggyAmount extends StatefulWidget {
  const _PiggyAmount({required this.onAdd});

  final Future<void> Function(int amount) onAdd;

  @override
  State<_PiggyAmount> createState() => _PiggyAmountState();
}

class _PiggyAmountState extends State<_PiggyAmount> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = int.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      showNote(context, context.l.piggyAmountNeeded);
      return;
    }
    _amount.clear();
    FocusScope.of(context).unfocus();
    unawaited(widget.onAdd(amount));
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        flex: 2,
        child: TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(hintText: context.l.piggyAmountHint),
        ),
      ),
      SizedBox(width: 5.u),
      Expanded(
        child: AppButton(context.l.piggyAmountAdd, tone: ButtonTone.soft, onTap: _submit),
      ),
    ],
  );
}

/// Payment always happens at the charity, outside the app.
final _bundledCharitiesProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/charities.json');
  return ((jsonDecode(raw) as Json)['bodies'] as List).cast<Json>();
});
final _donationsProvider = storeQuery((s, _) => s.eventTotal('donation', DateTime(2000)));

/// Giving happens on each body's own official site; the app never handles
/// money. Three plain steps say so, and logging a gift afterwards is optional
/// and stays on this device.
class CharitiesScreen extends ConsumerWidget {
  const CharitiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundled = ref.watch(_bundledCharitiesProvider).valueOrNull ?? const <Json>[];
    final logged = ref.watch(_donationsProvider).valueOrNull ?? 0;
    return AppScreen(
      title: context.l.charitiesTitle,
      footer: AppButton(context.l.donatedLog, icon: Ic.check, onTap: () => _log(context, ref)),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.charityHowTitle),
              for (final (i, step) in [context.l.charityStep1, context.l.charityStep2, context.l.charityStep3].indexed)
                Padding(
                  padding: EdgeInsets.only(top: 5.u),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 18.u,
                        height: 18.u,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: context.tone.sage, shape: BoxShape.circle),
                        child: Text(
                          toArabicDigits(i + 1),
                          style: TextStyle(fontSize: 9.u, fontWeight: FontWeight.w700, color: context.tone.onSage),
                        ),
                      ),
                      SizedBox(width: 6.u),
                      Expanded(child: Body(step, size: 10)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        FutureBuilder(
          future: ref.watch(_charitiesProvider.future),
          builder: (context, snap) {
            final rows = (snap.data?.isNotEmpty ?? false) ? snap.data! : bundled;
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.only(bottom: 5.u),
                    child: AppCard(
                      onTap: () => ref.read(externalServiceProvider).open(r['url'] as String),
                      child: Row(
                        children: [
                          const FeatureArt(Ic.handHeart, size: 11),
                          SizedBox(width: 7.u),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [Heading(r['name'] as String), Muted(r['category'] as String? ?? '')],
                            ),
                          ),
                          Pill(context.l.donate, selected: true),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        InfoCard(child: Body(context.l.charityRules, size: 9.8)),
        if (logged > 0) Muted(context.l.donationsLogged(toArabicDigits(logged)), center: true),
      ],
    );
  }

  Future<void> _log(BuildContext context, WidgetRef ref) async {
    final fromPiggy = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(sheet.l.donationLogTitle, size: 13),
          Muted(sheet.l.donationLogSub),
          SizedBox(height: 8.u),
          AppButton(sheet.l.donationFromPiggy, tone: ButtonTone.soft, onTap: () => Navigator.pop(sheet, true)),
          SizedBox(height: 5.u),
          AppButton(sheet.l.donationDirect, onTap: () => Navigator.pop(sheet, false)),
        ],
      ),
    );
    if (fromPiggy == null) return;
    final store = ref.read(storeProvider);
    await store.logEvent('donation');
    if (fromPiggy) {
      final piggy = await store.jsonSetting('piggy');
      await store.setJsonSetting('piggy', {...piggy, 'total': 0, 'days': 0});
    }
    if (context.mounted) showNote(context, context.l.donationLogged);
  }
}

class ReferScreen extends ConsumerWidget {
  const ReferScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppScreen(
      title: context.l.pointToGood,
      footer: AppButton(
        context.l.shareApp,
        icon: Ic.share2,
        onTap: () => ref.read(externalServiceProvider).share(context.l.shareText),
      ),
      children: [
        Heading(context.l.sendToSomeone, size: 13, center: true),
        const HadithCard('dalla', size: 12),
        Body(context.l.referWhy, size: 10.2),
        SectionLabel(context.l.referPreview),
        AppCard(child: Body(context.l.shareText, size: 10.4)),
        AppButton(
          context.l.referHadith,
          icon: Ic.share2,
          tone: ButtonTone.soft,
          onTap: () {
            final h = ref.read(contentProvider).hadith['dalla'];
            if (h == null || h.sources.isEmpty) return;
            ref
                .read(externalServiceProvider)
                .share(context.l.referHadithText(h.text, h.sources.first, context.l.shareText));
          },
        ),
        Muted(context.l.betweenYou, center: true),
      ],
    );
  }
}

/// The list never leaves this phone.
class KinScreen extends ConsumerWidget {
  const KinScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    var every = 7;
    final ok = await showAppSheet<bool>(
      context,
      (context) => StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(hintText: context.l.kinName),
            ),
            SizedBox(height: 5.u),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(hintText: context.l.kinPhone),
            ),
            SizedBox(height: 5.u),
            Segmented(
              items: [context.l.everyDay, context.l.everyWeek, context.l.everyTwoWeeks],
              selected: const {1: 0, 7: 1, 14: 2}[every]!,
              onChanged: (v) => setState(() => every = const [1, 7, 14][v]),
            ),
            SizedBox(height: 6.u),
            AppButton(context.l.save, onTap: () => Navigator.pop(context, true)),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty)
      await ref
          .read(storeProvider)
          .addKin(name.text.trim(), phone.text.trim().isEmpty ? null : phone.text.trim(), every);
    name.dispose();
    phone.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kin = ref.watch(_kinProvider).valueOrNull ?? const <DbRow>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    return AppScreen(
      title: context.l.kinTitle,
      footer: AppButton(context.l.addPerson, icon: Ic.plus, onTap: () => _add(context, ref)),
      children: [
        if (kin.isEmpty) EmptyNote(context.l.kinEmpty, icon: Ic.heartHandshake),
        for (final k in kin)
          AppCard(
            child: Row(
              children: [
                Avatar((k['name']! as String).characters.first),
                SizedBox(width: 7.u),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(k['name']! as String),
                      Muted(
                        k['last_at'] == null
                            ? context.l.kinNever
                            : context.daysAgoText((now - (k['last_at']! as int)) ~/ 86400000),
                      ),
                    ],
                  ),
                ),
                if (k['phone'] != null)
                  Pressable(
                    onTap: () => ref.read(externalServiceProvider).call(k['phone']! as String),
                    child: Padding(
                      padding: EdgeInsets.all(4.u),
                      child: Icon(Ic.phone, size: 14.u, color: context.tone.pine),
                    ),
                  ),
                Pressable(
                  onTap: () => ref.read(storeProvider).markKinCalled(k),
                  semanticLabel: context.l.kinCalled,
                  child: Padding(
                    padding: EdgeInsets.all(4.u),
                    child: Icon(Ic.check, size: 14.u, color: context.tone.amber),
                  ),
                ),
              ],
            ),
          ),
        Muted(context.l.kinPrivate, center: true),
      ],
    );
  }
}

final _kinProvider = storeQuery((s, _) => s.kin());

class SeasonsScreen extends ConsumerWidget {
  const SeasonsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seasons = ref.watch(contentProvider).seasons;
    final now = DateTime.now();
    final dated = [for (final s in seasons) (s, HijriDate.nextOccurrence(s['hm'] as int, s['hd'] as int, now))]
      ..sort((a, b) => a.$2.compareTo(b.$2));
    return AppScreen(
      title: context.l.seasonsTitle,
      children: [
        for (final (s, date) in dated)
          AppCard(
            onTap: () => context.push('/seasons/${s['key']}'),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Heading(s['title'] as String), Muted(s['sub'] as String)],
                  ),
                ),
                Muted(context.l.inDays(date.difference(DateTime.utc(now.year, now.month, now.day)).inDays)),
              ],
            ),
          ),
        Muted(context.l.datesOfficial, center: true),
      ],
    );
  }
}

class SeasonScreen extends ConsumerWidget {
  const SeasonScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(contentProvider).seasons.firstWhere((e) => e['key'] == id);
    final now = DateTime.now();
    final date = HijriDate.nextOccurrence(s['hm'] as int, s['hd'] as int, now);
    final days = date.difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return AppScreen(
      title: s['title'] as String,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(context.l.cardForFamily, tone: ButtonTone.soft, onTap: () => context.push('/cards')),
          ),
        ],
      ),
      children: [
        Center(child: Pill(context.l.seasonWhen(s['sub'] as String, days))),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.whatIsIt), Body(s['what'] as String, size: 10)],
          ),
        ),
        if (s['why'] != null) Muted(s['why'] as String, size: 10),
        if (s['hadith'] != null) HadithCard(s['hadith'] as String, size: 12),
        if (s['note'] != null) Muted(s['note'] as String, center: true),
        if (s['s'] != null) AyahCard(surah: s['s'] as int, ayah: s['a'] as int, size: 12),
        Heading(context.l.whatToDo),
        Wrap(
          spacing: 5.u,
          runSpacing: 5.u,
          children: [for (final a in (s['actions'] as List).cast<String>()) Pill(a, size: 10.5)],
        ),
      ],
    );
  }
}

/// Screen 38: the seasonal home, computed from prayer times.
class RamadanScreen extends ConsumerWidget {
  const RamadanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(minuteProvider).valueOrNull ?? DateTime.now();
    final schedule = ref.watch(scheduleProvider);
    final day = schedule.day(now);
    final hijri = HijriDate.fromGregorian(now);
    final inRamadan = hijri.month == 9;
    final iftarIn = day.maghrib.difference(now);
    return AppScreen(
      night: true,
      title: inRamadan ? context.l.ramadanDay(toArabicDigits(hijri.day)) : context.l.ramadanMode,
      children: [
        if (!inRamadan) Muted(context.l.ramadanNotYet, size: 10, center: true),
        AppCard(
          onTap: () => context.push('/ramadan/plan'),
          child: Row(
            children: [
              FeatureArt(Ic.moonStar, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Heading(context.l.ramadanPlanCard, size: 11),
                    Muted(context.l.ramadanPlanCardSub, size: 9),
                  ],
                ),
              ),
              Icon(Ic.chevronLeft, size: 13.u, color: AppColors.nightMuted),
            ],
          ),
        ),
        AppCard(
          child: Column(
            children: [
              if (iftarIn.isNegative)
                Heading(context.l.iftarPassed, size: 13)
              else ...[
                Muted(context.l.iftarIn),
                Text(
                  '${iftarIn.inHours}:${(iftarIn.inMinutes % 60).toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 32.u, fontWeight: FontWeight.w700, color: AppColors.nightInk),
                ),
              ],
              Muted(context.l.suhoorIftarShort(clock(day.fajr), clock(day.maghrib))),
            ],
          ),
        ),
        AppCard(
          onTap: () => context.push('/khatma'),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.ramadanKhatma), Muted(context.l.twoPages)],
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: AppCard(onTap: () => context.push('/qiyam'), child: Muted(context.l.qiyamShort, center: true)),
            ),
            SizedBox(width: 5.u),
            Expanded(
              child: AppCard(onTap: () => context.push('/duas'), child: Muted(context.l.duaShort, center: true)),
            ),
            SizedBox(width: 5.u),
            Expanded(
              child: AppCard(onTap: () => context.push('/piggy'), child: Muted(context.l.charityShort, center: true)),
            ),
          ],
        ),
        AppButton(context.l.afterRamadan, tone: ButtonTone.text, onTap: () => context.push('/after-ramadan')),
      ],
    );
  }
}

class AfterRamadanScreen extends ConsumerStatefulWidget {
  const AfterRamadanScreen({super.key});

  @override
  ConsumerState<AfterRamadanScreen> createState() => _AfterRamadanScreenState();
}

class _AfterRamadanScreenState extends ConsumerState<AfterRamadanScreen> {
  final Set<int> _keep = {};

  @override
  Widget build(BuildContext context) {
    final items = [
      (context.l.keepQiyam, context.l.keepQiyamSub),
      (context.l.keepKhatma, context.l.keepKhatmaSub),
      (context.l.keepCharity, context.l.keepCharitySub),
      (context.l.keepShawwal, context.l.keepShawwalSub),
    ];
    return AppScreen(
      title: context.l.afterRamadan,
      footer: AppButton(
        context.l.fixPlan,
        onTap: () async {
          await ref.read(storeProvider).setSetting('post_ramadan', _keep.join(','));
          if (context.mounted) context.go('/habit');
        },
      ),
      children: [
        Heading(context.l.ramadanOver, size: 13),
        Muted(context.l.pickToKeep, size: 10),
        for (final (i, (a, b)) in items.indexed)
          OptionTile(
            a,
            sub: b,
            multi: true,
            selected: _keep.contains(i),
            onTap: () => setState(() => _keep.contains(i) ? _keep.remove(i) : _keep.add(i)),
          ),
        const HadithCard('shawwal', size: 11),
        const HadithCard('adwam', size: 11),
      ],
    );
  }
}

/// Rendered and shared on the device; the name stays here.
class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  int _i = 0;
  final _to = TextEditingController();
  final _title = TextEditingController();
  final _line = TextEditingController();

  @override
  void dispose() {
    _to.dispose();
    _title.dispose();
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = (ref.watch(contentProvider).messages['cards'] as Json);
    final keys = [...cards.keys, context.l.cardCustom];
    // The last choice is the reader's own occasion, written by hand.
    final custom = _i == keys.length - 1;
    final card = custom
        ? [
            _title.text.trim().isEmpty ? context.l.cardCustomTitleHint : _title.text.trim(),
            _line.text.trim().isEmpty ? context.l.cardCustomLineHint : _line.text.trim(),
          ]
        : (cards[keys[_i]] as List).cast<String>();
    final source = !custom && card.length > 2 ? card[2] : null;
    final me = ref.watch(activeProfileProvider).valueOrNull?.name;
    final name = _to.text.trim();
    final text = [card[0], card[1] + (name.isEmpty ? '' : ' $name'), ?source, ?me].join('\n');
    return AppScreen(
      title: context.l.cardsTitle,
      footer: AppButton(
        context.l.sendCard,
        icon: Ic.share2,
        onTap: () => ref.read(externalServiceProvider).share(text),
      ),
      children: [
        Segmented(items: keys, selected: _i, onChanged: (v) => setState(() => _i = v)),
        ArchCard(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 18.u, horizontal: 12.u),
            child: Column(
              children: [
                Text(
                  card[0],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.naskh,
                    fontSize: 22.u,
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 6.u),
                Text(
                  card[1] + (name.isEmpty ? '' : ' $name'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.u, color: Colors.white),
                ),
                if (source != null)
                  Padding(
                    padding: EdgeInsets.only(top: 3.u),
                    child: Text(
                      source,
                      style: TextStyle(fontSize: 8.5.u, color: const Color(0xB3FFFFFF)),
                    ),
                  ),
                if (me != null)
                  Text(
                    context.l.fromName(me),
                    style: TextStyle(fontSize: 9.u, color: const Color(0xCCFFFFFF)),
                  ),
              ],
            ),
          ),
        ),
        if (custom) ...[
          TextField(
            controller: _title,
            onChanged: (_) => setState(() {}),
            maxLength: 30,
            decoration: InputDecoration(hintText: context.l.cardCustomTitleHint, counterText: ''),
          ),
          TextField(
            controller: _line,
            onChanged: (_) => setState(() {}),
            maxLength: 120,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(hintText: context.l.cardCustomLineHint, counterText: ''),
          ),
        ],
        TextField(
          controller: _to,
          onChanged: (_) => setState(() {}),
          maxLength: 24,
          decoration: InputDecoration(hintText: context.l.cardTo, counterText: ''),
        ),
      ],
    );
  }
}
