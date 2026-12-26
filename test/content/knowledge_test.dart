import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/knowledge.dart';
import 'package:rakatain/core/content/quran_data.dart';

import '../support/repo.dart';

void main() {
  List<Json> list(String name) => (readJson('assets/content/$name.json')! as List).cast<Json>();
  final lexicon = readJson('assets/content/rafiq.json')! as Json;
  final topics = readJson('assets/content/topics.json')! as Json;
  final knowledge = AppKnowledge.fromContent(
    fiqh: list('fiqh'),
    seerah: list('seerah'),
    tajweed: list('tajweed'),
    quiz: list('quiz'),
    understand: ((readJson('assets/content/understand.json')! as Json)['sections'] as List).cast<Json>(),
    sahaba: list('sahaba'),
    ignore: [...(topics['filler'] as List).cast<String>(), ...(lexicon['knowledgeIgnore'] as List).cast<String>()],
    alias: (lexicon['knowledgeAlias'] as Map).cast<String, String>(),
    how: (lexicon['knowledgeHow'] as List).cast<String>(),
    howHeads: (lexicon['knowledgeHowHeads'] as List).cast<String>(),
    quizSkip: (lexicon['knowledgeQuizSkip'] as List).cast<String>(),
  );

  test('questions are answered from the lesson that covers them', () {
    for (final q in ['ازاي اتوضا', 'كم ركعة في الفجر', 'مخارج الحروف', 'غزوة بدر', 'الهجرة', 'مين ابو بكر الصديق']) {
      expect(knowledge.best(q), isNotNull, reason: q);
    }
  });

  test('a question of how is answered with the steps', () {
    expect(knowledge.best('ازاي اتوضا')?.section, contains('خطوة'));
  });

  test('a question the lessons do not settle gets no passage', () {
    for (final q in ['هل يجوز الصلاة بالجوارب', 'حكم الموسيقى', 'حكم التدخين']) {
      expect(knowledge.best(q), isNull, reason: q);
    }
    expect(knowledge.best('نواقض الوضوء')?.section, contains('ينقض'));
  });

  test('unrelated questions get no passage', () {
    for (final q in ['ازاي انظم وقتي', 'هدية عيد ميلاد', 'صباح الخير', 'عامل ايه', 'اسم مطعم حلو']) {
      expect(knowledge.best(q), isNull, reason: q);
    }
  });
}
