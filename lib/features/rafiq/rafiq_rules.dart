import 'package:rakatain/core/content/answers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/verse_locator.dart';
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

/// Words that ask what a verse means.
const rafiqTafsirCues = {'تفسير', 'فسر', 'فسرلي', 'فسري', 'اشرح', 'اشرحلي', 'اشرحي', 'شرح', 'معني', 'معنا', 'يعني'};

bool rafiqAsksTafsir(String text) => normalizeArabic(text).split(' ').any(rafiqTafsirCues.contains);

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
  'اللهم',
  'يارب',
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
  'قولي',
  'قلي',
  'معلومات',
  'احكيلي',
  'اشرحلي',
};

/// Words that ask for a story outright: "احكيلي قصة يوسف".
const rafiqStoryCues = {'قصه', 'قصص', 'احكي', 'احكيلي', 'احكيلنا', 'حكايه', 'حكايات', 'سيره', 'حياه'};

/// Words that point to a person in a short question: "سيدنا موسى"، "مين
/// لقمان". They count only in a few words, so "ماذا قال النبي محمد عن الصبر"
/// stays a topic question.
const rafiqWhoCues = {'مين', 'نبي', 'النبي', 'سيدنا', 'سيدتنا', 'معلومات', 'عرفني', 'كلمني'};

/// Words that make a name question a question of where, which the mentions
/// list answers instead of the story.
const rafiqWhereOnly = {'اين', 'فين', 'ذكر', 'ذكرت', 'اتذكر', 'وردت', 'ورد', 'مواضع', 'مذكور'};

/// "عليه السلام" and the greeting hold the divine name السلام without asking
/// about it, so they are taken out before a divine name is looked for.
final _peaceFormula = RegExp('(?:و?(?:عليه|عليها|عليهما|عليهم|عليكم) ?ال?سلام)|(?:ال?سلام عليكم)');

String rafiqWithoutPeace(String text) => normalizeArabic(text).replaceAll(_peaceFormula, ' ');

const _nameWords = {'اسم', 'اسمي', 'اسامي', 'اسما', 'نسمي', 'اسميه', 'اسميها', 'سمي', 'تسميه', 'نسميها', 'نسميه'};
const _girlWords = {
  'بنت',
  'بنتي',
  'بنات',
  'بناتي',
  'بنوته',
  'مولوده',
  'بيبي',
  'بنوتي',
  'انثي',
  'البنت',
  'لبنتي',
  'للبنات',
};
const _boyWords = {'ولد', 'ابني', 'ولاد', 'اولاد', 'صبي', 'مولود', 'الولد', 'لابني', 'للاولاد'};

/// Who a naming question is for: "اسمي بنتي إيه" asks for girls' names,
/// "اسم لابني" for boys', "أسماء مواليد" for both. Null when it is not one.
({bool girls, bool boys})? rafiqNamingRequest(String text) {
  final words = normalizeArabic(text).split(' ');
  final stems = {...words, for (final w in words) rafiqStem(w)};
  if (!stems.any(_nameWords.contains)) return null;
  // "أسماء الله"، "أسماء بنات النبي": a question about names, not for a child.
  if (stems.any(const {'الله', 'النبي', 'نبي', 'الرسول', 'رسول', 'سيدنا', 'سوره'}.contains)) return null;
  final girls = stems.any(_girlWords.contains);
  final boys = stems.any(_boyWords.contains);
  if (!girls && !boys && !stems.any(const {'مواليد', 'طفل', 'طفلي', 'مولود', 'بيبي'}.contains)) return null;
  return (girls: girls || !boys, boys: boys || !girls);
}

/// Words that ask about a surah rather than to open it: "معلومات عن سورة
/// الفجر"، "سبب نزول سورة عبس".
const rafiqSurahAbout = {
  'معلومات',
  'عن',
  'عرفني',
  'قولي',
  'قلي',
  'اعرف',
  'سبب',
  'اسباب',
  'نزول',
  'نزلت',
  'تتكلم',
  'بتتكلم',
  'موضوع',
  'قصه',
  'حكايه',
  'فضل',
  'مكيه',
  'مدنيه',
  'كام',
  'عدد',
  'ترتيب',
  'اشرح',
  'اشرحلي',
  'احكيلي',
};

