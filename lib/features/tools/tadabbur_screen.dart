import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// One mushaf page of "Tadabbur wa Amal": reflections with their classical
/// sources, lessons, things to act on today, and word meanings.
class TadabburPage {
  TadabburPage.fromJson(Map<String, dynamic> j)
    : from = (j['from'] as List).cast<int>(),
      to = (j['to'] as List).cast<int>(),
      pauses = _list(j['pauses']),
      lessons = _list(j['lessons']),
      actions = _list(j['actions']),
      words = _list(j['words']);

  static List<String> _list(Object? v) => (v as List? ?? const []).cast<String>();

  final List<int> from;
  final List<int> to;
  final List<String> pauses;
  final List<String> lessons;
  final List<String> actions;
  final List<String> words;

  /// The verses of the page, split where a surah ends.
  List<(int, int, int)> spans(int Function(int surah) count) => [
    for (var s = from[0]; s <= to[0]; s++) (s, s == from[0] ? from[1] : 1, s == to[0] ? to[1] : count(s)),
  ];
}

const tadabburPages = 604;

final tadabburPageProvider = FutureProvider.family<TadabburPage, int>((ref, page) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/tadabbur/$page.json', cache: false);
  return TadabburPage.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});

/// Where the reader is: the next page to reflect on, and whether today's is done.
final tadabburStateProvider = storeQuery((s, _) async {
  final next = int.tryParse(await s.setting('tadabbur_page') ?? '') ?? 1;
  final day = await s.setting('tadabbur_day');
  return (next: next.clamp(1, tadabburPages + 1), doneToday: day == dateKey(s.now));
});

/// A page a day, in mushaf order. Marking it read moves the plan forward.
class TadabburScreen extends ConsumerStatefulWidget {
  const TadabburScreen({super.key});

  @override
  ConsumerState<TadabburScreen> createState() => _TadabburScreenState();
}

class _TadabburScreenState extends ConsumerState<TadabburScreen> {
  /// Set when the reader asks for more than today's page.
  bool _more = false;
  final Set<int> _openTafsir = {};

  Future<void> _done(int page) async {
    final store = ref.read(storeProvider);
    await store.setSetting('tadabbur_page', '${page + 1}');
    await store.setSetting('tadabbur_day', dateKey(store.now));
    await store.logEvent('tadabbur', ref: '$page');
    if (!mounted) return;
    setState(() => _more = false);
    showNote(context, context.l.tadabburDoneNote);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tadabburStateProvider).valueOrNull;
    if (state == null) return const LoadingScreen();
    final finished = state.next > tadabburPages;
    final page = finished
        ? tadabburPages
        : (state.doneToday && !_more ? state.next - 1 : state.next).clamp(1, tadabburPages);
    final showingDone = state.doneToday && !_more || finished;
    final data = ref.watch(tadabburPageProvider(page)).valueOrNull;
    final quran = ref.watch(contentProvider).quran;
    return AppScreen(
      title: context.l.tadabburTitle,
      footer: showingDone
          ? (finished
                ? AppButton(
                    context.l.tadabburRestart,
                    tone: ButtonTone.soft,
                    onTap: () => ref.read(storeProvider).setSetting('tadabbur_page', '1'),
                  )
                : AppButton(context.l.tadabburMore, tone: ButtonTone.soft, onTap: () => setState(() => _more = true)))
          : AppButton(context.l.tadabburMarkDone, icon: Ic.check, onTap: () => _done(page)),
      children: [
        Muted(context.l.tadabburIntro, size: 10),
        ProgressBar((showingDone ? page : page - 1) / tadabburPages, height: 4),
        Muted(context.l.tadabburProgress(toArabicDigits(page), toArabicDigits(tadabburPages)), size: 9, center: true),
        if (showingDone)
          InfoCard(child: Body(finished ? context.l.tadabburFinished : context.l.tadabburDoneToday, size: 10)),
        if (data == null)
          const VerseLoader()
        else ...[
          for (final (s, a, b) in data.spans((n) => quran.surah(n).count))
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Heading(context.l.surahNamed(quran.surah(s).name), size: 11)),
                      Pressable(
                        onTap: () => context.push('/surah-story/$s'),
                        child: Muted(context.l.tadabburAboutSurah, size: 9.5),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.u),
                  QuranText(quran.range(s, a, b), size: 12),
                  RefLine(context.ayahLabel(s, a, b)),
                  SizedBox(height: 4.u),
                  _TafsirToggle(
                    surah: s,
                    from: a,
                    to: b,
                    open: _openTafsir.contains(s),
                    onToggle: () =>
                        setState(() => _openTafsir.contains(s) ? _openTafsir.remove(s) : _openTafsir.add(s)),
                  ),
                ],
              ),
            ),
          _Section(context.l.tadabburPauses, data.pauses, questions: true),
          _Section(context.l.tadabburLessons, data.lessons),
          _Section(context.l.tadabburActions, data.actions),
          _Section(context.l.tadabburWords, data.words, compact: true),
          AppButton(
            context.l.tadabburWrite,
            icon: Ic.stickyNote,
            tone: ButtonTone.outline,
            onTap: () => context.push('/journal/${data.from[0]}/${data.from[1]}'),
          ),
          Muted(context.l.tadabburSource, size: 8.5, center: true),
        ],
      ],
    );
  }
}

class _TafsirToggle extends ConsumerWidget {
  const _TafsirToggle({
    required this.surah,
    required this.from,
    required this.to,
    required this.open,
    required this.onToggle,
  });

  final int surah, from, to;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tafsir = open ? ref.watch(tafsirProvider(surah)).valueOrNull : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: onToggle,
          child: Row(
            children: [
              Icon(open ? Ic.chevronDown : Ic.chevronLeft, size: 12.u, color: context.tone.pine),
              SizedBox(width: 4.u),
              Heading(context.l.tafsirMuyassar, size: 10),
            ],
          ),
        ),
        if (open && tafsir != null)
          for (var a = from; a <= to; a++)
            if (tafsir[a] != null)
              Padding(
                padding: EdgeInsets.only(top: 4.u),
                child: Body('(${toArabicDigits(a)}) ${tafsir[a]}', size: 10),
              ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.items, {this.questions = false, this.compact = false});

  final String title;
  final List<String> items;
  final bool questions;
  final bool compact;

  static const _askLabel = 'السؤال:';

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(title),
        if (compact)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in items)
                  Padding(
                    padding: EdgeInsets.only(bottom: 3.u),
                    child: Body(w, size: 10),
                  ),
              ],
            ),
          )
        else
          for (final item in items)
            Padding(
              padding: EdgeInsets.only(bottom: 5.u),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in item.split('\n'))
                      if (questions && line.startsWith(_askLabel))
                        Padding(
                          padding: EdgeInsets.only(top: 4.u),
                          child: Muted(line, size: 9.5),
                        )
                      else
                        Body(line, size: 10.2),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
