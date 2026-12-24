import 'package:rakatain/core/domain/arabic.dart';

/// One searchable piece of bundled content: a dua situation, a dhikr, a
/// hadith. [ref] is what the caller needs to show or open it.
class SearchDoc {
  SearchDoc({required this.kind, required this.ref, required this.title, required String body})
    : _title = normalizeArabic(title),
      _body = normalizeArabic(body);

  final String kind;
  final String ref;
  final String title;
  final String _title;
  final String _body;
}

class SearchResult {
  const SearchResult(this.hits, {this.suggestion});

  final List<SearchDoc> hits;

  /// The query with misspelt words replaced by the closest real word, when
  /// that finds something the original did not: "did you mean ...?".
  final String? suggestion;
}

/// Free text search over what the app ships with. Words match with or without
/// their article and by prefix, titles weigh more than bodies, and a word that
/// matches nothing is checked against the content's own vocabulary for the
/// nearest spelling.
class ContentSearch {
  /// [ignore] lists request words (dua, show me, about...) that say what kind
  /// of thing is wanted rather than which one; they ship with the content.
  ContentSearch(this.docs, {Iterable<String> ignore = const []})
    : _ignore = {for (final w in ignore) _bare(normalizeArabic(w))} {
    for (final d in docs) {
      for (final w in '${d._title} ${d._body}'.split(' ')) {
        if (w.length >= 3) _vocabulary.update(_bare(w), (n) => n + 1, ifAbsent: () => 1);
      }
    }
  }

  final List<SearchDoc> docs;

  /// Each word of the content with how often it appears.
  final Map<String, int> _vocabulary = {};
  final Set<String> _ignore;

  static String _bare(String w) {
    var word = w;
    for (final prefix in const ['وال', 'بال', 'فال', 'لل', 'ال']) {
      if (word.length > prefix.length + 2 && word.startsWith(prefix)) {
        word = word.substring(prefix.length);
        break;
      }
    }
    return word;
  }

  List<String> _terms(String query) => [
    for (final w in normalizeArabic(query).split(' '))
      if (w.length >= 2 && !_ignore.contains(_bare(w)) && !_ignore.contains(w)) _bare(w),
  ];

  SearchResult search(String query, {int limit = 12}) {
    final terms = _terms(query);
    if (terms.isEmpty) return const SearchResult([]);
    final hits = _rank(terms, limit);
    if (hits.isNotEmpty) return SearchResult(hits);
    final fixed = [for (final t in terms) _vocabulary.containsKey(t) || t.length < 3 ? t : (_nearest(t) ?? t)];
    if (fixed.join(' ') == terms.join(' ')) return const SearchResult([]);
    final corrected = _rank(fixed, limit);
    return SearchResult(corrected, suggestion: corrected.isEmpty ? null : fixed.join(' '));
  }

  List<SearchDoc> _rank(List<String> terms, int limit) {
    final scored = <(SearchDoc, int)>[];
    for (final d in docs) {
      var score = 0;
      var all = true;
      for (final t in terms) {
        final inTitle = _has(d._title, t);
        final inBody = inTitle || _has(d._body, t);
        if (!inBody) {
          all = false;
          break;
        }
        score += inTitle ? 3 : 1;
      }
      if (all) scored.add((d, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final s in scored.take(limit)) s.$1];
  }

  static bool _has(String text, String term) =>
      text.split(' ').any((w) => _bare(w) == term || (term.length >= 3 && _bare(w).startsWith(term)));

  /// The closest word in the content; ties go to the one sharing the most
  /// leading letters, then to the more common one.
  String? _nearest(String word) {
    final cap = word.length >= 5 ? 2 : 1;
    String? best;
    (int, int, int)? bestKey;
    for (final MapEntry(key: candidate, value: count) in _vocabulary.entries) {
      if ((candidate.length - word.length).abs() > cap) continue;
      final d = _distance(word, candidate, cap);
      if (d > cap) continue;
      var shared = 0;
      while (shared < word.length && shared < candidate.length && word[shared] == candidate[shared]) {
        shared++;
      }
      final key = (d, -shared, -count);
      if (bestKey == null || _before(key, bestKey)) {
        best = candidate;
        bestKey = key;
      }
    }
    return best;
  }

  static bool _before((int, int, int) a, (int, int, int) b) =>
      a.$1 != b.$1 ? a.$1 < b.$1 : (a.$2 != b.$2 ? a.$2 < b.$2 : a.$3 < b.$3);

  /// Edit distance, giving up once it passes [cap].
  static int _distance(String a, String b, int cap) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0)..[0] = i;
      var rowBest = current[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        current[j] = [previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost].reduce((x, y) => x < y ? x : y);
        if (current[j] < rowBest) rowBest = current[j];
      }
      if (rowBest > cap) return cap + 1;
      previous = current;
    }
    return previous[b.length];
  }
}