/// Whether the reader asks for the occasion of revelation.
bool rafiqAsksOccasion(String text) {
  final folded = normalizeArabic(text);
  return folded.contains('نزول') || folded.contains('نزلت');
}

/// Zakat questions with figures to work out: "احسبلي زكاة الذهب"، "نصاب
/// الذهب كام". ذكاه is the common misspelling.
bool rafiqZakatRequest(String text) {
  final folded = normalizeArabic(text);
  if (folded.contains('فطر')) return false;
  return RegExp('(?:^| )[وب]?(?:ال)?[زذ]كاه').hasMatch(folded) || folded.contains('نصاب');
}

const _routineCues = [
  'روتين',
  'ابدا يومي',
  'ابدا اليوم',
  'ابدا نهاري',
  'ابدا صباحي',
  'بدايه يومي',
  'بدايه اليوم',
  'يومي ازاي',
  'ارتب يومي',
  'انظم يومي',
  'انهي يومي',
  'اختم يومي',
];
const _nightCues = ['مسائي', 'ليلي', 'بالليل', 'النوم', 'انام', 'انهي', 'اختم', 'اخلص', 'المسا'];

/// "أفضل روتين صباحي"، "أبدأ يومي إزاي": the morning or the night routine.
String? rafiqRoutine(String text) {
  final folded = normalizeArabic(text);
  final words = folded.split(' ').toSet();
  final starts =
      words.any(const {'ابدا', 'ابتدي', 'بدايه', 'اخلص', 'انهي', 'اختم'}.contains) &&
      words.any(const {'يومي', 'اليوم', 'نهاري', 'صباحي', 'الصبح', 'يوم'}.contains);
  if (!starts && !_routineCues.any(folded.contains)) return null;
  return _nightCues.any(folded.contains) ? 'night' : 'morning';
}

/// "كيف أصلي قيام الليل"، "إزاي أتوضأ": a question about how to do something
/// wants steps, which the verses of its subject do not give. The model answers
/// it first; the subject's verses are the fallback.
bool rafiqAsksHow(String text) {
  final words = normalizeArabic(text).split(' ');
  return words.any(const {'كيف', 'ازاي', 'كيفيه', 'طريقه', 'خطوات', 'ازاى'}.contains);
}

const _detailWords = {
  'كام',
  'عدد',
  'ركعات',
  'ركعه',
  'اقرا',
  'خطوات',
  'صفه',
  'طريقه',
  'وقت',
  'وقتها',
  'امتي',
  'اعمل',
  'شروط',
  'اقول',
  'ايه',
  'مده',
};

/// The worship guide a question asks for ("إزاي أصلي قيام الليل"، "كام ركعة
/// الضحى"، "صلاة الاستخارة"): the entry whose cue is longest in the question,
/// when the question asks how, how many, when, or names the worship alone.
Map<String, dynamic>? rafiqHowto(String text, List<Map<String, dynamic>> entries) {
  final folded = ' ${normalizeArabic(text)} ';
  final words = folded.trim().split(' ');
  // "دعاء السفر" asks for a dua, which the situation duas answer.
  if (words.any(const {'دعاء', 'دعا', 'ادعيه', 'اذكار'}.contains) &&
      !folded.contains('اذان') &&
      !folded.contains('بعد الصلاه')) {
    return null;
  }
  final asks = rafiqAsksHow(text) || words.any(_detailWords.contains) || words.length <= 3;
  if (!asks) return null;
  Map<String, dynamic>? best;
  var length = 0;
  // A general entry ("إزاي أصلي") answers only when no particular prayer is
  // named, so "إزاي أصلي الاستخارة" is the istikhara.
  final ordered = [
    for (final e in entries)
      if (e['general'] != true) e,
    for (final e in entries)
      if (e['general'] == true) e,
  ];
  for (final entry in ordered) {
    if (best != null && entry['general'] == true) break;
    for (final cue in (entry['cues'] as List).cast<String>()) {
      final key = normalizeArabic(cue);
      if (key.length > length && folded.contains(' $key ')) {
        best = entry;
        length = key.length;
      }
    }
  }
  return best;
}

