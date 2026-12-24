import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/verse_locator.dart';

import '../support/repo.dart';

void main() {
  final locator = VerseLocator(QuranData.fromJson(readJson('assets/content/quran.json')! as Json));

  test('phrases typed the everyday way find their verse', () {
    expect(locator.find('لكي لا تأسو علي ما فاتكم'), [(surah: 57, ayah: 23)]);
    expect(locator.find('لكي لا تأسوا على ما فاتكم ولا تفرحوا بما آتاكم'), [(surah: 57, ayah: 23)]);
    expect(locator.find('الله لا إله إلا هو الحي القيوم'), contains((surah: 2, ayah: 255)));
    expect(locator.find('قل هو الله أحد'), [(surah: 112, ayah: 1)]);
    expect(locator.find('ادعوني أستجب لكم'), [(surah: 40, ayah: 60)]);
    expect(locator.find('فبأي آلاء ربكما تكذبان'), hasLength(31));
  });

  test('letters inside other words are not a match', () {
    expect(locator.find('انا تعبان'), isEmpty);
    expect(locator.find('صباح الخير يا رفيق'), isEmpty);
  });

  test('a topic word finds the verses that use it', () {
    expect(locator.findWord('النوم'), contains((surah: 2, ayah: 255)));
    final martyrs = locator.findWord('الشهداء');
    expect(martyrs, contains((surah: 4, ayah: 69)));
    expect(martyrs, isNot(contains((surah: 3, ayah: 18))));
  });

  test('a word is counted wherever it or a close form occurs', () {
    final sabr = locator.countWord('الصبر');
    expect(sabr.times, greaterThan(50));
    expect(sabr.verses.length, lessThanOrEqualTo(sabr.times));
    expect(locator.countWord('زز').times, 0);
  });
}
