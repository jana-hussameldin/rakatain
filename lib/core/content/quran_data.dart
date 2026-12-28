import 'dart:math';

import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/recitation.dart';

typedef Json = Map<String, dynamic>;

class SurahInfo {
  SurahInfo(this.number, this.name, this.revelation, this.ayahs);
  final int number;
  final String name;
  final String revelation;
  final List<String> ayahs;
  int get count => ayahs.length;
}

class AyahPosition {
  const AyahPosition(this.surah, this.ayah);
  final int surah;
  final int ayah;
  String get id => '$surah:$ayah';
}

class QuranSearchHit {
  const QuranSearchHit(this.position, this.text);
  final AyahPosition position;
  final String text;
}

/// The text keeps Tanzil's encoding of open dammatan (U+065E), which the
/// mushaf font draws only under its Unicode code point (U+08F1). Without the
/// swap the mark falls back to another font and shows as an empty box.
String forQuranFont(String text) => text.replaceAll('\u065E', '\u08F1');

/// Back to the published encoding for text that leaves the app (clipboard,
/// shares, notifications, widgets), where the system font draws the marks.
String forSystemFont(String text) => text.replaceAll('\u08F1', '\u065E');

/// The mushaf, indexed by surah, page and juz. All verse text shown anywhere in
/// the app is read from here.
class QuranData {
  QuranData._(this._surahs, this._pageStarts, this._juzStarts, this._offsets, this._folded);

  factory QuranData.fromJson(Json json) {
    final surahs = [
      for (final s in json['surahs'] as List)
        SurahInfo(s['n'] as int, s['name'] as String, s['type'] as String, [
          for (final a in s['ayahs'] as List) forQuranFont(a as String),
        ]),
    ];
    final offsets = <int>[];
    final folded = <String>[];
    var running = 0;
    for (final s in surahs) {
      offsets.add(running);
      running += s.count;
      folded.addAll(s.ayahs.map(skeleton));
    }
    return QuranData._(
      surahs,
      (json['pageStarts'] as List).cast<int>(),
      (json['juzStarts'] as List).cast<int>(),
      offsets,
      folded,
    );
  }

  final List<SurahInfo> _surahs;
  final List<int> _pageStarts;
  final List<int> _juzStarts;
  final List<int> _offsets;
  final List<String> _folded;

  static const pageCount = 604;
  static const totalAyahs = 6236;

  List<SurahInfo> get surahs => _surahs;
  SurahInfo surah(int n) => _surahs[n - 1];
  String ayah(int s, int a) => _surahs[s - 1].ayahs[a - 1];
  bool isValid(int s, int a) => s >= 1 && s <= 114 && a >= 1 && a <= _surahs[s - 1].count;

  /// 1-based position across the whole mushaf; also the audio file index.
  int absolute(int s, int a) => _offsets[s - 1] + a;

