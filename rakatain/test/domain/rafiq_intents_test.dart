import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/rafiq_intents.dart';

import '../support/repo.dart';

void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final matcher = RafiqMatcher([for (final s in quran.surahs) s.name], readJson('assets/content/rafiq.json')! as Json);

  test('a subject question is not mistaken for a surah', () {
    expect(matcher.match('افتحلي الآية اللي بتتكلم عن الحج').type, RafiqIntentType.unknown);
    expect(matcher.match('آية عن النور').type, RafiqIntentType.unknown);
  });

  test('opening a surah still works', () {
    final intent = matcher.match('افتح سورة الكهف');
    expect(intent.type, RafiqIntentType.openSurah);
    expect(intent.surah, 18);
  });

  test('after-prayer remembrance opens its own list', () {
    for (final q in ['ادعية بعد الصلاة', 'أذكار بعد الصلاة', 'ايه اللي بيتقال دبر كل صلاة']) {
      final intent = matcher.match(q);
      expect(intent.type, RafiqIntentType.adhkar, reason: q);
      expect(intent.adhkarKey, 'prayer', reason: q);
    }
  });
}
