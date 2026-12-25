import 'package:rakatain/core/domain/arabic.dart';

enum WordState { pending, correct, missed }

/// A word as speech recognition and the mushaf can both be brought to: the
/// skeleton without alifs, with the mushaf's و-spellings (الصلوة، الزكوة،
/// الحيوة) folded to the spoken form, and the ي of a long vowel at the end
/// treated like any other.
String speechKey(String word) {
  // One lam with a shadda in the mushaf (ٱلَّيۡل), two when typed (الليل).
  var w = skeleton(word).replaceAll('لل', 'ل');
  // "الصلوة" and "الصلاة" meet once alifs are gone: صلوه and صله.
  if (w.length > 3 && w.endsWith('وه')) w = '${w.substring(0, w.length - 2)}ه';
  return w;
}

/// The words of a spoken passage, each as its [speechKey]. "يا أيها",
/// written as one word in the mushaf (يَٰٓأَيُّهَا), is joined the same way.
List<String> speechKeys(String text) {
  final keys = [
    for (final w in skeleton(text).split(' '))
      if (w.isNotEmpty) speechKey(w),
  ];
  final out = <String>[];
  for (var i = 0; i < keys.length; i++) {
    if (keys[i] == 'ي' && i + 1 < keys.length && keys[i + 1].startsWith('ي')) {
      out.add('ي${keys[++i]}');
    } else {
      out.add(keys[i]);
    }
  }
  return out;
}

/// Compares what speech recognition heard with the mushaf words, in order, with
/// a small look-ahead so one misheard word does not derail the rest. A word the
/// engine split in two ("يا أيها") is joined back before it is compared. This
/// checks memorization only; it never claims to assess pronunciation or tajweed.
List<WordState> alignRecitation(List<String> ayahWords, String heard) {
  final target = ayahWords.map(speechKey).toList();
  final spoken = speechKeys(heard);
  final result = List.filled(target.length, WordState.pending);
  var cursor = 0;
  for (var s = 0; s < spoken.length && cursor < target.length; s++) {
    final word = spoken[s];
    final joined = s + 1 < spoken.length ? '$word${spoken[s + 1]}' : null;
    for (var look = 0; look < 3 && cursor + look < target.length; look++) {
      final t = target[cursor + look];
      final single = wordsClose(word, t);
      final pair = !single && joined != null && wordsClose(joined, t);
      if (single || pair) {
        for (var skipped = 0; skipped < look; skipped++) {
          result[cursor + skipped] = WordState.missed;
        }
        result[cursor + look] = WordState.correct;
        cursor += look + 1;
        if (pair) s++;
        break;
      }
    }
  }
  return result;
}

/// Whether two spoken-form words are the same word heard imperfectly: equal,
/// or one letter off for words of four letters and more, two for long ones.
bool wordsClose(String a, String b) {
  if (a == b) return true;
  if (a.isEmpty || b.isEmpty) return false;
  final longer = a.length > b.length ? a.length : b.length;
  final allowed = longer >= 7 ? 2 : (longer >= 4 ? 1 : 0);
  if (allowed == 0 || (a.length - b.length).abs() > allowed) return false;
  return _distance(a, b, allowed) <= allowed;
}

/// Edit distance, given up once it passes [cap].
int _distance(String a, String b, int cap) {
  var prev = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final row = List<int>.filled(b.length + 1, 0)..[0] = i;
    var best = row[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final v = [prev[j] + 1, row[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
      row[j] = v;
      if (v < best) best = v;
    }
    if (best > cap) return cap + 1;
    prev = row;
  }
  return prev[b.length];
}
