import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/answers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';

import '../support/repo.dart';

void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final index = readJson('assets/content/topics.json')! as Json;
  final subjects = [for (final j in (index['subjects'] as List).cast<Json>()) VerseSubject.fromJson(j)];
  final hadith = (readJson('assets/content/hadith.json')! as Map).cast<String, Json>();
  bool weak(String id) => (hadith[id]!['grade'] as String? ?? '').contains('ضعيف');
  final answerer = LocalAnswerer(
    subjects: subjects,
    quran: quran,
    soundHadith: {
      for (final MapEntry(:key, :value) in hadith.entries)
        if (!weak(key)) key: value['text'] as String,
    },
    filler: (index['filler'] as List).cast<String>(),
    commit: (index['commit'] as List).cast<String>(),
  );

  test('every curated verse exists in the mushaf', () {
    for (final s in subjects) {
      for (final (surah, from, to) in s.verses) {
        expect(quran.isValid(surah, from) && quran.isValid(surah, to) && from <= to, isTrue, reason: s.title);
      }
    }
  });

  test('finds the subject in everyday phrasing', () {
    expect(answerer.answer('افتحلي الايه اللي بتكلم عن العلم').subject, 'العلم');
    expect(answerer.answer('آية عن الصبر').subject, 'الصبر');
    expect(answerer.answer('عايز حاجة عن بر الوالدين').subject, 'بر الوالدين');
    expect(answerer.answer('اية عن الصبر').verses.first, (2, 153, 153));
  });

  test('a hadith must hold every word the reader asked about, not just one', () {
    final answer = answerer.answer('افضل روتين صباحي');
    expect(answer.subject, isNull);
    expect(answer.hadith, isEmpty);
  });

  test('falls back to the mushaf words when no subject fits', () {
    final result = answerer.answer('الآية اللي فيها الزيتون');
    expect(result.subject, isNull);
    expect(result.verses, isNotEmpty);
    for (final (s, a, _) in result.verses) {
      expect(normalizeArabic(quran.ayah(s, a)), contains('زيتون'));
    }
  });

  test('never offers weak hadith', () {
    for (final q in ['حديث عن الصلاة', 'حديث عن الصدقة', 'الصيام']) {
      for (final id in answerer.answer(q).hadith) {
        expect(weak(id), isFalse);
      }
    }
  });

  test('understands a wish to keep at something', () {
    final answer = answerer.answer('عايز التزم في الصلا');
    expect(answer.subject, 'الصلاة');
    expect(answer.wantsHabit, isTrue);
    expect(answer.go, isNotEmpty);
  });

  test('every action points at a real page', () {
    final routes = readText('lib/app/routes.dart');
    for (final s in subjects) {
      for (final (route, _) in s.go) {
        expect(routes, contains("AppRoute('$route'"), reason: s.title);
      }
    }
  });

  test('empty requests return nothing', () {
    expect(answerer.answer('افتحلي الايه').isEmpty, isTrue);
  });
}
