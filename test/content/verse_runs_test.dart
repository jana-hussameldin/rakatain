import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/verse_locator.dart';

void main() {
  final quran = QuranData.fromJson(
    jsonDecode(File('assets/content/quran.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final locator = VerseLocator(quran);

  List<(int, int)> first(String message) => [
    for (final r in locator.runs(message)) (r.hits.first.surah, r.hits.first.ayah),
  ];

  test('a verse asked about in everyday words', () {
    expect(first('في ايه في القران بتقول يا ايها المزمل'), contains((73, 1)));
  });

  test('two verses in a row are both found, the question left out', () {
    expect(first('يا أيها المزمل قم الليل إلا قليلا في انهي سورة'), [(73, 1), (73, 2)]);
  });

  test('a verse typed without hamzas or marks', () {
    expect(first('قم الليل الا قليلا'), [(73, 2)]);
    expect(first('الله لا اله الا هو الحي القيوم'), contains((2, 255)));
  });

  test('a verse typed with a slip is still found', () {
    expect(locator.closest('يا ايها المتزمل قم الليل'), (surah: 73, ayah: 1));
    expect(locator.closest('يا ايها المتزمل'), (surah: 73, ayah: 1));
    expect(locator.closest('ان مع العسر يسرى')?.surah, 94);
    expect(locator.closest('ايه فضل صلاة الضحى وامتى وقتها'), isNull);
  });

  test('the Quran search finds a verse typed with a doubled lam', () {
    expect(quran.search('قم الليل').map((h) => (h.position.surah, h.position.ayah)), contains((73, 2)));
    expect(quran.search('الذين امنوا').length, greaterThan(10));
  });

  test('a question with no verse in it finds nothing long', () {
    final runs = locator.runs('ايه فضل صلاة الضحى وامتى وقتها');
    expect(runs.every((r) => r.to - r.from <= 2), isTrue, reason: '$runs');
  });
}
