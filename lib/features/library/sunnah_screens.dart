import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/learn/day_facts.dart';
import 'package:rakatain/features/library/verse_screens.dart';

/// One book of a hadith collection, as listed in the library index.
class SunnahBook {
  const SunnahBook({required this.title, required this.count, required this.from, required this.to});

  factory SunnahBook.fromJson(Map<String, dynamic> json) => SunnahBook(
    title: json['title'] as String,
    count: json['count'] as int,
    from: json['from'] as int,
    to: json['to'] as int,
  );

  final String title;
  final int count;
  final int from;
  final int to;
}

/// A whole collection: its books are stored one file each and read only
/// when opened, so the library adds nothing to start-up.
class SunnahCollection {
  const SunnahCollection({
    required this.key,
    required this.title,
    required this.author,
    required this.cite,
    required this.isnad,
    required this.books,
  });

  factory SunnahCollection.fromJson(Map<String, dynamic> json) => SunnahCollection(
    key: json['key'] as String,
    title: json['title'] as String,
    author: json['author'] as String,
    cite: json['cite'] as String,
    isnad: json['isnad'] as bool,
    books: [for (final b in json['books'] as List) SunnahBook.fromJson(b as Map<String, dynamic>)],
  );

  final String key;
  final String title;
  final String author;

  /// How a hadith from this collection is cited, followed by its number when
  /// it has one.
  final String cite;

  /// Whether texts open with a full chain of narrators.
  final bool isnad;
  final List<SunnahBook> books;

  int get count => books.fold(0, (sum, b) => sum + b.count);
}

class SunnahHadith {
  const SunnahHadith(this.number, this.text);
  final int number;
  final String text;
}

final sunnahIndexProvider = FutureProvider<List<SunnahCollection>>((ref) async {
  final raw = jsonDecode(await rootBundle.loadString('assets/sunnah/index.json')) as Map<String, dynamic>;
  return [for (final c in raw['collections'] as List) SunnahCollection.fromJson(c as Map<String, dynamic>)];
});

final sunnahBookProvider = FutureProvider.family<List<SunnahHadith>, (String, int)>((ref, id) async {
  final (collection, book) = id;
  final raw = jsonDecode(await rootBundle.loadString('assets/sunnah/$collection/$book.json')) as List;
  return [for (final row in raw.cast<List<dynamic>>()) SunnahHadith(row[0] as int, row[1] as String)];
});

SunnahCollection? _collection(List<SunnahCollection> all, String key) {
  for (final c in all) {
    if (c.key == key) return c;
  }
  return null;
}

String _count(BuildContext context, int n) => context.l.sunnahCount(toArabicDigits(n));

/// The hadith library: the collections, each opening to its books.
class SunnahScreen extends ConsumerWidget {
  const SunnahScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(sunnahIndexProvider).valueOrNull;
    return AppScreen(
      title: context.l.sunnahTitle,
      children: [
        Muted(context.l.sunnahIntro, center: true),
        const DayFactCard(DayFactKind.hadith),
        if (all == null)
          const Center(child: CircularProgressIndicator())
        else
          for (final c in all)
            AppCard(
              onTap: () => context.push('/sunnah/${c.key}'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Heading(c.title), Muted('${c.author} · ${_count(context, c.count)}')],
                    ),
                  ),
                  Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                ],
              ),
            ),
      ],
    );
  }
}

/// A collection's books, with a search across all of them.
class SunnahCollectionScreen extends ConsumerStatefulWidget {
  const SunnahCollectionScreen({required this.collection, super.key});

  final String collection;

  @override
  ConsumerState<SunnahCollectionScreen> createState() => _SunnahCollectionScreenState();
}

class _SunnahCollectionScreenState extends ConsumerState<SunnahCollectionScreen> {
  static const _maxResults = 60;

