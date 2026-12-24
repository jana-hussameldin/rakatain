import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';

import '../support/repo.dart';

void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final hadith = (readJson('assets/content/hadith.json')! as Map).cast<String, Json>();
  final flows = (readJson('assets/content/questions.json')! as List).cast<Json>();

  List<Object?> many(Object? v) => v is List ? v : [v];

  test('every answer has a reply and only real evidence', () {
    for (final flow in flows) {
      for (final q in (flow['questions'] as List).cast<Json>()) {
        final replies = q['replies'] as Json;
        for (final option in (q['options'] as List)) {
          expect(many(replies['$option']).whereType<String>(), isNotEmpty, reason: '${q['q']} / $option');
        }
        for (final MapEntry(key: option, :value) in (q['evidence'] as Json).entries) {
          expect((q['options'] as List).map((o) => '$o'), contains(option), reason: q['q'] as String);
          for (final e in many(value).cast<Json>()) {
            if (e['hadith'] case final String id) {
              expect(hadith.containsKey(id), isTrue, reason: id);
              expect(hadith[id]!['grade'] as String? ?? '', isNot(contains('ضعيف')), reason: id);
            } else {
              final s = e['s']! as int;
              final a = e['a']! as int;
              expect(quran.isValid(s, a), isTrue, reason: '$s:$a');
              final words = quran.ayah(s, a).split(' ').length;
              final from = e['i'] as int? ?? 0;
              final until = e['j'] as int? ?? words;
              expect(from >= 0 && from < until && until <= words, isTrue, reason: '$s:$a [$from,$until)');
            }
          }
        }
      }
    }
  });
}
