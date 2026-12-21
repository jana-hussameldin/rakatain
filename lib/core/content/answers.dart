import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';

/// A word as the indexes compare it: without its definite article. "الصبر" and
/// "صبر" are the same word to a search.
String bareWord(String word) =>
    word.length > 3 && word.startsWith('\u0627\u0644') ? word.substring(2) : word;

/// A subject with hand-picked verses, checked against the mushaf when the
/// index was built. Keys are matched against the question after folding.
class VerseSubject {
  VerseSubject(this.title, List<String> keys, this.verses, {this.go = const []})
    : keys = [for (final k in keys) normalizeArabic(k)];

  factory VerseSubject.fromJson(Json j) => VerseSubject(
    j['title'] as String,
    (j['keys'] as List).cast<String>(),
    [for (final v in (j['verses'] as List).cast<Json>()) (v['s'] as int, v['a'] as int, (v['b'] ?? v['a']) as int)],
    go: [for (final g in (j['go'] as List? ?? const []).cast<List<dynamic>>()) (g[0] as String, g[1] as String)],
  );

  final String title;
  final List<String> keys;
  final List<(int surah, int from, int to)> verses;

  /// Places in the app that act on this subject, as route and label.
  final List<(String route, String label)> go;
}

class LocalAnswer {
  const LocalAnswer({
    required this.verses,
    required this.hadith,
    this.subject,
    this.subjectKeyLength = 0,
    this.subjectKeys = 0,
    this.terms = const [],
    this.go = const [],
    this.wantsHabit = false,
  });

  /// Set when the verses come from the curated index rather than a word search.
  final String? subject;

  /// How strong the subject hit was: the length of the longest key that matched
  /// and how many of the subject's keys matched at all. Rafiq shows a subject
  /// answer only when this says the match was not a coincidence.
  final int subjectKeyLength;
  final int subjectKeys;
  final List<(int surah, int from, int to)> verses;
  final List<String> hadith;

  /// The words searched for, shown when the verses come from a word search.
  final List<String> terms;

  final List<(String route, String label)> go;

  /// The question asks to keep at something, so building a habit is offered.
  final bool wantsHabit;

  bool get isEmpty => verses.isEmpty && hadith.isEmpty;
}

/// Answers free questions on the device from the bundled sources only:
/// curated subjects first, then sound hadith, then the mushaf's own words.
/// Every verse returned is a reference; the text is always read from the mushaf.
class LocalAnswerer {
  /// [soundHadith] maps ids to text and must already exclude weak narrations.
  /// [filler] lists request words (open, show, verse, about...) that carry no
  /// subject; it ships with the content so wording can change without a build.
  LocalAnswerer({
    required this.subjects,
    required this.quran,
    required Map<String, String> soundHadith,
    required List<String> filler,
    List<String> commit = const [],
  }) : _hadithText = soundHadith.map((id, text) => MapEntry(id, normalizeArabic(text))),
       _filler = {for (final w in filler) normalizeArabic(w)},
       _commit = {for (final w in commit) normalizeArabic(w)};

  final List<VerseSubject> subjects;
  final QuranData quran;
  final Map<String, String> _hadithText;
  final Set<String> _filler;
  final Set<String> _commit;
  List<List<String>>? _ayahWords;

  static String _bare(String word) => bareWord(word);

  /// Gives the answerer a word index that was built off the UI isolate at
  /// startup, so the first local search does not build it while the reader
  /// waits.
  void primeMushafIndex(List<List<String>> words) {
    _ayahWords = words;
  }

  LocalAnswer answer(String question) {
    final text = normalizeArabic(question);
    final padded = ' $text ';
    final wantsHabit = text.split(' ').any((w) => _commit.contains(w) || _commit.contains(_bare(w)));
    final terms = [
      for (final w in text.split(' '))
        if (w.length >= 2 && !_filler.contains(w) && !_commit.contains(w)) w,
    ];
    if (terms.isEmpty) return const LocalAnswer(verses: [], hadith: []);

    VerseSubject? best;
    var bestScore = 0;
    var bestKeys = 0;
    for (final s in subjects) {
      var matched = 0;
      var longest = 0;
      for (final key in s.keys) {
        final hit =
            padded.contains(' $key ') ||
            terms.any((t) {
              final word = _bare(t);
              final stem = _bare(key);
              // Also forgive a clipped ending: "الصلا" still means prayer.
              return word == stem ||
                  (stem.length >= 3 && word.startsWith(stem)) ||
                  (word.length >= 3 && stem.startsWith(word) && stem.length - word.length <= 1);
            });
        if (hit) {
          matched++;
          if (key.length > longest) longest = key.length;
        }
      }
      if (matched > 0 && longest > bestScore) {
        best = s;
        bestScore = longest;
        bestKeys = matched;
      }
    }

    // A subject's keys are alternatives, so any of them is a hit. The reader's
    // own words are not: "أفضل روتين صباحي" must not return a hadith that only
    // shares the word أفضل.
    final hadithIds = best == null ? _searchHadith(terms, every: true) : _searchHadith(best.keys);
    if (best != null) {
      return LocalAnswer(
        subject: best.title,
        subjectKeyLength: bestScore,
        subjectKeys: bestKeys,
        verses: best.verses.take(3).toList(),
        hadith: hadithIds,
        go: best.go,
        wantsHabit: wantsHabit,
      );
    }
    return LocalAnswer(verses: _searchMushaf(terms), hadith: hadithIds, terms: terms, wantsHabit: wantsHabit);
  }

  List<String> _searchHadith(List<String> words, {bool every = false}) {
    final stems = {for (final w in words) _bare(w)}.where((w) => w.length >= 3).toList();
    if (stems.isEmpty) return const [];
    final ranked = <(String, int)>[];
    for (final MapEntry(key: id, value: body) in _hadithText.entries) {
      final score = stems.where(body.contains).length;
      if (score > 0 && (!every || score == stems.length)) ranked.add((id, score));
    }
    ranked.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final r in ranked.take(2)) r.$1];
  }

  /// Verses where every searched word appears, shortest first so the match is
  /// easy to see. Words are compared without their article.
  List<(int, int, int)> _searchMushaf(List<String> terms) {
    final stems = {for (final t in terms) _bare(t)}.where((t) => t.length >= 3).toList();
    if (stems.isEmpty) return const [];
    final words = _ayahWords ??= [
      for (final s in quran.surahs)
        for (var a = 1; a <= s.count; a++)
          [for (final w in normalizeArabic(quran.ayah(s.number, a)).split(' ')) _bare(w)],
    ];
    final hits = <(int, int, int)>[];
    var index = 0;
    for (final s in quran.surahs) {
      for (var a = 1; a <= s.count; a++, index++) {
        final ayah = words[index];
        bool has(String stem) => ayah.any((w) => w == stem || (w.startsWith(stem) && w.length - stem.length <= 2));
        if (stems.every(has)) hits.add((s.number, a, ayah.length));
      }
    }
    hits.sort((x, y) => x.$3.compareTo(y.$3));
    return [for (final h in hits.take(3)) (h.$1, h.$2, h.$2)];
  }
}
