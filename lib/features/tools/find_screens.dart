import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/routes.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/library_content.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// One search box for the whole app: features, surahs, names and topics.
class AppSearchScreen extends ConsumerStatefulWidget {
  const AppSearchScreen({super.key});

  @override
  ConsumerState<AppSearchScreen> createState() => _AppSearchScreenState();
}

class _AppSearchScreenState extends ConsumerState<AppSearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final content = ref.watch(contentProvider);
    final guide = ref.watch(guideProvider).valueOrNull;
    final library = ref.watch(libraryProvider).valueOrNull;
    final q = skeleton(_query);
    final features = guide?.search(_query) ?? const [];
    final surahs = q.length < 2
        ? const <SurahInfo>[]
        : content.quran.surahs.where((s) => skeleton(s.name).contains(q)).take(5);
    final names = [
      if (q.length >= 2)
        for (final (i, n) in content.names.indexed)
          if (skeleton(n['name'] as String).contains(q)) (i, n),
    ].take(5);
    final topics = q.length < 2
        ? const <VerseTopic>[]
        : (library?.match(_query) ?? const <VerseTopic>[]).take(4).toList();
    final empty = features.isEmpty && surahs.isEmpty && names.isEmpty && topics.isEmpty;
    return AppScreen(
      title: context.l.searchAll,
      children: [
        TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: context.l.searchAllHint,
            prefixIcon: Icon(Ic.search, size: 13.u),
          ),
        ),
        if (q.length < 2) ...[
          Muted(context.l.searchAllIntro, size: 10),
          AppCard(
            onTap: () => context.push('/rafiq'),
            child: Row(
              children: [
                FeatureArt(Ic.messageCircle, size: 12),
                SizedBox(width: 6.u),
                Expanded(child: Body(context.l.askRafiqWhere, size: 10.2)),
              ],
            ),
          ),
        ],
        if (features.isNotEmpty) SectionLabel(context.l.searchFeatures),
        for (final f in features)
          AppCard(
            onTap: () => openRoute(context, f.route),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Heading(f.title, size: 10.5), Muted(f.about, size: 9.2), Muted(f.where, size: 8.4)],
            ),
          ),
        if (surahs.isNotEmpty) SectionLabel(context.l.searchSurahs),
        for (final s in surahs)
          AppCard(
            onTap: () => context.push('/mushaf?surah=${s.number}'),
            child: Row(
              children: [
                Expanded(child: Heading(context.l.surahNamed(s.name), size: 10.5)),
                Muted(context.l.ayatCount(toArabicDigits(s.count)), size: 9),
              ],
            ),
          ),
        if (names.isNotEmpty) SectionLabel(context.l.namesTitle),
        for (final (i, n) in names)
          AppCard(
            onTap: () => context.push('/names/$i'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Heading(n['name'] as String, size: 10.5), Muted(n['meaning'] as String, size: 9.2)],
            ),
          ),
        if (topics.isNotEmpty) SectionLabel(context.l.verseForYou),
        for (final t in topics)
          AppCard(onTap: () => context.push('/verse/${t.key}'), child: Heading(t.title, size: 10.5)),
        if (q.length >= 2 && empty) EmptyNote(context.l.verseNoMatch, icon: Ic.search),
      ],
    );
  }
}

/// Listens to a recitation and names the verse.
class IdentifyScreen extends ConsumerStatefulWidget {
  const IdentifyScreen({super.key});

  @override
  ConsumerState<IdentifyScreen> createState() => _IdentifyScreenState();
}

class _IdentifyScreenState extends ConsumerState<IdentifyScreen> {
  bool _listening = false;
  bool _unavailable = false;
  String _heard = '';
  List<QuranSearchHit> _hits = const [];

  @override
  void dispose() {
    if (_listening) unawaited(ref.read(speechServiceProvider).stop());
    super.dispose();
  }