  final _query = TextEditingController();
  List<(int, SunnahHadith)>? _results;
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(SunnahCollection c) async {
    final words = normalizeArabic(_query.text).split(' ').where((w) => w.length > 1).toList();
    if (words.isEmpty) {
      setState(() => _results = null);
      return;
    }
    setState(() => _searching = true);
    final found = <(int, SunnahHadith)>[];
    for (var b = 1; b <= c.books.length && found.length < _maxResults; b++) {
      final hadith = await ref.read(sunnahBookProvider((c.key, b)).future);
      for (final h in hadith) {
        final text = normalizeArabic(h.text);
        if (words.every(text.contains)) found.add((b, h));
        if (found.length == _maxResults) break;
      }
    }
    if (mounted) {
      setState(() {
        _results = found;
        _searching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(sunnahIndexProvider).valueOrNull;
    final c = all == null ? null : _collection(all, widget.collection);
    if (c == null)
      return AppScreen(
        title: context.l.sunnahTitle,
        children: const [Center(child: CircularProgressIndicator())],
      );
    final results = _results;
    return AppScreen(
      title: c.title,
      children: [
        TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(c),
          onChanged: (v) {
            if (v.trim().isEmpty && _results != null) setState(() => _results = null);
          },
          decoration: InputDecoration(
            hintText: context.l.sunnahSearchHint,
            suffixIcon: IconButton(
              icon: Icon(Ic.search, size: 14.u),
              onPressed: () => _search(c),
            ),
          ),
        ),
        if (_searching)
          const Center(child: CircularProgressIndicator())
        else if (results != null) ...[
          Muted(
            results.isEmpty
                ? context.l.sunnahNoResults
                : results.length == _maxResults
                ? context.l.sunnahFirstResults(toArabicDigits(_maxResults))
                : _count(context, results.length),
            center: true,
          ),
          for (final (book, h) in results) SunnahCard(collection: c, hadith: h, book: c.books[book - 1].title),
        ] else
          for (final (i, b) in c.books.indexed)
            AppCard(
              onTap: () => context.push('/sunnah/${c.key}/${i + 1}'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Heading(b.title, size: 10.5), Muted(_count(context, b.count))],
                    ),
                  ),
                  Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                ],
              ),
            ),
      ],
    );
  }
}

/// One book, read in order, with a filter over its texts.
class SunnahBookScreen extends ConsumerStatefulWidget {
  const SunnahBookScreen({required this.collection, required this.book, super.key});

  final String collection;
  final int book;

  @override
  ConsumerState<SunnahBookScreen> createState() => _SunnahBookScreenState();
}

class _SunnahBookScreenState extends ConsumerState<SunnahBookScreen> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(sunnahIndexProvider).valueOrNull;
    final c = all == null ? null : _collection(all, widget.collection);
    final hadith = ref.watch(sunnahBookProvider((widget.collection, widget.book))).valueOrNull;
    if (c == null || hadith == null || widget.book < 1 || widget.book > c.books.length) {
      return AppScreen(
        title: context.l.sunnahTitle,
        children: const [Center(child: CircularProgressIndicator())],
      );
    }
    final words = normalizeArabic(_filter).split(' ').where((w) => w.length > 1).toList();
    final shown = words.isEmpty
        ? hadith
        : [
            for (final h in hadith)
              if (words.every(normalizeArabic(h.text).contains)) h,
          ];
    return AppScreen(
      title: c.books[widget.book - 1].title,
      children: [
        TextField(
          onChanged: (v) => setState(() => _filter = v),
          decoration: InputDecoration(
            hintText: context.l.sunnahFilterHint,
            prefixIcon: Icon(Ic.search, size: 14.u),
          ),
        ),
        if (shown.isEmpty) Muted(context.l.sunnahNoResults, center: true),
        for (final h in shown) SunnahCard(collection: c, hadith: h),
      ],
    );
  }
}

/// A hadith exactly as the collection gives it. In collections that keep the
/// chain of narrators, the chain is set lighter so the words of the hadith lead.
class SunnahCard extends ConsumerWidget {
  const SunnahCard({required this.collection, required this.hadith, this.book, super.key});

  final SunnahCollection collection;
  final SunnahHadith hadith;

  /// Shown above the text when the card appears outside its book, as in search.
  final String? book;

  /// Collections whose own numbering is not kept are cited by name alone;
  /// their texts already end with the compiler's note on the source.
  String get citation => hadith.number == 0 ? collection.cite : '${collection.cite} ${hadith.number}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = inkOf(context);
    final quote = collection.isnad ? hadith.text.indexOf('"') : -1;
    final split = quote > 0 && quote < hadith.text.length - 1;
    final base = TextStyle(fontFamily: AppFonts.naskh, fontSize: 11.5.u, height: 1.9, color: ink);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (book != null) Muted(book!, size: 8.6),
          Text.rich(
            TextSpan(
              children: [
                if (split)
                  TextSpan(
                    text: hadith.text.substring(0, quote),
                    style: base.copyWith(
                      fontSize: 9.5.u,
                      color: isNight(context) ? AppColors.nightMuted : context.tone.muted,
                    ),
                  ),
                TextSpan(text: split ? hadith.text.substring(quote) : hadith.text),
              ],
            ),
            style: base,
            textAlign: TextAlign.justify,
          ),
          SizedBox(height: 5.u),
          Row(
            children: [
              Expanded(child: RefLine(citation)),
              HadithSourceButton(citation),
              ExplainHadith(text: split ? hadith.text.substring(quote) : hadith.text, citation: citation),
              Pressable(
                onTap: () => hadith.text.length <= storyTextLimit
                    ? shareStory(context, text: hadith.text, reference: citation, quran: false)
                    : ref.read(externalServiceProvider).share('${hadith.text}\n($citation)'),
                semanticLabel: context.l.sunnahShare,
                child: Padding(
                  padding: EdgeInsets.all(4.u),
                  child: Icon(Ic.share2, size: 13.u, color: context.tone.pineText),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