const _missedPoint = [
  'مش ده قصدي',
  'مش دا قصدي',
  'مش دى قصدي',
  'مش دي قصدي',
  'مش قصدي',
  'ليس هذا قصدي',
  'ليس قصدي',
  'لم اقصد',
  'ماقصدتش',
  'مقصدتش',
  'مش ده اللي اقصده',
  'مش دا اللي اقصده',
  'مش ده اللي سالت عليه',
  'مش دا اللي سالت عليه',
  'مش دي الاجابه',
  'الاجابه غلط',
  'اجابه غلط',
  'اجابتك غلط',
  'رد غلط',
  'مش كده',
  'لا مش كده',
  'غلط يا رفيق',
];

/// "That is not what I meant": the last answer missed, so the next one must
/// differ rather than repeat it.
bool rafiqMissedPoint(String text) {
  final t = normalizeArabic(text);
  if (t.split(' ').length > 9) return false;
  return _missedPoint.any((p) => t.contains(normalizeArabic(p)));
}

const _qiyamWords = [
  'قيام الليل',
  'قيام الليله',
  'اقوم الليل',
  'نقوم الليل',
  'يقوم الليل',
  'التهجد',
  'اتهجد',
  'القيام',
  'الوتر',
];

const _numberWords = {
  'ركعه': 1,
  'ركعتين': 2,
  'ركعتان': 2,
  'عشر': 10,
  'عشره': 10,
  'مية': 100,
  'ميه': 100,
  'مائه': 100,
  'مايه': 100,
  'مئه': 100,
  'خمسميه': 500,
  'خمسمائه': 500,
  'خمسمايه': 500,
  'خمسمية': 500,
  'الف': 1000,
};

/// A question about tonight's night prayer, with the rak'ahs and verses it
/// names, if any: "عايز اقوم الليل بالف اية", "قيام الليل ٨ ركعات".
({int? rakaat, int? verses})? rafiqQiyamAsk(String text) {
  final latin = text.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x0660}');
  final t = normalizeArabic(latin);
  if (!_qiyamWords.any((w) => t.contains(normalizeArabic(w)))) return null;
  int? rakaat;
  int? verses;
  final words = t.split(' ');
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final next = i + 1 < words.length ? words[i + 1] : '';
    final digits = int.tryParse(w.startsWith('ب') ? w.substring(1) : w);
    final named = _numberWords[w.startsWith('ب') && _numberWords.containsKey(w.substring(1)) ? w.substring(1) : w];
    if (w.contains('ركع') && named != null) {
      rakaat = named;
      continue;
    }
    final n = digits ?? named;
    if (n == null) continue;
    if (next.contains('ركع')) {
      rakaat = n;
    } else if (next.startsWith('اي') || next.startsWith('آي') || next.contains('ايات')) {
      verses = n;
    }
  }
  return (rakaat: rakaat, verses: verses);
}

const _shareWords = {
  'ستوري',
  'استوري',
  'الستوري',
  'حاله',
  'الحاله',
  'بوست',
  'انزلها',
  'انزله',
  'انشرها',
  'اشاركها',
  'كابشن',
  'بايو',
  'اكتبها',
  'انزل',
};

/// "عايز آية أنزلها ستوري": a verse to share. Returns the words left once the
/// request itself is taken out (the subject, if any), or null when the
/// message is not such a request.
List<String>? rafiqShareAsk(String text) {
  final words = normalizeArabic(text.replaceAll(RegExp('[؟?!.,،:]'), ' ')).split(' ').where((w) => w.isNotEmpty);
  if (!words.any(_shareWords.contains)) return null;
  const filler = {
    'عايز',
    'عاوز',
    'عايزه',
    'اريد',
    'ممكن',
    'ايه',
    'ايات',
    'الايه',
    'حديث',
    'دعاء',
    'جمله',
    'كلام',
    'حلوه',
    'حلو',
    'جميله',
    'عن',
    'في',
    'علي',
    'ل',
    'او',
    'و',
    'اقدر',
    'انا',
    'يا',
    'رفيق',
    'قصيره',
    'هاتلي',
    'هات',
    'ابعتلي',
    'اديني',
    'قولي',
    'حاجه',
    'ليا',
    'لي',
    'بتاعتي',
    'النهارده',
    'دي',
    'ده',
  };
  return [
    for (final w in words)
      if (!_shareWords.contains(w) && !filler.contains(w) && w.length >= 3) w,
  ];
}

