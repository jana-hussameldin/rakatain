import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rakatain/core/domain/arabic.dart';

/// A hadith found for a topic, with where it comes from and where to read it.
class TopicHadith {
  const TopicHadith({required this.text, required this.source, required this.route});

  final String text;
  final String source;
  final String route;
}

/// A whole book of a hadith collection about the topic, e.g. كتاب الجهاد.
class TopicBook {
  const TopicBook({required this.title, required this.collection, required this.route});

  final String title;
  final String collection;
  final String route;
}

/// "What do the hadith say about sleep / martyrs": searches the bundled
/// collections the app already ships. Riyad al-Salihin and the Forty Nawawi
/// are searched hadith by hadith, since they are short and each one names its
/// source; the long collections are matched by their book titles, so the
/// reader is sent to the right book rather than shown a chain of narrators.
class TopicFinder {
  TopicFinder._(this._short, this._books);

  final List<({String folded, String text, String source, String route, String book})> _short;
  final List<TopicBook> _books;

  static const _searched = {'riyad', 'nawawi40'};

  static Future<TopicFinder> load(AssetBundle bundle) async {
    final index = jsonDecode(await bundle.loadString('assets/sunnah/index.json')) as Map<String, dynamic>;
    final short = <({String folded, String text, String source, String route, String book})>[];
    final books = <TopicBook>[];
    for (final c in (index['collections'] as List).cast<Map<String, dynamic>>()) {
      final key = c['key'] as String;
      final cite = c['cite'] as String;
      final list = (c['books'] as List).cast<Map<String, dynamic>>();
      for (var b = 0; b < list.length; b++) {
        final title = list[b]['title'] as String;
        final route = '/sunnah/$key/${b + 1}';
        books.add(TopicBook(title: title, collection: cite, route: route));
        if (!_searched.contains(key)) continue;
        final rows = jsonDecode(await bundle.loadString('assets/sunnah/$key/${b + 1}.json')) as List;
        for (final row in rows.cast<List<dynamic>>()) {
          final text = row[1] as String;
          short.add((folded: normalizeArabic(text), text: text, source: '$cite، $title', route: route, book: title));
        }
      }
    }
    return TopicFinder._(short, books);
  }

  static String _bare(String w) {
    for (final p in const ['وال', 'بال', 'فال', 'كال', 'لل', 'ال']) {
      if (w.length - p.length >= 3 && w.startsWith(p)) return w.substring(p.length);
    }
    return w;
  }

  static bool _hasWord(String folded, String stem) {
    for (final w in folded.split(' ')) {
      final b = _bare(w);
      if (b.startsWith(stem) && b.length - stem.length <= 2) return true;
    }
    return false;
  }

  /// Books whose title names the topic, then up to [limit] short hadith:
  /// those in a book about the topic first, then any that use the word.
  ({List<TopicBook> books, List<TopicHadith> hadith}) find(String word, {int limit = 4}) {
    final stem = _bare(normalizeArabic(word));
    if (stem.length < 3) return (books: const [], hadith: const []);
    final books = [
      for (final b in _books)
        if (_hasWord(normalizeArabic(b.title), stem)) b,
    ];
    final inBook = {for (final b in books) b.title};
    final ranked = [
      ..._short.where((h) => inBook.contains(h.book)),
      ..._short.where((h) => !inBook.contains(h.book) && _hasWord(h.folded, stem)),
    ];
    return (
      books: books,
      hadith: [for (final h in ranked.take(limit)) TopicHadith(text: h.text, source: h.source, route: h.route)],
    );
  }
}
