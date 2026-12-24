import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/recitation.dart';

void main() {
  final quran = QuranData.fromJson(
    jsonDecode(File('assets/content/quran.json').readAsStringSync()) as Map<String, dynamic>,
  );

  test('a verse heard plainly is found', () {
    final hit = quran.identify('قل هو الله احد الله الصمد').first.position;
    expect((hit.surah, hit.ayah), (112, 1));
  });

  test('a passage from the middle of a verse, with a misheard word', () {
    final hit = quran.identify('ثم ارجع البصر كرتين ينقلب اليك البصر خاسا وهو حسير').first.position;
    expect((hit.surah, hit.ayah), (67, 4));
  });

  test('spoken spellings meet the mushaf ones', () {
    final hit = quran.identify('واقيموا الصلاة واتوا الزكاة واركعوا مع الراكعين').first.position;
    expect((hit.surah, hit.ayah), (2, 43));
  });

  test('recitation alignment allows a misheard letter and a split word', () {
    final states = alignRecitation(['يَٰٓأَيُّهَا', 'ٱلنَّاسُ', 'ٱعْبُدُوا۟', 'رَبَّكُمُ'], 'يا ايها الناس اعبدو ربكم');
    expect(states.every((s) => s == WordState.correct), isTrue, reason: '$states');
  });
}