/// "عايز دعاء" with nothing after it: a dua for something not yet named.
bool rafiqBareDuaAsk(String text) {
  final words = normalizeArabic(text).split(' ').where((w) => w.isNotEmpty).toList();
  if (!words.any(const {'دعاء', 'دعا', 'ادعيه'}.contains)) return false;
  const filler = {
    'عايز',
    'عاوز',
    'عايزه',
    'اريد',
    'ممكن',
    'هات',
    'هاتلي',
    'قولي',
    'ابعتلي',
    'يا',
    'رفيق',
    'لو',
    'سمحت',
    'حلو',
  };
  return words.every((w) => filler.contains(w) || const {'دعاء', 'دعا', 'ادعيه'}.contains(w));
}

/// "عندي سؤال فقهي" with no question yet.
bool rafiqBareFiqhAsk(String text) {
  final words = normalizeArabic(text).split(' ').where((w) => w.isNotEmpty).toList();
  if (words.length > 5) return false;
  return words.any(const {'فقهي', 'فقه', 'فتوي', 'حكم'}.contains) &&
      words.every(
        (w) => const {
          'عندي',
          'سؤال',
          'سوال',
          'فقهي',
          'فقه',
          'فتوي',
          'حكم',
          'عايز',
          'اسال',
          'ممكن',
          'في',
          'يا',
          'رفيق',
        }.contains(w),
      );
}

/// "آية" alone, or "عايز آية": a verse, with nothing yet about which or why.
bool rafiqBareAyahAsk(String text) {
  final words = normalizeArabic(text).split(' ').where((w) => w.isNotEmpty).toList();
  const verse = {'ايه', 'الايه', 'ايات', 'الايات', 'ايه قرانيه'};
  const filler = {'عايز', 'عاوز', 'عايزه', 'اريد', 'هات', 'هاتلي', 'قرانيه', 'من', 'القران', 'يا', 'رفيق', 'ممكن'};
  return words.isNotEmpty &&
      words.length <= 4 &&
      words.any(verse.contains) &&
      words.every((w) => verse.contains(w) || filler.contains(w));
}

/// "كام مرة اتكررت كلمة الصبر": the word whose count is asked for.
String? rafiqCountAsk(String text) {
  final t = normalizeArabic(text.replaceAll(RegExp('[«»"“”؟?!.,،:]'), ' '));
  const cues = ['كام مره', 'كم مره', 'عدد مرات', 'اتكررت', 'تكررت', 'اتذكرت كام', 'ذكرت كم'];
  if (!cues.any(t.contains)) return null;
  final words = t.split(' ').where((w) => w.isNotEmpty).toList();
  final at = words.indexWhere((w) => w == 'كلمه' || w == 'لفظ' || w == 'كلمة');
  const skip = {
    'كام',
    'كم',
    'مره',
    'عدد',
    'مرات',
    'اتكررت',
    'تكررت',
    'في',
    'القران',
    'كلمه',
    'لفظ',
    'اتذكرت',
    'ذكرت',
    'وردت',
    'ورد',
    'الكريم',
    'هي',
    'هو',
  };
  final rest = [
    for (final w in at >= 0 ? words.skip(at + 1) : words)
      if (!skip.contains(w)) w,
  ];
  return rest.isEmpty ? null : rest.first;
}

/// What a one- or two-word request names before saying which one is meant.
enum RafiqBare { story, prophet, companion, battle, women, surah, hadith, prayer, adhkar, name }

