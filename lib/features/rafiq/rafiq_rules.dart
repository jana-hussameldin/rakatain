import 'package:rakatain/core/content/answers.dart';
import 'package:rakatain/core/domain/arabic.dart';

/// The question shapes that ask for an explanation rather than a list of
/// verses: ليه، إزاي، هل، حكم، يجوز، معنى، ما رأي، اشرحلي. A question in one of
/// these forms with no curated subject goes to the model even when a word
/// search found something, because a word match is not an answer to "why".
const _forms = ['ليه', 'ازاي', 'هل', 'حكم', 'يجوز', 'معني'];
const _phrases = ['ما راي', 'اشرحلي'];

bool rafiqAsksQuestion(String text) {
  final folded = normalizeArabic(text);
  if (folded.split(' ').any(_forms.contains)) return true;
  return _phrases.any(folded.contains);
}

/// Whether a device answer is strong enough to be shown as the answer, rather
/// than offered after the model had its turn.
bool rafiqConfident(LocalAnswer answer) {
  // A subject hit counts when the key that matched is a real word of four
  // letters or more, or when two of the subject's keys matched at once.
  if (answer.subject != null) return answer.subjectKeyLength >= 4 || answer.subjectKeys >= 2;
  final stems = {for (final term in answer.terms) bareWord(term)}.where((stem) => stem.length >= 3).length;
  if (stems < 2) return false;
  // A mushaf search only returns the three shortest verses that hold every
  // term, so a hit is already the tightest match there is.
  return answer.verses.isNotEmpty || answer.hadith.isNotEmpty;
}
