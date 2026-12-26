import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/content/share_texts.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/learn/day_facts.dart';
import 'package:rakatain/features/flow/flow_screen.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// Screen 14.
class QuranIndexScreen extends ConsumerStatefulWidget {
  const QuranIndexScreen({super.key});

  @override
  ConsumerState<QuranIndexScreen> createState() => _QuranIndexScreenState();
}

class _QuranIndexScreenState extends ConsumerState<QuranIndexScreen> {
  int _tab = 0;
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final position = ref.watch(readPositionProvider).valueOrNull;
    return AppScreen(
      back: false,
      title: context.l.tabQuran,
      trailing: BarIcon(Ic.bookmark, label: context.l.savedTitle, onTap: () => context.push('/saved')),
      leading: BarIcon(
        Ic.flag,
        label: context.l.khatmaTitle,
        onTap: () => context.openWithIntro(ref, 'khatma', '/khatma'),
      ),
      children: [
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: context.l.searchQuran,
            prefixIcon: Icon(Ic.search, size: 13.u),
          ),
        ),
        if (_query.trim().isNotEmpty)
          ..._results(quran)
        else ...[
          Segmented(
            items: [context.l.tabSurahs, context.l.tabJuz, context.l.tabHifz, context.l.tabCollections],
            selected: _tab,
            onChanged: (v) {
              if (v == 2) {
                context.openWithIntro(ref, 'hifz', '/hifz/summary');
              } else if (v == 3) {
                context.push('/collections');
              } else {
                setState(() => _tab = v);
              }
            },
          ),
          if (_tab == 0) const DayFactCard(DayFactKind.surahs),
          if (position != null)
            AppCard(
              onTap: () => context.push('/mushaf?page=${position['page']}'),
              child: Row(
                children: [
                  FeatureArt(Ic.bookOpenCheck, size: 12),
                  SizedBox(width: 7.u),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Heading(context.l.continueReading),
                        Muted(
                          context.l.surahPage(
                            quran.surah(position['surah']! as int).name,
                            toArabicDigits(position['page']!),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (_tab == 0)
            for (final s in quran.surahs) _SurahRow(s)
          else
            for (var j = 1; j <= 30; j++)
              AppCard(
                onTap: () {
                  final start = quran.juzStart(j);
                  context.push('/mushaf?page=${quran.pageOf(start.surah, start.ayah)}');
                },
                child: Row(
                  children: [
                    _NumberBadge(j),
                    SizedBox(width: 8.u),
                    Expanded(child: Heading(context.l.juzN(j))),
                    Muted(quran.surah(quran.juzStart(j).surah).name),
                  ],
                ),
              ),
        ],
      ],
    );
  }

  List<Widget> _results(QuranData quran) {
    // A surah's name or number is what is meant first in the surah list;
    // verses that contain the letters come after it.
    final aliases = {
      for (final MapEntry(:key, :value)
          in ((ref.read(contentProvider).rafiqLexicon['surahAliases'] as Map?) ?? const {}).entries)
        key as String: value as int,
    };
    final surahs = quran.surahsNamed(_query, aliases: aliases);
    final hits = quran.search(_query);
    if (hits.isEmpty && surahs.isEmpty) {
      return _query.trim().length < 2 ? const [] : [EmptyNote(context.l.searchEmpty, icon: Ic.search)];
    }
    return [
      for (final s in surahs) _SurahRow(s),
      if (hits.isNotEmpty) Muted(context.l.searchCount(hits.length)),
      for (final h in hits)
        AppCard(
          onTap: () => context.push('/mushaf?surah=${h.position.surah}&ayah=${h.position.ayah}&visit=1'),
          child: Column(
            children: [QuranText(h.text, size: 11), RefLine(context.ayahLabel(h.position.surah, h.position.ayah))],
          ),
        ),
    ];
  }
}

class _NumberBadge extends StatelessWidget {
  const _NumberBadge(this.n);
  final int n;

  @override
  Widget build(BuildContext context) => Container(
    width: 22.u,
    height: 22.u,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: context.tone.sand, shape: BoxShape.circle),
    child: Text(
      '$n',
      style: TextStyle(fontSize: 9.u, fontWeight: FontWeight.w600, color: context.tone.sandText),
    ),
  );
}

class _SurahRow extends StatelessWidget {
  const _SurahRow(this.surah);
  final SurahInfo surah;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: () => context.push('/mushaf?surah=${surah.number}'),
    child: Row(
      children: [
        _NumberBadge(surah.number),
        SizedBox(width: 8.u),
        Expanded(child: Heading(surah.name)),
        Muted(context.ayahs(surah.count)),
        SizedBox(width: 6.u),
        Pressable(
          onTap: () => context.push('/surah-story/${surah.number}'),
          semanticLabel: context.l.surahStoryTitle,
          child: Icon(Ic.info, size: 13.u, color: context.tone.muted),
        ),
      ],
    ),
  );
}