  Future<void> _toggle() async {
    final speech = ref.read(speechServiceProvider);
    if (_listening) {
      await speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!await speech.available()) {
      if (mounted) setState(() => _unavailable = true);
      return;
    }
    setState(() {
      _listening = true;
      _heard = '';
      _hits = const [];
    });
    await speech.listen(
      maxDuration: const Duration(seconds: 20),
      onResult: (words, done) {
        if (!mounted) return;
        final hits = ref.read(contentProvider).quran.identify(words);
        setState(() {
          _heard = words;
          if (hits.isNotEmpty || done) _hits = hits;
          if (done) _listening = false;
        });
        if (done && words.isEmpty) noteSpeechMiss(context, ref.read(speechServiceProvider).lastMiss);
        if (done && words.isNotEmpty)
          unawaited(ref.read(storeProvider).logEvent('identify', ref: hits.firstOrNull?.position.id));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.identifyTitle,
      children: [
        Muted(context.l.identifyIntro, size: 10),
        Center(
          child: Pressable(
            onTap: _toggle,
            semanticLabel: context.l.micLabel,
            child: AnimatedContainer(
              duration: Motion.medium,
              width: 74.u,
              height: 74.u,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _listening ? context.tone.amber : context.tone.pine,
                boxShadow: [
                  if (_listening) BoxShadow(color: context.tone.amber.withValues(alpha: .35), blurRadius: 18.u),
                ],
              ),
              child: Icon(_listening ? Ic.square : Ic.mic, size: 26.u, color: Colors.white),
            ),
          ),
        ),
        Center(child: Muted(_listening ? context.l.identifyListening : context.l.identifyTap, size: 10)),
        if (_unavailable) InfoCard(color: context.tone.amberLight, child: Body(context.l.identifyMicOff, size: 10)),
        if (_heard.isNotEmpty && _hits.isEmpty && !_listening) EmptyNote(context.l.identifyNone, icon: Ic.search),
        for (final (i, h) in _hits.indexed)
          Reveal(
            index: i,
            child: AppCard(
              onTap: () => context.push('/mushaf?surah=${h.position.surah}&ayah=${h.position.ayah}&visit=1'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (i == 0) Muted(context.l.identifyBest, size: 9),
                  QuranText(h.text, size: i == 0 ? 13 : 11),
                  RefLine(context.ayahLabel(h.position.surah, h.position.ayah)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A passage of one surah: verses [from] to [to].
typedef VerseSpan = ({int surah, int from, int to});

class Mutashabihat {
  const Mutashabihat(this.groups, this.stories);

  /// Passages that a memoriser mixes up with one another.
  final List<List<VerseSpan>> groups;

  /// Stories the Quran tells in more than one place.
  final List<({String title, List<VerseSpan> refs})> stories;

  static VerseSpan _span(List<dynamic> v) => (surah: v[0] as int, from: v[1] as int, to: v[2] as int);

  factory Mutashabihat.fromJson(Map<String, dynamic> j) => Mutashabihat(
    [
      for (final g in j['groups'] as List) [for (final v in g as List) _span(v as List)],
    ],
    [
      for (final st in (j['stories'] as List).cast<Map<String, dynamic>>())
        (title: st['title'] as String, refs: [for (final v in st['refs'] as List) _span(v as List)]),
    ],
  );
}

final mutashabihatProvider = FutureProvider<Mutashabihat>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/mutashabihat.json');
  return Mutashabihat.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});

/// Every near-repeat that touches one surah, verse by verse, with the words
/// that differ picked out, and the stories the surah shares with others.
class SimilarScreen extends ConsumerStatefulWidget {
  const SimilarScreen({this.surah, this.ayah, super.key});

  final int? surah;
  final int? ayah;

  @override
  ConsumerState<SimilarScreen> createState() => _SimilarScreenState();
}

class _SimilarScreenState extends ConsumerState<SimilarScreen> {
  int? _surah;

  Future<void> _pick() async {
    final quran = ref.read(contentProvider).quran;
    final chosen = await showAppSheet<int>(
      context,
      (context) => ListView(
        shrinkWrap: true,
        children: [
          for (var n = 1; n <= 114; n++)
            Padding(
              padding: EdgeInsets.only(bottom: 4.u),
              child: OptionTile(
                quran.surah(n).name,
                sub: context.l.ayahCount(quran.surah(n).count),
                trailing: const SizedBox.shrink(),
                onTap: () => Navigator.pop(context, n),
              ),
            ),
        ],
      ),
    );
    if (chosen != null) setState(() => _surah = chosen);
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final position = ref.watch(readPositionProvider).valueOrNull;
    final data = ref.watch(mutashabihatProvider).valueOrNull;
    final surah = _surah ?? widget.surah ?? position?['surah'] as int? ?? 2;
    final focus = _surah == null ? widget.ayah : null;
    bool inSurah(VerseSpan v) => v.surah == surah;
    final groups = [
      for (final g in data?.groups ?? const <List<VerseSpan>>[])
        if (g.any(inSurah)) g,
    ]..sort((x, y) => x.firstWhere(inSurah).from.compareTo(y.firstWhere(inSurah).from));
    if (focus != null) {
      groups.sort((x, y) {
        bool has(List<VerseSpan> g) => g.any((v) => inSurah(v) && v.from <= focus && focus <= v.to);
        return (has(y) ? 1 : 0) - (has(x) ? 1 : 0);
      });
    }
    final stories = [
      for (final st in data?.stories ?? const <({String title, List<VerseSpan> refs})>[])
        if (st.refs.any(inSurah)) st,
    ];
    String text(VerseSpan v) => quran.span(v.surah, v.from, v.to);
    String label(VerseSpan v) => context.ayahLabel(v.surah, v.from, v.to);
    return AppScreen(
      title: context.l.similarTitle,
      children: [
        Muted(context.l.similarIntro, size: 10),
        Pressable(
          onTap: _pick,
          child: AppCard(
            child: Row(
              children: [
                const FeatureArt(Ic.bookOpen, size: 11),
                SizedBox(width: 7.u),
                Expanded(child: Heading(context.l.surahNamed(quran.surah(surah).name), size: 11.5)),
                Muted(context.l.similarChange, size: 9.5),
              ],
            ),
          ),
        ),
        if (data == null)
          const VerseLoader()
        else if (groups.isEmpty)
          EmptyNote(context.l.similarNoneInSurah, icon: Ic.circleCheck)
        else
          Muted(context.l.similarCount(toArabicDigits(groups.length)), size: 9.5, center: true),
        for (final g in groups)
          Builder(
            builder: (context) {
              final here = g.firstWhere(inSurah);
              final base = text(here);
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Pressable(
                      onTap: () => context.push('/mushaf?surah=${here.surah}&ayah=${here.from}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [QuranText(base, size: 11.5), RefLine(label(here))],
                      ),
                    ),
                    for (final other in g.where((v) => v != here))
                      Pressable(
                        onTap: () => context.push('/mushaf?surah=${other.surah}&ayah=${other.from}'),
                        child: Container(
                          margin: EdgeInsets.only(top: 6.u),
                          padding: EdgeInsets.only(top: 6.u),
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: context.tone.line)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Diff(text(other), quran.sharedWordsOf(base, text(other))),
                              RefLine(label(other)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        if (groups.isNotEmpty) Muted(context.l.similarLegend, size: 9, center: true),
        if (stories.isNotEmpty) SectionLabel(context.l.similarStories),
        for (final st in stories)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(st.title, size: 11),
                SizedBox(height: 4.u),
                Wrap(
                  spacing: 4.u,
                  runSpacing: 4.u,
                  children: [
                    for (final r in st.refs)
                      Pill(
                        label(r),
                        selected: inSurah(r),
                        onTap: () => context.push('/mushaf?surah=${r.surah}&ayah=${r.from}'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (data != null) Muted(context.l.similarSource, size: 8.5, center: true),
      ],
    );
  }
}

class _Diff extends StatelessWidget {
  const _Diff(this.text, this.shared);

  final String text;
  final List<bool> shared;

  @override
  Widget build(BuildContext context) {
    final words = text.split(' ');
    if (words.length != shared.length) return QuranText(text, size: 11.5);
    final base = TextStyle(fontFamily: AppFonts.quran, fontSize: 11.5.u, height: 2.05, color: context.tone.pineText);
    return Text.rich(
      TextSpan(
        children: [
          for (var i = 0; i < words.length; i++)
            TextSpan(
              text: '${words[i]} ',
              style: shared[i]
                  ? base
                  : base.copyWith(color: context.tone.clay, backgroundColor: context.tone.clayLight),
            ),
        ],
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
    );
  }
}

/// The verses read before sleep, played back to back with a stop timer.
class SleepScreen extends ConsumerStatefulWidget {
  const SleepScreen({super.key});

  @override
  ConsumerState<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends ConsumerState<SleepScreen> {
  int _minutes = 20;

  static const _passages = [(2, 255, 255), (2, 285, 286), (112, 1, 4), (113, 1, 5), (114, 1, 6)];

  Future<void> _start() async {
    final audio = ref.read(audioServiceProvider);
    await ref.read(quranAudioProvider).playPassages(context, _passages);
    audio.sleepAfter(Duration(minutes: _minutes));
    await ref.read(storeProvider).logEvent('sleep_mode');
    if (mounted) context.push('/player');
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    return AppScreen(
      title: context.l.sleepTitle,
      night: true,
      children: [
        SkyBackdrop(
          image: Sky.night,
          radius: 18,
          drift: true,
          child: Padding(
            padding: EdgeInsets.fromLTRB(14.u, 64.u, 14.u, 12.u),
            child: Text(context.l.sleepIntro, style: onSky(10.5, alpha: 0.95)),
          ),
        ),
        for (final (s, a, b) in _passages)
          AppCard(
            child: Row(
              children: [
                FeatureArt(Ic.moonStar, size: 12),
                SizedBox(width: 6.u),
                Expanded(child: Heading(context.ayahLabel(s, a, b == a ? null : b), size: 10.5)),
                Muted(quran.surah(s).name, size: 9),
              ],
            ),
          ),
        const HadithCard('muawwidh', size: 10.5),
        AppButton(context.l.nightSunnahsOpen, tone: ButtonTone.soft, onTap: () => context.push('/night-message')),
        SectionLabel(context.l.sleepStopAfter),
        Wrap(
          spacing: 4.u,
          runSpacing: 5.u,
          children: [
            for (final m in const [10, 20, 30, 45])
              Pill(context.l.nMinutes(m), selected: _minutes == m, onTap: () => setState(() => _minutes = m)),
          ],
        ),
        AppButton(context.l.sleepStart, icon: Ic.play, onTap: _start),
        AppButton(context.l.adhkarSleep, tone: ButtonTone.soft, onTap: () => context.push('/adhkar/sleep/run')),
        AppButton(context.l.surahMulk, tone: ButtonTone.text, onTap: () => context.push('/mushaf?surah=67&visit=1')),
      ],
    );
  }
}