/// "قصة", "عايز حديث", "احكيلي عن صحابي": a kind of thing, not a thing yet.
/// The most specific kind wins, so "قصة نبي" is a prophet, not any story.
RafiqBare? rafiqBareTopic(String text) {
  final words = normalizeArabic(text).split(' ').where((w) => w.isNotEmpty).toList();
  if (words.isEmpty || words.length > 6) return null;
  const kinds = <RafiqBare, Set<String>>{
    RafiqBare.prophet: {'نبي', 'الانبيا', 'انبيا', 'الرسل', 'رسل', 'نبي من الانبياء'},
    RafiqBare.companion: {'صحابي', 'الصحابه', 'صحابه', 'صحابيه'},
    RafiqBare.battle: {'غزوه', 'غزوات', 'الغزوات', 'معركه', 'معارك', 'الغزوه'},
    RafiqBare.women: {'الصحابيات', 'صحابيات', 'نسا', 'النسا', 'امراه'},
    RafiqBare.surah: {'سوره', 'السوره', 'سور'},
    RafiqBare.hadith: {'حديث', 'احاديث', 'الحديث'},
    RafiqBare.prayer: {'صلاه', 'الصلاه'},
    RafiqBare.adhkar: {'ذكر', 'اذكار', 'الاذكار', 'تسبيح'},
    RafiqBare.name: {'اسما', 'اسم'},
    RafiqBare.story: {'قصه', 'قصص', 'حكايه', 'حدوته', 'احكيلي'},
  };
  const filler = {
    'عايز',
    'عاوز',
    'عايزه',
    'اريد',
    'ممكن',
    'هات',
    'هاتلي',
    'قولي',
    'قوللي',
    'ابعتلي',
    'احكي',
    'احكيلي',
    'يا',
    'رفيق',
    'لو',
    'سمحت',
    'حلو',
    'حلوه',
    'عن',
    'من',
    'في',
    'اعرف',
    'اقرا',
    'نقرا',
    'كده',
    'كدا',
    'اي',
    'اي حاجه',
    'حاجه',
    'واحد',
    'واحده',
    'تاني',
    'تانيه',
    'جديد',
    'جديده',
    'الله',
    'حسني',
    'الحسني',
    'شويه',
    'معلومه',
    'عن ال',
    'بتاع',
    'قراني',
    'القران',
    'النبوي',
    'نبوي',
    'صحيح',
  };
  final found = <RafiqBare>{};
  for (final w in words) {
    var known = filler.contains(w);
    for (final MapEntry(:key, :value) in kinds.entries) {
      if (value.contains(w)) {
        found.add(key);
        known = true;
      }
    }
    if (!known) return null;
  }
  if (found.contains(RafiqBare.name) && !words.contains('الله')) return null;
  for (final k in kinds.keys) {
    if (found.contains(k)) return k;
  }
  return null;
}

/// The verses a message quotes. With [strict], the quoted words must be most
/// of the message, or the message must ask where a verse is, so a question
/// that merely uses a Quranic phrase is not taken for a quotation.
List<VersePlace> rafiqQuotedVerses(VerseLocator locator, String text, {required bool strict}) {
  final folded = normalizeArabic(text).split(' ').where((w) => w.isNotEmpty).toList();
  const quranWords = {'القران', 'قران', 'القرءان', 'المصحف'};
  final content = folded
      .where(
        (w) =>
            !rafiqVerseCues.contains(w) &&
            !rafiqVerseFiller.contains(w) &&
            !rafiqWhereWords.contains(w) &&
            !rafiqTafsirCues.contains(w) &&
            !quranWords.contains(w),
      )
      .toList();
  final asksWhere = folded.any(rafiqVerseCues.contains) || folded.any(rafiqWhereWords.contains);
  final runs = locator.runs(text);
  if (runs.isNotEmpty) {
    final covered = runs.fold<int>(0, (n, r) => n + r.to - r.from);
    final longest = runs.reduce((a, b) => b.to - b.from > a.to - a.from ? b : a);
    final words = longest.to - longest.from;
    // A short quotation that is the whole message ("فاذكروني اذكركم") counts
    // when it points at only a verse or two.
    final whole = covered >= 2 && covered >= content.length && longest.hits.length <= 3;
    final quoted = whole || (covered >= 3 && covered * 2 >= content.length);
    final generic = longest.hits.length > 12;
    if (!strict || quoted || (asksWhere && words >= 2)) {
      if (!strict || !generic || asksWhere) {
        // Runs that follow each other in one surah are one passage.
        final chain = <VersePlace>[];
        for (final r in runs) {
          final place = r.hits.first;
          if (chain.isEmpty ||
              (place.surah == chain.last.surah && place.ayah - chain.last.ayah <= 1 && place.ayah >= chain.last.ayah)) {
            if (chain.isEmpty || place != chain.last) chain.add(place);
          }
        }
        if (chain.length > 1 && runs.length > 1) return chain;
        // Words before the quotation that were typed with a slip may be the
        // verse just before it: "يا ايها المتزمل قم الليل".
        final before = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(runs.first.from).join(' ');
        final previous = before.isEmpty ? null : locator.closest(before);
        final head = runs.first.hits.first;
        if (previous != null && previous.surah == head.surah && previous.ayah == head.ayah - 1) {
          return [previous, head];
        }
        return longest.hits;
      }
    }
  }
  if (strict && !asksWhere && content.length < 4) return const [];
  final guess = locator.closest(content.join(' '));
  return guess == null ? const [] : [guess];
}