class CollectionsScreen extends ConsumerWidget {
  const CollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(contentProvider).collections;
    return AppScreen(
      title: context.l.tabCollections,
      children: [
        Muted(context.l.collectionsIntro, size: 10),
        TileGrid(
          spacing: 6,
          children: [
            for (final c in list)
              AppCard(
                onTap: () => context.push('/collections/${c['key']}'),
                padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 16.u),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [Heading(c['title'] as String, center: true)],
                ),
              ),
          ],
        ),
        Muted(context.l.collectionsNote, center: true),
      ],
    );
  }
}

class CollectionScreen extends ConsumerWidget {
  const CollectionScreen({required this.id, super.key});

  final String id;

  /// Every item of the collection, one after another.
  Future<void> _playAll(BuildContext context, WidgetRef ref, List<Json> items) async {
    final quran = ref.read(contentProvider).quran;
    final passages = [
      for (final item in items)
        if ((item['range'] as List?)?.cast<int>() case final range?)
          (item['surah'] as int, range[0], range[1])
        else
          (item['surah'] as int, 1, quran.surah(item['surah'] as int).count),
    ];
    await ref.read(quranAudioProvider).playPassages(context, passages);
    if (context.mounted) context.push('/player');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(contentProvider).collections.firstWhere((e) => e['key'] == id);
    final items = (c['items'] as List).cast<Json>();
    final reciter = ref.watch(reciterProvider).valueOrNull;
    return AppScreen(
      title: c['title'] as String,
      footer: AppButton(context.l.playAll, icon: Ic.play, onTap: () => _playAll(context, ref, items)),
      children: [
        Center(child: Pill(c['why'] as String)),
        for (final item in items)
          AppCard(
            onTap: () {
              final range = (item['range'] as List?)?.cast<int>();
              context.push('/mushaf?surah=${item['surah']}${range == null ? '' : '&ayah=${range[0]}'}&visit=1');
            },
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(item['title'] as String),
                      Muted(
                        (item['src'] as List).isEmpty
                            ? item['count'] as String
                            : context.l.countCited(
                                item['count'] as String,
                                context.citation((item['src'] as List).cast<String>()),
                              ),
                      ),
                    ],
                  ),
                ),
                Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
              ],
            ),
          ),
        AppCard(
          onTap: () => context.push('/reciters'),
          child: Row(
            children: [
              Expanded(child: Muted(context.l.reciterLabel, size: 10)),
              Heading(reciter == null ? '' : reciterName(context, reciter.id), size: 10),
              Icon(Ic.chevronDown, size: 12.u, color: context.tone.muted),
            ],
          ),
        ),
      ],
    );
  }
}

/// Facts are computed from the mushaf; sabab al-nuzul stays out until
/// a reviewed, sourced entry exists, and the screen says so plainly.
/// Facts about each surah. Everything countable (order, sajdas, refrains,
/// opening letters, prophets named) was computed from the mushaf itself; the
/// theme lines, virtues and occasions are cited.
final surahFactsProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/surah_facts.json');
  return (jsonDecode(raw) as List).cast<Json>();
});

class SurahStoryScreen extends ConsumerWidget {
  const SurahStoryScreen({required this.surah, super.key});

