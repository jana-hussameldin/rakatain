import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/recitation.dart';

/// A place in the mushaf.
typedef VersePlace = ({int surah, int ayah});

/// Words [from] to [to] of a message that are found, as one phrase, in [hits].
typedef VerseRun = ({int from, int to, String phrase, List<VersePlace> hits});

/// Finds which verses hold a phrase the reader typed from memory.
///
/// The mushaf's spelling differs from everyday writing in ways a reader
/// cannot be expected to know: alifs that are dropped or small, hamza on its
/// own, لكيلا written as one word where people write لكي لا. Both sides are
/// therefore reduced to a skeleton without vowel marks, alifs, hamzas or
/// spaces. A match must still begin and end on a word of the verse, so a few
/// letters that happen to occur inside longer words do not count.
class VerseLocator {
  VerseLocator(this._quran) {
    final quran = _quran;
    for (final surah in quran.surahs) {
      for (var a = 1; a <= surah.count; a++) {
        final buffer = StringBuffer();
        final starts = <int>{0};
        final ends = <int>{};
        final spoken = <String>[];
        for (final word in quran.ayah(surah.number, a).split(' ')) {
          final w = _spelled(word);
          if (w.isNotEmpty) spoken.add(w);
          final s = skeleton(word);
          if (s.isEmpty) continue;
          starts.add(buffer.length);
          buffer.write(s);
          ends.add(buffer.length);
        }
        _verses.add((surah: surah.number, ayah: a, text: buffer.toString(), starts: starts, ends: ends));
        _words.add(spoken);
      }
    }
  }

  final QuranData _quran;
  final _verses = <({int surah, int ayah, String text, Set<int> starts, Set<int> ends})>[];
  final _words = <List<String>>[];

  static const _clitics = ['وال', 'فال', 'بال', 'كال', 'لل', 'ال', 'و', 'ف', 'ب', 'ل', 'ك'];

  /// A word with its letters kept, alifs included, and its vowel marks,
  /// hamza seats and leading article or preposition removed: الشهداء and
  /// ٱلشُّهَدَآءِ both become شهدا. Unlike [skeleton] it keeps شهداء apart from شهد.
  static String _spelled(String word) {
    final w = word
        .replaceAll(_marks, '')
        .replaceAll('ٱ', 'ا')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ء', '')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(_notLetter, '');
    for (final c in _clitics) {
      if (w.length - c.length >= 3 && w.startsWith(c)) return w.substring(c.length);
    }
    return w;
  }

  /// Verses holding a word built on [word]: the word itself or with a short
  /// ending (النوم finds نوم and نومكم). For "what does the Quran say about".
  List<VersePlace> findWord(String word) {
    final stem = _spelled(word);
    if (stem.length < 3) return const [];
    final out = <VersePlace>[];
    for (var i = 0; i < _verses.length; i++) {
      if (_words[i].any((w) => w.startsWith(stem) && w.length - stem.length <= 2)) {
        out.add((surah: _verses[i].surah, ayah: _verses[i].ayah));
      }
    }
    return out;
  }

  /// How often a word built on [word] occurs in the mushaf, counting every
  /// occurrence, with the verses that hold it.
  ({int times, List<VersePlace> verses}) countWord(String word) {
    final stem = _spelled(word);
    if (stem.length < 3) return (times: 0, verses: const []);
    var times = 0;
    final verses = <VersePlace>[];
    for (var i = 0; i < _verses.length; i++) {
      final n = _words[i].where((w) => w.startsWith(stem) && w.length - stem.length <= 2).length;
      if (n == 0) continue;
      times += n;
      verses.add((surah: _verses[i].surah, ayah: _verses[i].ayah));
    }
    return (times: times, verses: verses);
  }

