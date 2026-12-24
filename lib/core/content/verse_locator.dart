import 'package:rakatain/core/content/quran_data.dart';

/// A place in the mushaf.
typedef VersePlace = ({int surah, int ayah});

/// Finds which verses hold a phrase the reader typed from memory.
///
/// The mushaf's spelling differs from everyday writing in ways a reader
/// cannot be expected to know: alifs that are dropped or small, hamza on its
/// own, لكيلا written as one word where people write لكي لا. Both sides are
/// therefore reduced to a skeleton without vowel marks, alifs, hamzas or
/// spaces. A match must still begin and end on a word of the verse, so a few
/// letters that happen to occur inside longer words do not count.
class VerseLocator {
  VerseLocator(QuranData quran) {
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
        .replaceAll(_notLetter, '');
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
