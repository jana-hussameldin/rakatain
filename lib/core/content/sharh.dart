import 'dart:convert';

/// A reviewed explanation of one hadith from the Encyclopedia of Prophetic
/// Hadiths (HadeethEnc.com), shipped with the app so it opens without a
/// connection.
class Sharh {
  const Sharh({required this.id, required this.attribution, required this.explanation});

  final String id;
  final String attribution;
  final String explanation;

  String get url => 'https://hadeethenc.com/ar/browse/hadith/$id';
}

/// Finds the explanation that belongs to a hadith. Hadiths the app quotes are
/// pinned to their entry after a manual check; any other text, such as a
/// hadith read in the library, must match an entry almost word for word and
/// come from the same book, or no explanation is shown at all.
class SharhIndex {
  SharhIndex._(this._pinned, this._entries);

  factory SharhIndex.parse(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final entries = <String, _Entry>{};
    for (final row in json['h'] as List) {
      final r = (row as List).cast<String>();
      entries[r[0]] = _Entry(Sharh(id: r[0], attribution: r[1], explanation: r[2]), r[3]);
    }
    // The word index is built here, inside the background parse, so opening a
    // library hadith never builds it on the UI thread.
    final index = SharhIndex._((json['pin'] as Map<String, dynamic>).cast<String, String>(), entries);
    index._byWord = index._index();
    return index;
  }

  static const _sameText = 0.9;

  final Map<String, String> _pinned;
  final Map<String, _Entry> _entries;
  Map<String, List<_Entry>>? _byWord;

  Sharh? find(String text, String citation) {
    final words = arabicWords(text);
    final pinned = _pinned[words.join(' ')];
    if (pinned != null) return _entries[pinned]?.sharh;
    final pairs = _pairs(words);
    if (pairs.length < 4) return null;
    final byWord = _byWord ??= _index();
    final seen = <_Entry>{};
    _Entry? best;
    var bestScore = 0.0;
    for (final w in words.toSet()) {
      for (final e in byWord[w] ?? const <_Entry>[]) {
        if (!seen.add(e) || !_sameBook(citation, e.sharh.attribution)) continue;
        final shared = pairs.where(e.pairs.contains).length / pairs.length;
        if (shared > bestScore) {
          bestScore = shared;
          best = e;
        }
      }
    }
    return bestScore >= _sameText ? best?.sharh : null;
  }

  Map<String, List<_Entry>> _index() {
    final index = <String, List<_Entry>>{};
    for (final e in _entries.values) {
      for (final w in e.words.toSet()) {
        if (w.length >= 4) (index[w] ??= []).add(e);
      }
    }
    return index;
  }

  static const _books = {
    'البخاري': ['البخاري', 'متفق'],
    'مسلم': ['مسلم', 'متفق'],
    'أبو داود': ['أبو داود', 'ابو داود'],
    'الترمذي': ['الترمذي'],
    'النسائي': ['النسائي'],
    'ابن ماجه': ['ابن ماجه'],
  };

  /// A citation from one of the six books must be found in that book on the
  /// explanation's side too. Compilations such as Riyad al-Salihin quote from
  /// many books, so for them the text alone decides.
  static bool _sameBook(String citation, String attribution) {
    final books = _books.entries.where((b) => citation.contains(b.key)).toList();
    if (books.isEmpty) return true;
    return books.any((b) => b.value.any(attribution.contains));
  }
}

class _Entry {
  _Entry(this.sharh, String matn) : words = matn.split(' ');

  final Sharh sharh;
  final List<String> words;

  /// Built only for the entries a lookup actually compares, to keep memory
  /// low on older phones.
  late final Set<String> pairs = _pairs(words);
}

Set<String> _pairs(List<String> words) => {for (var i = 0; i + 1 < words.length; i++) '${words[i]} ${words[i + 1]}'};

final _marks = RegExp('[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');
final _notLetter = RegExp('[^\u0621-\u064A ]');

/// Arabic text reduced to bare words: no vowel marks, one form of each letter
/// that is written several ways, and nothing but letters.
List<String> arabicWords(String text) => text
    .replaceAll(_marks, '')
    .replaceAll(RegExp('[إأآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAll(_notLetter, ' ')
    .split(' ')
    .where((w) => w.isNotEmpty)
    .toList();

/// The page of a hadith on sunnah.com, for a citation such as «البخاري 6099».
/// Only the six books are linked: their numbers are the ones sunnah.com uses.
String? hadithSourceUrl(String citation) {
  const slugs = {
    'البخاري': 'bukhari',
    'مسلم': 'muslim',
    'أبو داود': 'abudawud',
    'الترمذي': 'tirmidhi',
    'النسائي': 'nasai',
    'ابن ماجه': 'ibnmajah',
  };
  final match = RegExp(r'(البخاري|مسلم|أبو داود|الترمذي|النسائي|ابن ماجه)\s+(\d+)').firstMatch(citation);
  if (match == null) return null;
  return 'https://sunnah.com/${slugs[match.group(1)]}:${match.group(2)}';
}