  AyahPosition fromAbsolute(int index) {
    var low = 0, high = _offsets.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_offsets[mid] < index) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return AyahPosition(low + 1, index - _offsets[low]);
  }

  int pageOf(int s, int a) => _locate(_pageStarts, absolute(s, a));
  int juzOf(int s, int a) => _locate(_juzStarts, absolute(s, a));
  AyahPosition juzStart(int juz) => fromAbsolute(_juzStarts[juz - 1]);
  AyahPosition pageStart(int page) => fromAbsolute(_pageStarts[page - 1]);

  List<AyahPosition> ayahsOnPage(int page) {
    final start = _pageStarts[page - 1];
    final end = page == pageCount ? totalAyahs + 1 : _pageStarts[page];
    return [for (var i = start; i < end; i++) fromAbsolute(i)];
  }

  int _locate(List<int> starts, int index) {
    var low = 0, high = starts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (starts[mid] <= index) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low + 1;
  }

  /// Slice of an ayah's words. No ellipsis is added: the mushaf font has no
  /// glyph for it, and the reference line under the text already names the verse.
  String slice(int s, int a, int from, int? until, {bool mark = false}) {
    final words = ayah(s, a).split(' ');
    final text = words.sublist(from, until ?? words.length).join(' ');
    return mark ? '$text \u06DD${toArabicDigits(a)}' : text;
  }

  String range(int s, int from, int to) =>
      [for (var a = from; a <= to; a++) '${ayah(s, a)} \u06DD${toArabicDigits(a)}'].join(' ');

  Map<String, List<int>>? _triples;

  /// Verses elsewhere that share runs of three or more words with this one:
  /// the near-repeats memorisers mix up. Most shared runs first.
  List<AyahPosition> similar(int s, int a, {int limit = 12}) {
    final index = _triples ??= () {
      final map = <String, List<int>>{};
      for (var i = 0; i < _folded.length; i++) {
        final w = _folded[i].split(' ');
        for (var k = 0; k + 2 < w.length; k++) {
          (map['${w[k]} ${w[k + 1]} ${w[k + 2]}'] ??= []).add(i);
        }
      }
      return map;
    }();
    final self = absolute(s, a) - 1;
    final w = _folded[self].split(' ');
    final counts = <int, int>{};
    for (var k = 0; k + 2 < w.length; k++) {
      final owners = index['${w[k]} ${w[k + 1]} ${w[k + 2]}'];
      // Very common phrases repeat across hundreds of verses and say nothing.
      if (owners == null || owners.length > 40) continue;
      for (final o in owners.toSet()) {
        if (o != self) counts[o] = (counts[o] ?? 0) + 1;
      }
    }
    final ranked = counts.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
    return [for (final e in ranked.take(limit)) fromAbsolute(e.key + 1)];
  }

  /// For each word of verse B, whether it also appears in order in verse A.
  /// Words marked false are the difference to look at.
  List<bool> sharedWords(AyahPosition a, AyahPosition b) => sharedWordsOf(ayah(a.surah, a.ayah), ayah(b.surah, b.ayah));

  /// Verses [from] to [to] of one surah as a single run of words.
  String span(int s, int from, int to) => [for (var a = from; a <= to; a++) ayah(s, a)].join(' ');

  /// For each word of [other], whether it also appears in order in [base].
  List<bool> sharedWordsOf(String base, String other) {
    final x = skeleton(base).split(' ');
    final y = skeleton(other).split(' ');
    final table = List.generate(x.length + 1, (_) => List.filled(y.length + 1, 0));
    for (var i = x.length - 1; i >= 0; i--) {
      for (var j = y.length - 1; j >= 0; j--) {
        table[i][j] = x[i] == y[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1]);
      }
    }
    final keep = List.filled(y.length, false);
    var i = 0, j = 0;
    while (i < x.length && j < y.length) {
      if (x[i] == y[j]) {
        keep[j] = true;
        i++;
        j++;
      } else if (table[i + 1][j] >= table[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return keep;
  }

  List<List<String>>? _spoken;
  Map<String, List<int>>? _spokenIndex;

  /// Verses that best match words heard from a recitation, best first. Verses
  /// sharing words with what was heard are found through a word index, then
  /// each is aligned with it in order, allowing a misheard letter, a missed
  /// word, or a passage that runs on into the next verse.
  List<QuranSearchHit> identify(String heard, {int limit = 5}) {
    final words = speechKeys(heard);
    if (words.length < 3) return const [];
    final spoken = _spoken ??= [for (final f in _folded) speechKeys(f)];
    final index = _spokenIndex ??= () {
      final map = <String, List<int>>{};
      for (var i = 0; i < spoken.length; i++) {
        for (final w in spoken[i].toSet()) {
          (map[w] ??= []).add(i);
        }
      }
      return map;
    }();

    // Words found in thousands of verses (من، الله، الذين) say little alone.
    final counts = <int, int>{};
    for (final w in words.toSet()) {
      final hits = index[w];
      if (hits == null || hits.length > 1500) continue;
      for (final i in hits) {
        counts[i] = (counts[i] ?? 0) + 1;
      }
    }
    final candidates = counts.entries.where((e) => e.value >= 2).toList()..sort((a, b) => b.value.compareTo(a.value));
    // A passage that starts at the end of one verse and runs into the next
    // shares its rarer words with the next one only, so the verse before each
    // candidate is tried too.
    final tried = <int>{
      for (final e in candidates.take(150)) ...[e.key, if (e.key > 0) e.key - 1],
    };

    final heardText = words.join(' ');
    final scored = <(int, double)>[];
    for (final i in tried) {
      final own = spoken[i];
      final window = [...own, if (i + 1 < spoken.length) ...spoken[i + 1]];
      // What was heard may start anywhere in the verse: each place where one
      // of its first words appears is tried, and the best alignment kept.
      final starts = <int>{
        for (var k = 0; k < window.length && k < own.length; k++)
          if (words.take(2).any((w) => wordsClose(w, window[k]))) k,
      };
      var matched = 0;
      var inOwn = 0;
      for (final start in starts.isEmpty ? const {0} : starts.take(4)) {
        final states = alignRecitation(window.sublist(start), heardText);
        final m = states.where((s) => s == WordState.correct).length;
        if (m > matched) {
          matched = m;
          inOwn = states.take(own.length - start).where((s) => s == WordState.correct).length;
        }
      }
      if (matched < 3 && matched < words.length) continue;
      if (matched < words.length * 0.45) continue;
      // Starting inside this verse counts most; covering it adds a little.
      scored.add((i, matched / words.length + inOwn / own.length / 4 + (inOwn > 0 ? 0.05 : 0)));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [
      for (final (i, _) in scored.take(limit))
        () {
          final p = fromAbsolute(i + 1);
          return QuranSearchHit(p, ayah(p.surah, p.ayah));
        }(),
    ];
  }

  /// Verse text with the doubled lam folded, for typed search: the mushaf
  /// writes الليل and الذي with one lam and a shadda (ٱلَّيۡل).
  List<String>? _searchable;

  List<List<String>>? _surahKeys;

  /// Each surah's name as words, without the article: "آل عمران" is
  /// ["ال", "عمران"] folded to ["عمران"] only where the article is a prefix.
  List<List<String>> get _keys => _surahKeys ??= [
    for (final s in surahs) [for (final w in normalizeArabic(s.name).split(' ')) _bare(w)],
  ];

  static String _bare(String word) => word.length > 3 && word.startsWith('ال') ? word.substring(2) : word;

  /// The surah a sentence names, by its name or a common other name
  /// ("ياسين", "تبارك"), wherever it stands in the sentence. The longest name
  /// wins, so "آل عمران" is not read as a word of something else. A name of a
  /// single letter (ق، ص، ن) only counts right after the word for surah.
  int? surahInText(String text, {Map<String, int> aliases = const {}, String surahWord = 'سوره'}) {
    final words = [
      for (final w in normalizeArabic(text).split(' '))
        if (w.isNotEmpty) _bare(w),
    ];
    int? best;
    var bestLength = 0;
    void tryName(List<String> name, int number) {
      final length = name.join(' ').length;
      if (length <= bestLength) return;
      for (var i = 0; i + name.length <= words.length; i++) {
        var same = true;
        for (var j = 0; j < name.length && same; j++) {
          same = words[i + j] == name[j];
        }
        if (!same) continue;
        if (length == 1 && (i == 0 || words[i - 1] != surahWord)) continue;
        best = number;
        bestLength = length;
        return;
      }
    }

    for (final (i, name) in _keys.indexed) {
      tryName(name, i + 1);
    }
    for (final MapEntry(:key, :value) in aliases.entries) {
      tryName([for (final w in normalizeArabic(key).split(' ')) _bare(w)], value);
    }
    return best;
  }

  /// Whether the text is exactly a surah's name or one of its other names.
  bool isSurahName(String text, {Map<String, int> aliases = const {}}) {
    final typed = [
      for (final w in normalizeArabic(text).split(' '))
        if (w.isNotEmpty) _bare(w),
    ].join(' ');
    if (typed.isEmpty) return false;
    if (_keys.any((k) => k.join(' ') == typed)) return true;
    return aliases.keys.any((a) => [for (final w in normalizeArabic(a).split(' ')) _bare(w)].join(' ') == typed);
  }

  /// Surahs whose name or number starts with what was typed, for the surah
  /// list's search box: "يس" finds Ya-Sin before any verse that has the
  /// letters. The name is matched as it is typed, with or without its "ال",
  /// from the first letters on: "الو" and "وا" both find Al-Waqi'ah.
  List<SurahInfo> surahsNamed(String query, {Map<String, int> aliases = const {}}) {
    final q = normalizeArabic(westernDigits(query)).trim().replaceFirst(RegExp('^سوره '), '');
    if (q.isEmpty) return const [];
    final number = int.tryParse(q);
    if (number != null) return number >= 1 && number <= 114 ? [surah(number)] : const [];
    final typed = [for (final w in q.split(' ')) _bare(w)].join(' ');
    // "الو": what follows the article, once there is at least one letter of it.
    final afterArticle = q.length > 2 && q.startsWith('ال') && !q.contains(' ') ? q.substring(2) : null;
    final exact = <int>{};
    final starts = <int>{};
    final words = <int>{};
    void check(String name, int n) {
      final raw = normalizeArabic(name);
      final bare = [for (final w in raw.split(' ')) _bare(w)].join(' ');
      if (bare == typed || raw == q) {
        exact.add(n);
      } else if (raw.startsWith(q) ||
          (typed.length >= 2 && bare.startsWith(typed)) ||
          (afterArticle != null && bare.startsWith(afterArticle))) {
        starts.add(n);
      } else if (q.length >= 2 &&
          raw.split(' ').any((w) => w.startsWith(q) || (typed.length >= 2 && _bare(w).startsWith(typed)))) {
        words.add(n);
      }
    }

    for (final s in surahs) {
      check(s.name, s.number);
    }
    for (final MapEntry(:key, :value) in aliases.entries) {
      if (q.length >= 2 || normalizeArabic(key) == q) check(key, value);
    }
    final order = [...exact, ...starts.difference(exact), ...words.difference(exact).difference(starts)];
    return [for (final n in order) surah(n)];
  }

  /// A match right after a one-letter prefix (و، ف، ب) still starts the word.
  static bool _prefixed(String text, String q) => RegExp('(^| )[وفب]${RegExp.escape(q)}').hasMatch(text);

  List<QuranSearchHit> search(String query, {int limit = 60}) {
    final q = skeleton(query).replaceAll('لل', 'ل');
    if (q.length < 2) return const [];
    final text = _searchable ??= [for (final f in _folded) f.replaceAll('لل', 'ل')];
    // Matches at the start of a word come first, so "يس" is not buried
    // under every verse that has "ليس" in it.
    final whole = <int>[];
    final starts = <int>[];
    final inside = <int>[];
    for (var i = 0; i < text.length && whole.length < limit; i++) {
      final at = text[i].indexOf(q);
      if (at < 0) continue;
      if (' ${text[i]} '.contains(' $q ')) {
        whole.add(i);
      } else if (text[i].contains(' $q') || at == 0 || _prefixed(text[i], q)) {
        starts.add(i);
      } else {
        inside.add(i);
      }
    }
    return [
      for (final i in [...whole, ...starts, ...inside].take(limit))
        QuranSearchHit(fromAbsolute(i + 1), ayah(fromAbsolute(i + 1).surah, fromAbsolute(i + 1).ayah)),
    ];
  }
}
