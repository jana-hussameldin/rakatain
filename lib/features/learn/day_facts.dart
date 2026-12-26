import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/sahaba/sahaba_screens.dart';

/// One sourced thing to learn, opened at the place it comes from.
class DayFact {
  const DayFact({required this.title, required this.text, required this.route, this.source});

  final String title;
  final String text;
  final String route;
  final String? source;
}

enum DayFactKind { stories, surahs, names, hadith }

/// The day the reader first saw a daily fact. Every fact from that day to
/// today stays in the list, and tomorrow adds the next one.
final _factsStartProvider = FutureProvider<(DateTime, int)>((ref) async {
  final store = ref.read(storeProvider);
  final saved = await store.jsonSetting('day_facts');
  final now = store.now;
  final today = DateTime(now.year, now.month, now.day);
  if (saved['since'] case final String since) {
    return (DateTime.parse(since), saved['seed'] as int? ?? 0);
  }
  final seed = Random().nextInt(1 << 30);
  await store.setJsonSetting('day_facts', {'since': today.toIso8601String(), 'seed': seed});
  return (today, seed);
});

final dayFactsProvider = FutureProvider.family<List<DayFact>, DayFactKind>((ref, kind) async {
  final content = ref.read(contentProvider);
  final bundle = ref.read(assetBundleProvider);
  final facts = switch (kind) {
    DayFactKind.stories => [
      for (final c in await ref.read(sahabaProvider.future))
        for (final s in (c['stations'] as List).cast<Json>())
          DayFact(
            title: '${c['name']} · ${s['t']}',
            text: s['text'] as String,
            source: s['src'] as String?,
            route: '/sahaba/${c['key']}',
          ),
    ],
    DayFactKind.surahs => [
      for (final f in (jsonDecode(await bundle.loadString('assets/content/surah_facts.json')) as List).cast<Json>())
        if (f['touch'] case {'text': final String text})
          DayFact(title: content.quran.surah(f['n'] as int).name, text: text, route: '/mushaf?surah=${f['n']}&visit=1'),
    ],
    DayFactKind.names => [
      for (final (i, n) in content.names.indexed)
        if (i > 0 && n['meaning'] != null)
          DayFact(
            title: n['name'] as String,
            text: [n['meaning'], n['learn']].whereType<String>().join('\n'),
            route: '/names/$i',
          ),
    ],
    DayFactKind.hadith => [
      for (final h in content.hadith.values)
        if (!h.isDua && h.text.length < 320)
          DayFact(
            title: h.sources.first,
            text: h.text,
            source: h.sources.join('، '),
            route:
                '/explain/hadith?src=${Uri.encodeComponent(h.sources.join('، '))}&text=${Uri.encodeComponent(h.text)}',
          ),
    ],
  };
  final (_, seed) = await ref.read(_factsStartProvider.future);
  return facts..shuffle(Random(seed + kind.index));
});

/// The facts given so far, today's first.
final shownFactsProvider = FutureProvider.family<List<DayFact>, DayFactKind>((ref, kind) async {
  final all = await ref.watch(dayFactsProvider(kind).future);
  final (since, _) = await ref.watch(_factsStartProvider.future);
  if (all.isEmpty) return const [];
  final now = DateTime.now();
  // Each fact the reader opens counts as read, so the card moves on to a new
  // one at once instead of waiting for tomorrow.
  final read = (await ref.read(storeProvider).jsonSetting('day_facts'))['read_${kind.name}'] as int? ?? 0;
  final days = (DateTime(now.year, now.month, now.day).difference(since).inDays + read).clamp(0, all.length - 1);
  return [for (var d = days; d >= 0; d--) all[d % all.length]];
});

/// Marks today's fact of [kind] as read, so its card shows the next one.
Future<void> markFactRead(WidgetRef ref, DayFactKind kind) async {
  final store = ref.read(storeProvider);
  final saved = await store.jsonSetting('day_facts');
  final key = 'read_${kind.name}';
  await store.setJsonSetting('day_facts', {...saved, key: (saved[key] as int? ?? 0) + 1});
  ref.invalidate(shownFactsProvider(kind));
}

/// Today's fact for one part of the app, with the ones before it a tap away.
class DayFactCard extends ConsumerWidget {
  const DayFactCard(this.kind, {super.key});

  final DayFactKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(shownFactsProvider(kind)).valueOrNull;
    if (shown == null || shown.isEmpty) return const SizedBox.shrink();
    final l = context.l;
    final f = shown.first;
    return AppCard(
      onTap: () {
        unawaited(context.push(f.route));
        unawaited(markFactRead(ref, kind));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.sparkles, size: 11.u, color: context.tone.amber),
              SizedBox(width: 4.u),
              Expanded(child: Muted(l.dayFactLabel, size: 9)),
              if (shown.length > 1)
                Pill(
                  l.dayFactBefore(toArabicDigits(shown.length - 1)),
                  size: 8.5,
                  onTap: () {
                    context.push('/facts?kind=${kind.name}');
                  },
                ),
            ],
          ),
          SizedBox(height: 4.u),
          Heading(f.title, size: 11.5),
          SizedBox(height: 3.u),
          Text(
            f.text,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5.u, height: 1.6),
          ),
          if (f.source != null) ...[SizedBox(height: 3.u), Muted(f.source!, size: 8.5)],
        ],
      ),
    );
  }
}

/// Every fact given so far in one part, newest first.
class DayFactsScreen extends ConsumerWidget {
  const DayFactsScreen({required this.kind, super.key});

  final DayFactKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(shownFactsProvider(kind)).valueOrNull;
    final l = context.l;
    return AppScreen(
      title: l.dayFactsTitle,
      children: [
        Muted(l.dayFactsIntro, size: 9.5, center: true),
        if (shown == null)
          const Center(child: CircularProgressIndicator())
        else
          for (final (i, f) in shown.indexed)
            AppCard(
              onTap: () => context.push(f.route),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Muted(i == 0 ? l.dayFactToday : l.dayFactDaysAgo(toArabicDigits(i)), size: 8.5),
                  SizedBox(height: 2.u),
                  Heading(f.title, size: 11),
                  SizedBox(height: 3.u),
                  Text(f.text, style: TextStyle(fontSize: 10.5.u, height: 1.6)),
                  if (f.source != null) ...[SizedBox(height: 3.u), Muted(f.source!, size: 8.5)],
                ],
              ),
            ),
      ],
    );
  }
}
