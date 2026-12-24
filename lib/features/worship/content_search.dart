import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/search.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Every dua situation, dhikr and sound hadith the app ships with, as one
/// searchable index. Built once from bundled content.
final contentSearchProvider = Provider<ContentSearch>((ref) {
  final content = ref.watch(contentProvider);
  final quran = content.quran;
  String verse(Json q) {
    final s = q['s'] as int;
    final from = q['a'] as int;
    final to = q['b'] as int? ?? from;
    return [for (var a = from; a <= to; a++) quran.ayah(s, a)].join(' ');
  }

  final ignore = (content.rafiqLexicon['searchIgnore'] as List? ?? const []).cast<String>();
  return ContentSearch(ignore: ignore, [
    for (final (i, d) in content.duas.indexed)
      SearchDoc(
        kind: 'situation',
        ref: '$i',
        title: d['key'] as String,
        body: [
          for (final item in (d['items'] as List).cast<Json>())
            if (item['quran'] case final Json q) verse(q) else content.hadith[item['hadith']]?.text ?? '',
        ].join(' '),
      ),
    for (final MapEntry(key: category, value: list) in content.adhkar.entries)
      for (final (i, z) in list.indexed)
        SearchDoc(
          kind: 'dhikr',
          ref: '$category:$i',
          title: z.title,
          body: z.text ?? (z.surah == null ? '' : verse({'s': z.surah, 'a': z.from, 'b': z.to})),
        ),
    for (final h in content.hadith.values)
      if (!(h.grade ?? '').contains('ضعيف')) SearchDoc(kind: 'hadith', ref: h.id, title: '', body: h.text),
  ]);
});

/// Results for a free-text search, with the "did you mean" line when the
/// spelling was corrected.
class SearchResultsView extends ConsumerWidget {
  const SearchResultsView({
    required this.result,
    required this.query,
    this.onSituation,
    this.onSuggestion,
    this.limit = 12,
    super.key,
  });

  final SearchResult result;
  final String query;
  final void Function(int index)? onSituation;
  final void Function(String corrected)? onSuggestion;
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(contentProvider);
    final suggestion = result.suggestion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (suggestion != null)
          Padding(
            padding: EdgeInsets.only(bottom: 6.u),
            child: Row(
              children: [
                Expanded(child: Body(context.l.searchDidYouMean(suggestion), size: 10.5)),
                if (onSuggestion != null)
                  Pill(context.l.searchUseSuggestion, selected: true, onTap: () => onSuggestion!(suggestion)),
              ],
            ),
          ),
        if (result.hits.isEmpty) EmptyNote(context.l.searchNothing(query), icon: Ic.search),
        for (final hit in result.hits.take(limit))
          Padding(
            padding: EdgeInsets.only(bottom: 6.u),
            child: switch (hit.kind) {
              'situation' => AppCard(
                onTap: onSituation == null ? null : () => onSituation!(int.parse(hit.ref)),
                child: Row(
                  children: [
                    const FeatureArt(Ic.handHeart, size: 10),
                    SizedBox(width: 7.u),
                    Expanded(child: Heading(context.l.searchDuaFor(hit.title))),
                    Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                  ],
                ),
              ),
              'dhikr' => () {
                final [category, index] = hit.ref.split(':');
                final z = content.adhkar[category]![int.parse(index)];
                return AppCard(
                  onTap: () => context.push('/adhkar/$category/run?start=$index'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Heading(z.title),
                      if (z.text != null) Body(z.text!, size: 10.5),
                      Muted(z.sources.join('، '), size: 9),
                    ],
                  ),
                );
              }(),
              _ => HadithCard(hit.ref, size: 11.5),
            },
          ),
      ],
    );
  }
}
