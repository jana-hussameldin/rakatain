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

/// Words that ask for a dua or dhikr: "دعاء ...", "أذكار ...", "أقول إيه ...".
const rafiqDuaRequest = {'دعاء', 'الدعاء', 'ادعيه', 'دعا', 'ذكر', 'اذكار', 'ادعي', 'اقول'};

/// Study and exams, after [rafiqStem].
const rafiqStudyWords = {
  'مذاكره',
  'ذاكر',
  'اذاكر',
  'دراسه',
  'مدرسه',
  'جامعه',
  'حفظ',
  'فهم',
  'علم',
  'امتحان',
  'امتحانات',
  'امتحاني',
  'اختبار',
  'اختبارات',
  'تعلم',
};

/// Everyday words for situations whose dua topic is named differently.
const rafiqSynonyms = {
  'كرب': 'ضيق',
  'هم': 'ضيق',
  'قلق': 'خوف',
  'رعب': 'خوف',
  'طعام': 'اكل',
  'اكلت': 'اكل',
  'تعبان': 'مرض',
  'مرضت': 'مرض',
  'شفاء': 'مرض',
  'مسافر': 'سفر',
  'نمت': 'نوم',
  'زعلان': 'حزن',
  'زعلانه': 'حزن',
  'ابويا': 'والدين',
  'امي': 'والدين',
  'ابي': 'والدين',
};

/// A normalised word without its leading article or prepositions: للمذاكره
/// and المذاكره both become مذاكره.
String rafiqStem(String word) {
  for (final prefix in const ['وبال', 'وال', 'بال', 'فال', 'كال', 'لل', 'ال']) {
    if (word.startsWith(prefix) && word.length - prefix.length >= 3) return word.substring(prefix.length);
  }
  if (word.length >= 4 && (word.startsWith('ل') || word.startsWith('ب') || word.startsWith('و'))) {
    return word.substring(1);
  }
  return word;
}

/// Words that ask where something is in the Quran.
const rafiqWhereWords = {
  'سور',
  'سوره',
  'ايات',
  'ايه',
  'اين',
  'فين',
  'ذكر',
  'ذكرت',
  'اتذكر',
  'مذكور',
  'وردت',
  'ورد',
  'جت',
  'جاءت',
  'تتكلم',
  'بتتكلم',
};

/// Words that introduce a quoted verse: "ورد قوله ..."، "آية ...".
const rafiqVerseCues = {
  'قول',
  'قوله',
  'تعالي',
  'الايه',
  'ايه',
  'ايات',
  'الايات',
  'كلمه',
  'جمله',
  'ورد',
  'وردت',
  'تقول',
  'بتقول',
  'يقول',
  'اللي',
};

/// Question words around a quoted verse, dropped before it is looked up.
const rafiqVerseFiller = {
  'في',
  'فين',
  'اين',
  'اي',
  'سوره',
  'السوره',
  'هي',
  'دي',
  'ده',
  'موجوده',
  'موجود',
  'مكتوبه',
  'فيها',
  'رقم',
  'كام',
};

/// Words that ask what the Quran or Sunnah says about something.
const rafiqTopicCues = {
  'عن',
  'بتتكلم',
  'بيتكلم',
  'تتكلم',
  'يتكلم',
  'ايات',
  'الايات',
  'احاديث',
  'الاحاديث',
  'حديث',
  'موضوع',
  'فضل',
};

/// Question words around a topic, dropped before it is looked up.
const rafiqTopicFiller = {
  'ايه',
  'ما',
  'ماذا',
  'هو',
  'قال',
  'يقول',
  'بيقول',
  'القران',
  'السنه',
  'النبي',
  'الرسول',
  'اللي',
  'عايز',
  'عايزه',
  'اعرف',
  'عرفني',
  'كل',
  'وردت',
  'ورد',
};
