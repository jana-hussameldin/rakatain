import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/verse_locator.dart';
import 'package:rakatain/core/domain/rafiq_intents.dart';
import 'package:rakatain/features/rafiq/rafiq_rules.dart';

import '../support/repo.dart';

void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final matcher = RafiqMatcher([for (final s in quran.surahs) s.name], readJson('assets/content/rafiq.json')! as Json);

  test('a surah named inside a question is found', () {
    expect(matcher.surahIn('قولي معلومات عن سورة الفجر'), 89);
    expect(matcher.surahIn('سبب نزول سورة عبس'), 80);
    expect(matcher.surahIn('معلومات عن سورة آل عمران'), 3);
    expect(matcher.surahIn('سورة النساء'), 4);
    expect(matcher.surahIn('معلومات عن الصبر'), isNull);
  });

  test('naming questions are told apart from questions about names', () {
    expect(rafiqNamingRequest('اسمي بنتي ايه'), (girls: true, boys: false));
    expect(rafiqNamingRequest('اقترح اسم لابني'), (girls: false, boys: true));
    expect(rafiqNamingRequest('اسماء مواليد حلوة'), (girls: true, boys: true));
    expect(rafiqNamingRequest('اسماء الله الحسنى'), isNull);
    expect(rafiqNamingRequest('ما اسم بنت النبي الصغرى'), isNull);
    expect(rafiqNamingRequest('ما اسم السورة التي ذكر فيها الحج'), isNull);
  });

  test('the peace formula is not a divine name', () {
    expect(rafiqWithoutPeace('إبراهيم عليه السلام').contains('السلام'), isFalse);
    expect(rafiqWithoutPeace('السلام عليكم').contains('السلام'), isFalse);
    expect(rafiqWithoutPeace('ما معنى اسم الله السلام'), contains('السلام'));
  });

  test('a routine question names the morning or the night', () {
    expect(rafiqRoutine('افضل روتين صباحي'), 'morning');
    expect(rafiqRoutine('أبدا ازاي يومي'), 'morning');
    expect(rafiqRoutine('اخلص يومي ازاي'), 'night');
    expect(rafiqRoutine('أبدا يومي ازاي'), 'morning');
    expect(rafiqRoutine('روتين قبل النوم'), 'night');
    expect(rafiqRoutine('ما حكم صلاة الضحى'), isNull);
  });

  test('a how question is told apart from a subject', () {
    expect(rafiqAsksHow('كيف اصلي قيام الليل'), isTrue);
    expect(rafiqAsksHow('ازاي اتوضا'), isTrue);
    expect(rafiqAsksHow('قيام الليل'), isFalse);
  });

  test('worship questions find their step-by-step guide', () {
    final entries = (readJson('assets/content/howto.json')! as List).cast<Map<String, dynamic>>();
    String? key(String q) => rafiqHowto(q, entries)?['key'] as String?;
    expect(key('ازاي اصلي قيام الليل'), 'qiyam');
    expect(key('قيام الليل كام ركعة'), 'qiyam');
    expect(key('كيف اتوضا'), 'wudu');
    expect(key('صلاة الضحى'), 'duha');
    expect(key('كام ركعة سنة الظهر'), 'rawatib');
    expect(key('ازاي اصلي الاستخارة'), 'istikhara');
    expect(key('ازاي اصلي'), 'salah');
    expect(key('ازاي اصلي الضحى'), 'duha');
    expect(key('كيف اصلي صلاة العيد'), 'eid');
    expect(key('صلاة الجنازة كام تكبيرة'), 'janazah');
    expect(key('حكيت لصاحبي عن العيد اللي فات وكان جميل جدا'), isNull);
    expect(key('ازاي اصلي صلاة الكسوف'), 'kusuf');
    expect(key('اقصر الصلاة ازاي وانا مسافر'), 'travel');
    expect(key('ايام صيام التطوع'), 'nafl_fast');
    expect(key('اقول ايه لما اسمع الاذان'), 'adhan');
    expect(key('اذكار بعد الصلاة'), 'after_salah');
    expect(key('خطوات العمرة'), 'umrah');
    expect(key('دعاء السفر'), isNull);
    expect(key('صوت الاذان'), isNull);
    for (final e in entries) {
      for (final step in (e['steps'] as List).cast<Map<String, dynamic>>()) {
        expect((step['t'] as String).trim(), isNotEmpty);
      }
    }
  });

  test('zakat questions, spelled either way', () {
    expect(rafiqZakatRequest('احسبلي ذكاه الذهب'), isTrue);
    expect(rafiqZakatRequest('كم نصاب الذهب'), isTrue);
    expect(rafiqZakatRequest('زكاة المال'), isTrue);
    expect(rafiqZakatRequest('زكاة الفطر كام'), isFalse);
    expect(rafiqZakatRequest('التزكية'), isFalse);
  });

  test('a dua quoted from the Quran with اللهم before it is found', () {
    final locator = VerseLocator(quran);
    final words = 'اللهم ادخلني مدخل صدق'.split(' ').where((w) => !rafiqVerseFiller.contains(w)).join(' ');
    expect(locator.find(words, minLetters: 10), [(surah: 17, ayah: 80)]);
  });

  test('every suggested name carries its source, and every verse exists', () {
    final names = readJson('assets/content/baby_names.json')! as Map<String, dynamic>;
    for (final list in names.values) {
      for (final n in (list as List).cast<Map<String, dynamic>>()) {
        final q = (n['q'] as List?)?.cast<int>();
        expect(q != null || n['src'] != null, isTrue, reason: n['name'] as String);
        if (q != null) expect(q[1] <= quran.surah(q[0]).count, isTrue, reason: n['name'] as String);
      }
    }
  });

  test('night prayer questions name the rakahs and verses asked for', () {
    expect(rafiqQiyamAsk('عايز اقوم الليل بالف اية'), (rakaat: null, verses: 1000));
    expect(rafiqQiyamAsk('قيام الليل ٨ ركعات و ١٠٠ آية'), (rakaat: 8, verses: 100));
    expect(rafiqQiyamAsk('اقوم الليل ركعتين'), (rakaat: 2, verses: null));
    expect(rafiqQiyamAsk('اشرحلي الوتر'), (rakaat: null, verses: null));
    expect(rafiqQiyamAsk('ما معنى الرحمن'), isNull);
  });

  test('"not what I meant" is told from a new question', () {
    expect(rafiqMissedPoint('مش ده قصدي'), isTrue);
    expect(rafiqMissedPoint('لا مش كده يا رفيق'), isTrue);
    expect(rafiqMissedPoint('ما هو فضل قيام الليل'), isFalse);
  });

  test('open requests are told apart so Rafiq can ask back', () {
    expect(rafiqShareAsk('عايز آية أنزلها ستوري'), isEmpty);
    expect(rafiqShareAsk('آية ستوري عن الرزق'), ['الرزق']);
    expect(rafiqShareAsk('ما فضل الصبر'), isNull);
    expect(rafiqBareDuaAsk('عايز دعاء'), isTrue);
    expect(rafiqBareDuaAsk('دعاء للمذاكرة'), isFalse);
    expect(rafiqBareFiqhAsk('عندي سؤال فقهي'), isTrue);
    expect(rafiqBareFiqhAsk('ما حكم صلاة الجمعة للمسافر'), isFalse);
  });

  test('a bare verse request and a word count are recognised', () {
    expect(rafiqBareAyahAsk('آية'), isTrue);
    expect(rafiqBareAyahAsk('عايز آية'), isTrue);
    expect(rafiqBareAyahAsk('آية عن الصبر'), isFalse);
    expect(rafiqCountAsk('كام مرة اتكررت كلمة الصبر'), 'الصبر');
    expect(rafiqCountAsk('كلمة الجنة اتذكرت كام مرة في القرآن'), 'الجنه');
    expect(rafiqCountAsk('ما معنى الصبر'), isNull);
  });
}