enum SurahAct { play, open }

/// A request to hear or to open a whole surah: "شغلي سورة يس" plays it,
/// "افتح يس" or the name alone ("سورة الكهف", "ياسين") opens it in the
/// mushaf. A question about the surah (its story, its tafsir, why it was
/// revealed) is not a command and is left to the answers that know it.
({int surah, SurahAct act})? rafiqSurahCommand(QuranData quran, Map<String, dynamic> lexicon, String text) {
  List<String> list(String key) => [
    for (final w in (lexicon[key] as List?) ?? const [])
      if (normalizeArabic(w as String) case final word when word.isNotEmpty) word,
  ];
  var folded = normalizeArabic(text);
  final wake = lexicon['wake'];
  if (wake is String && folded.startsWith(normalizeArabic(wake))) folded = folded.substring(wake.length).trim();
  if (folded.isEmpty) return null;
  final stems = folded.split(' ').map(rafiqStem).toSet();
  if (stems.any(rafiqSurahAbout.contains) || rafiqAsksTafsir(folded) || rafiqAsksOccasion(folded)) return null;
  if (list('explain').any(folded.contains)) return null;
  final aliases = {
    for (final MapEntry(:key, :value) in ((lexicon['surahAliases'] as Map?) ?? const {}).entries)
      key as String: value as int,
  };
  final surahWord = normalizeArabic((lexicon['surah'] as String?) ?? '');
  final number = quran.surahInText(folded, aliases: aliases, surahWord: surahWord);
  if (number == null) return null;
  if (list('play').any(folded.contains)) return (surah: number, act: SurahAct.play);
  if (list('go').any(folded.contains) || list('open').any(folded.contains)) return (surah: number, act: SurahAct.open);
  // The name alone, with at most the word for surah and polite filler. A name
  // that is also a prayer or a prophet ("الفجر", "يونس") needs the word for
  // surah, since alone it more likely asks for the prayer or the story.
  final words = folded.split(' ');
  final polite = list('surahPolite').toSet();
  final rest = [
    for (final w in words)
      if (!polite.contains(w) && w != surahWord) w,
  ].join(' ');
  if (!quran.isSurahName(rest, aliases: aliases)) return null;
  if (quran.surahsNamed(rest, aliases: aliases).firstOrNull?.number != number) return null;
  final saidSurah = words.contains(surahWord);
  if (!saidSurah && list('surahNotBare').contains(rest.split(' ').map(rafiqStem).join(' '))) return null;
  return (surah: number, act: SurahAct.open);
}

/// Verses known by a name rather than by their words: "آية الكرسي",
/// "خواتيم البقرة". The names and places ship in the lexicon.
List<VersePlace> rafiqNamedVerses(Map<String, dynamic> lexicon, String text) {
  final folded = ' ${normalizeArabic(text)} ';
  final named = (lexicon['namedVerses'] as Map?) ?? const {};
  var best = '';
  List<dynamic>? place;
  for (final MapEntry(:key, :value) in named.entries) {
    final name = normalizeArabic(key as String);
    if (name.length > best.length && folded.contains(' $name ')) {
      best = name;
      place = value as List;
    }
  }
  if (place == null) return const [];
  final surah = place[0] as int;
  return [for (var a = place[1] as int; a <= (place[2] as int); a++) (surah: surah, ayah: a)];
}

/// A question about the religion itself: a ruling, a hadith, a verse, an act of
/// worship. Such a question is answered only from the app's reviewed content
/// or referred to the scholars; it is never written by a model.
bool rafiqReligious(Map<String, dynamic> lexicon, String text) {
  final folded = normalizeArabic(text);
  final phrases = (lexicon['religiousPhrases'] as List? ?? const []).cast<String>();
  if (phrases.any(folded.contains)) return true;
  final stems = (lexicon['religious'] as List? ?? const []).cast<String>();
  for (final raw in folded.split(' ')) {
    final word = raw.replaceFirst(_religiousPrefix, '');
    if (stems.any((stem) => word == stem || raw == stem || (stem.length >= 4 && word.startsWith(stem)))) return true;
  }
  return false;
}

final _religiousPrefix = RegExp('^[\u0648\u0641\u0628\u0644\u0643]?(\u0627\u0644)?');
