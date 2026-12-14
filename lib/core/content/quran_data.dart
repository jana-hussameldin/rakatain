import 'dart:math';

import 'package:rakatain/core/domain/arabic.dart';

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
        SurahInfo(
          s['n'] as int,
          s['name'] as String,
          s['type'] as String,
          [for (final a in s['ayahs'] as List) forQuranFont(a as String)],
        ),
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

  List<Set<String>>? _pairs;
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
  List<bool> sharedWords(AyahPosition a, AyahPosition b) =>
      sharedWordsOf(ayah(a.surah, a.ayah), ayah(b.surah, b.ayah));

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

  /// Verses that best match words heard from a recitation, best first. Pairs
  /// of neighbouring words are compared, so word order matters and common
  /// single words do not dominate.
  List<QuranSearchHit> identify(String heard, {int limit = 5}) {
    final words = skeleton(heard).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.length < 3) return const [];
    final heardPairs = {for (var i = 0; i < words.length - 1; i++) '${words[i]} ${words[i + 1]}'};
    final pairs = _pairs ??= [
      for (final f in _folded)
        () {
          final w = f.split(' ');
          return {for (var i = 0; i < w.length - 1; i++) '${w[i]} ${w[i + 1]}'};
        }(),
    ];
    final scored = <(int, double)>[];
    for (var i = 0; i < pairs.length; i++) {
      if (pairs[i].isEmpty) continue;
      final hits = heardPairs.where(pairs[i].contains).length;
      if (hits >= 2) scored.add((i, hits / heardPairs.length + hits / pairs[i].length / 4));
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

  List<QuranSearchHit> search(String query, {int limit = 60}) {
    final q = skeleton(query);
    if (q.length < 2) return const [];
    final hits = <QuranSearchHit>[];
    for (var i = 0; i < _folded.length && hits.length < limit; i++) {
      if (_folded[i].contains(q)) {
        final p = fromAbsolute(i + 1);
        hits.add(QuranSearchHit(p, ayah(p.surah, p.ayah)));
      }
    }
    return hits;
  }
}