  final int surah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(contentProvider).quran.surah(surah);
    final tafsir = ref.watch(tafsirProvider(surah)).valueOrNull;
    final facts = ref.watch(surahFactsProvider).valueOrNull?[surah - 1];
    if (facts == null) return const LoadingScreen();
    final firstMeaning = tafsir == null ? null : (tafsir[1] ?? tafsir[2]);
    final refrain = facts['refrain'] as Json?;
    final sajda = (facts['sajda'] as List?)?.cast<int>();
    final prophets = (facts['prophets'] as List?)?.cast<String>();
    final names = (facts['names'] as List?)?.cast<String>();
    final virtues = (facts['virtues'] as List?)?.cast<String>() ?? const [];
    final occasion = facts['occasion'] as Json?;
    final notices = <Widget>[
      if (surah == 9) Body(context.l.surahNoBismillah, size: 10),
      if (facts['letters'] == true) Body(context.l.surahLetters, size: 10),
      if (sajda != null) Body(context.l.surahSajda(sajda.map(toArabicDigits).join(' و ')), size: 10),
      if (prophets != null) Body(context.l.surahProphets(prophets.join('، ')), size: 10),
      if (names != null) Body(context.l.surahOtherNames(names.join('، ')), size: 10),
    ];
    return AppScreen(
      title: context.l.surahStoryTitle,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              context.l.listen,
              icon: Ic.volume2,
              tone: ButtonTone.soft,
              onTap: () async {
                await ref.read(quranAudioProvider).playRange(context, surah, 1, info.count);
                if (context.mounted) context.push('/player');
              },
            ),
          ),
          SizedBox(width: 5.u),
          Expanded(child: AppButton(context.l.memorizeIt, onTap: () => context.push('/hifz/ayah?surah=$surah&ayah=1'))),
        ],
      ),
      children: [
        Heading(context.l.surahNamed(info.name), size: 16, center: true),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 5.u,
          runSpacing: 4.u,
          children: [
            Pill(context.l.revelationCount(info.revelation, toArabicDigits(info.count))),
            Pill(context.l.revelationOrder(toArabicDigits(facts['order'] as int))),
          ],
        ),
        Muted(context.l.revelationOrderNote, size: 8.8, center: true),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(context.l.surahAbout),
              SizedBox(height: 3.u),
              Body(facts['theme'] as String, size: 10.5),
            ],
          ),
        ),
        if (facts['touch'] case final Json touch) _SurahTouch(surah: surah, count: info.count, touch: touch),
        if (firstMeaning != null)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Heading(context.l.startsWith), Body(firstMeaning, size: 10), Muted(context.l.tafsirMuyassar)],
            ),
          ),
        if (notices.isNotEmpty || refrain != null)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.surahNotice),
                for (final n in notices)
                  Padding(
                    padding: EdgeInsets.only(top: 4.u),
                    child: n,
                  ),
                if (refrain != null) ...[
                  SizedBox(height: 5.u),
                  Body(context.l.surahRefrain(toArabicDigits(refrain['times'] as int)), size: 10),
                  SizedBox(height: 3.u),
                  AyahCard(surah: surah, ayah: refrain['a'] as int, size: 12),
                ],
              ],
            ),
          ),
        if (virtues.isNotEmpty) ...[
          SectionLabel(context.l.surahVirtue),
          for (final id in virtues) HadithCard(id, size: 11),
        ],
        if (occasion != null)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(context.l.surahOccasion),
                SizedBox(height: 3.u),
                Body(occasion['text'] as String, size: 10),
                Muted((occasion['src'] as List).cast<String>().join('، '), size: 9),
              ],
            ),
          ),
        AyahCard(surah: surah, ayah: 1, mark: true),
      ],
    );
  }
}

/// A gentle reflection on how the surah opens and how it closes (or a verse
/// at its heart), with both passages from the mushaf beside it.
class _SurahTouch extends ConsumerWidget {
  const _SurahTouch({required this.surah, required this.count, required this.touch});

