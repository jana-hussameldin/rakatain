import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/verse_locator.dart';
import 'package:rakatain/features/rafiq/rafiq_rules.dart';

void main() {
  final quran = QuranData.fromJson(
    jsonDecode(File('assets/content/quran.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final locator = VerseLocator(quran);

  (int, int)? place(String text, {bool strict = true}) {
    final found = rafiqQuotedVerses(locator, text, strict: strict);
    return found.isEmpty ? null : (found.first.surah, found.first.ayah);
  }

  group('a verse in the question is found first', () {
    const cases = {
      'في ايه في القران بتقول يا ايها المتزمل': (73, 1),
      'قم الليل إلا قليلا': (73, 2),
      'يا أيها المتزمل قم الليل إلا قليلا في انهي سورة': (73, 1),
      'فين آية ان مع العسر يسرا': (94, 6),
      'الله لا إله إلا هو الحي القيوم': (2, 255),
      'سورة ايه فيها ولسوف يعطيك ربك فترضى': (93, 5),
      'آية وقل رب زدني علما': (20, 114),
      'ولا تقل لهما أف ولا تنهرهما': (17, 23),
      'فاذكروني اذكركم': (2, 152),
      'رب اشرح لي صدري ويسر لي امري': (20, 25),
      'ادعوني استجب لكم في انهي سوره': (40, 60),
      'لا يكلف الله نفسا الا وسعها': (2, 286),
    };
    for (final entry in cases.entries) {
      test(entry.key, () => expect(place(entry.key), entry.value));
    }
  });

  group('a question that is not a quotation is left to the other answers', () {
    for (final text in [
      'ايه فضل قيام الليل',
      'ازاي اصلي الوتر',
      'عايز دعاء للمذاكرة',
      'افتحلي سورة الكهف',
      'مواقيت الصلاة النهاردة',
      'قصة سيدنا يوسف',
      'ايه حكم الصيام للمسافر',
      'الحمد لله',
    ]) {
      test(text, () => expect(place(text), isNull));
    }
  });

  test('in the verse search mode a short half-remembered phrase is still tried', () {
    expect(place('المتزمل قم الليل', strict: false), (73, 1));
  });
}
