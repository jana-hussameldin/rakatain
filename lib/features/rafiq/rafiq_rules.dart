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

/// Greetings, thanks and small talk. A word search would answer "صباح الخير"
/// with any hadith that holds the word خير, so these never go to it.
const _greetings = [
  'صباح الخير',
  'صباح النور',
  'مساء الخير',
  'مساء النور',
  'السلام عليكم',
  'اهلا',
  'هاي',
  'ازيك',
  'عامل ايه',
  'عامله ايه',
  'شكرا',
  'جزاك الله',
  'تسلم',
];

bool rafiqGreeting(String text) {
  final folded = normalizeArabic(text);
  return folded.split(' ').length <= 5 && _greetings.any(folded.contains);
}

/// A message about the reader's own day or a request for advice: "ماذا أفعل
/// اليوم"، "عندي امتحان"، "انصحني". These want a conversation, not a list of
/// texts that happen to share a word.
const _personal = [
  'ماذا',
  'لماذا',
  'كيف',
  'ايه',
  'اعمل',
  'افعل',
  'انصحني',
  'نصيحه',
  'عايز',
  'عايزه',
  'عاوز',
  'محتاج',
  'محتاجه',
  'انا',
  'عندي',
  'حاسس',
  'حاسه',
];

bool rafiqConversational(String text) {
  if (rafiqGreeting(text)) return true;
  final words = normalizeArabic(text).split(' ');
  if (words.any(_personal.contains)) return true;
  // "دعاء للمذاكرة" asks for one particular dua. The curated subject on dua in
  // general would match its first word and miss the point of the rest.
  const asksFor = ['دعاء', 'الدعاء', 'ادعيه', 'ذكر', 'اذكار'];
  return words.length >= 2 && asksFor.contains(words.first);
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