  final int surah;
  final int count;
  final Json touch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = (touch['open'] as List).cast<int>();
    final close = (touch['close'] as List).cast<int>();
    final ends = close[1] == count;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.surahTouchTitle),
          SizedBox(height: 4.u),
          Body(touch['text'] as String, size: 10.5),
          SizedBox(height: 8.u),
          Muted(context.l.surahOpensWith, size: 9),
          SizedBox(height: 3.u),
          AyahCard(surah: surah, ayah: open[0], to: open[1] == open[0] ? null : open[1], size: 12),
          if (close[0] > open[1]) ...[
            SizedBox(height: 6.u),
            Muted(ends ? context.l.surahClosesWith : context.l.surahHeartOf, size: 9),
            SizedBox(height: 3.u),
            AyahCard(surah: surah, ayah: close[0], to: close[1] == close[0] ? null : close[1], size: 12),
          ],
          SizedBox(height: 4.u),
          Muted(context.l.surahTouchNote, size: 8.5),
          SizedBox(height: 6.u),
          AppButton(
            context.l.shareSurahTouch,
            icon: Ic.share2,
            tone: ButtonTone.soft,
            onTap: () => ref
                .read(externalServiceProvider)
                .share(surahTouchShare(context.l, ref.read(contentProvider).quran, surah, touch)),
          ),
        ],
      ),
    );
  }
}

/// The reading course: every letter by shape family, how a letter changes in a
/// word, the hamza, each mark, the long vowels and the marks of the mushaf,
/// each lesson ending on a verse where it can be seen.
final _learnReadProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/learn_read.json');
  return ((jsonDecode(raw) as Map<String, dynamic>)['lessons'] as List).cast<Json>();
});

class LearnToReadScreen extends ConsumerStatefulWidget {
  const LearnToReadScreen({super.key});

  @override
  ConsumerState<LearnToReadScreen> createState() => _LearnToReadScreenState();
}

class _LearnToReadScreenState extends ConsumerState<LearnToReadScreen> {
  int _lesson = 0;

  @override
  void initState() {
    super.initState();
    ref.read(storeProvider).setting('read_lesson').then((v) {
      final saved = int.tryParse(v ?? '');
      if (saved != null && mounted) setState(() => _lesson = saved);
    });
  }

  Future<void> _go(int lesson) async {
    setState(() => _lesson = lesson);
    await ref.read(storeProvider).setSetting('read_lesson', '$lesson');
  }

  @override
  Widget build(BuildContext context) {
    final lessons = ref.watch(_learnReadProvider).valueOrNull;
    if (lessons == null || lessons.isEmpty) return const LoadingScreen();
    final at = _lesson.clamp(0, lessons.length - 1);
    final lesson = lessons[at];
    final cells = (lesson['cells'] as List).cast<String>();
    final words = (lesson['words'] as List? ?? const []).cast<String>();
    return AppScreen(
      title: context.l.learnReadTitle,
      footer: Row(
        children: [
          if (at > 0) ...[
            Expanded(
              child: AppButton(context.l.previousLesson, tone: ButtonTone.soft, onTap: () => _go(at - 1)),
            ),
            SizedBox(width: 6.u),
          ],
          Expanded(
            flex: 2,
            child: AppButton(
              at < lessons.length - 1 ? context.l.nextLesson : context.l.finish,
              onTap: () {
                if (at < lessons.length - 1) {
                  _go(at + 1);
                } else {
                  context.pop();
                }
              },
            ),
          ),
        ],
      ),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Pill(context.l.lessonOf(at + 1, lessons.length))),
            SizedBox(width: 6.u),
            Flexible(child: Muted(context.l.readForAll, size: 9)),
          ],
        ),
        ProgressBar((at + 1) / lessons.length),
        Heading(lesson['title'] as String, size: 13),
        Body(lesson['intro'] as String, size: 10.5),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6.u,
          crossAxisSpacing: 6.u,
          childAspectRatio: 1.6,
          children: [
            for (final cell in cells)
              AppCard(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: QuranText(cell, size: 26, color: context.tone.pine),
                  ),
                ),
              ),
          ],
        ),
        if (words.isNotEmpty) ...[
          Heading(context.l.learnReadWords),
          Wrap(
            spacing: 6.u,
            runSpacing: 6.u,
            alignment: WrapAlignment.center,
            children: [
              for (final w in words)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10.u, vertical: 4.u),
                  decoration: BoxDecoration(
                    color: surfaceOf(context),
                    borderRadius: BorderRadius.circular(10.u),
                    border: Border.all(color: context.tone.line),
                  ),
                  child: QuranText(w, size: 16),
                ),
            ],
          ),
        ],
        Heading(context.l.nowInMushaf),
        AyahCard(surah: lesson['s'] as int, ayah: lesson['a'] as int, size: 14),
        Muted(context.l.seeLetter, center: true),
      ],
    );
  }
}
