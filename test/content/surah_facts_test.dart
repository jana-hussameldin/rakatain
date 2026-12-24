import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';

import '../support/repo.dart';

void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final facts = (readJson('assets/content/surah_facts.json')! as List).cast<Json>();
  final hadith = (readJson('assets/content/hadith.json')! as Map).cast<String, Json>();

  test('one entry per surah with a unique revelation order', () {
    expect(facts.length, 114);
    expect({for (final f in facts) f['order']}.length, 114);
    for (final (i, f) in facts.indexed) {
      expect(f['n'], i + 1);
      expect((f['theme'] as String).isNotEmpty, isTrue);
    }
  });

  test('refrains really repeat and sajdas exist', () {
    for (final f in facts) {
      final s = f['n']! as int;
      if (f['refrain'] case final Json r) {
        final text = quran.ayah(s, r['a']! as int);
        final times = [for (var a = 1; a <= quran.surah(s).count; a++) quran.ayah(s, a)].where((t) => t == text).length;
        expect(times, r['times'], reason: '$s');
      }
      for (final a in (f['sajda'] as List? ?? const []).cast<int>()) {
        expect(quran.isValid(s, a), isTrue, reason: '$s:$a');
      }
    }
    expect(facts.expand((f) => f['sajda'] as List? ?? const []).length, 15);
  });

  test('virtues cite sound hadith only', () {
    for (final f in facts) {
      for (final id in (f['virtues'] as List? ?? const []).cast<String>()) {
        expect(hadith.containsKey(id), isTrue, reason: id);
        expect(hadith[id]!['grade'] as String? ?? '', isNot(contains('ضعيف')), reason: id);
      }
    }
  });
}