  static final _marks = RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640\u200C\u200D]');
  static final _notLetter = RegExp('[^\u0621-\u064A]');

  /// Letters only, with the spellings that vary between the mushaf and
  /// everyday writing folded together, word by word: ى is dropped like an alif
  /// (آتاكم is ءاتىٰكم in the mushaf).
  static String skeleton(String text) => text.split(RegExp(r'\s+')).map(_word).join();

  /// Words that end in ى but are commonly typed with ي.
  static const _typedWithYa = {'علي', 'الي', 'إلي', 'حتي', 'متي', 'لدي', 'عسي', 'بلي', 'موسي', 'عيسي', 'يحيي', 'هدي'};

  static String _word(String word) {
    final bare = word.replaceAll(_marks, '');
    final typed = _typedWithYa.contains(bare) ? '${bare.substring(0, bare.length - 1)}ى' : bare;
    return typed
        .replaceAll('ٱ', '')
        .replaceAll(RegExp('[اأإآءٰى]'), '')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(_notLetter, '')
        // The mushaf writes الليل and الذي with one lam and a shadda (ٱلَّيۡل،
        // ٱلَّذِي); typed, the lam is doubled.
        .replaceAll('لل', 'ل');
  }

  /// The stretches of a message that are Quran text, left to right: at each
  /// word the longest run of at least [minWords] words found in one verse is
  /// taken, so "يا ايها المتزمل قم الليل الا قليلا في انهي سورة" gives 73:1
  /// and 73:2 and leaves the question words out.
  List<VerseRun> runs(String message, {int minWords = 2, int minLetters = 7}) {
    final words = message
        .replaceAll(RegExp('[«»"“”؟?!.,،:؛()]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(40)
        .toList();
    final out = <VerseRun>[];
    var i = 0;
    while (i < words.length) {
      VerseRun? best;
      for (var j = words.length; j >= i + minWords; j--) {
        final phrase = words.sublist(i, j).join(' ');
        final hits = find(phrase, minLetters: minLetters);
        if (hits.isNotEmpty) {
          best = (from: i, to: j, phrase: phrase, hits: hits);
          break;
        }
      }
      if (best == null) {
        i++;
      } else {
        out.add(best);
        i = best.to;
      }
    }
    return out;
  }

  /// The verse a phrase was most likely meant to be, when it was typed or
  /// heard with a slip ("يا ايها المتزمل"): the candidates the recitation
  /// index finds, kept only if nearly every word of the phrase is close to a
  /// word of the verse. Null rather than a guess.
  VersePlace? closest(String phrase, {double share = 0.75}) {
    final keys = speechKeys(phrase).where((k) => k.length >= 2).toList();
    if (keys.length == 2) return _closestPair(keys);
    if (keys.length < 3) return null;
    VersePlace? best;
    var bestShare = 0.0;
    for (final hit in _quran.identify(phrase, limit: 5)) {
      final verse = speechKeys(_quran.ayah(hit.position.surah, hit.position.ayah));
      final next = hit.position.ayah < _quran.surah(hit.position.surah).count
          ? speechKeys(_quran.ayah(hit.position.surah, hit.position.ayah + 1))
          : const <String>[];
      final words = [...verse, ...next];
      final close = keys.where((k) => words.any((w) => wordsClose(k, w))).length / keys.length;
      if (close > bestShare) {
        bestShare = close;
        best = (surah: hit.position.surah, ayah: hit.position.ayah);
      }
    }
    return bestShare >= share ? best : null;
  }

  /// Two words typed from memory: the one verse where they stand side by side,
  /// each close to what was typed. More than one such verse is no answer.
  VersePlace? _closestPair(List<String> keys) {
    VersePlace? found;
    for (final surah in _quran.surahs) {
      for (var a = 1; a <= surah.count; a++) {
        final words = speechKeys(_quran.ayah(surah.number, a));
        for (var k = 0; k + 1 < words.length; k++) {
          if (wordsClose(keys[0], words[k]) && wordsClose(keys[1], words[k + 1])) {
            if (found != null) return null;
            found = (surah: surah.number, ayah: a);
            break;
          }
        }
      }
    }
    return found;
  }

  /// Every verse holding [phrase] as whole words, in mushaf order. Empty when
  /// the phrase is too short to say anything.
  List<VersePlace> find(String phrase, {int minLetters = 3}) {
    final q = skeleton(phrase);
    if (q.length < minLetters) return const [];
    final out = <VersePlace>[];
    for (final v in _verses) {
      var from = v.text.indexOf(q);
      while (from >= 0) {
        if (v.starts.contains(from) && v.ends.contains(from + q.length)) {
          out.add((surah: v.surah, ayah: v.ayah));
          break;
        }
        from = v.text.indexOf(q, from + 1);
      }
    }
    return out;
  }
}
