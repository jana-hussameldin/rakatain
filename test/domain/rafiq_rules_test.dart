import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/features/rafiq/rafiq_rules.dart';

Set<String> stems(String text) => {for (final w in normalizeArabic(text).split(' ')) rafiqStem(w)};

void main() {
  test('study and exam requests reach the study duas', () {
    for (final text in [
      'دعاء للمذاكره',
      'دعاء المذاكرة',
      'ادعيه الامتحان',
      'أذكار قبل الاختبار',
      'دعاء الحفظ والفهم',
    ]) {
      final words = normalizeArabic(text).split(' ');
      expect(words.any(rafiqDuaRequest.contains), isTrue, reason: text);
      expect(stems(text).any(rafiqStudyWords.contains), isTrue, reason: text);
    }
  });

  test('greetings and personal questions are conversation', () {
    expect(rafiqGreeting('صباح الخير'), isTrue);
    expect(rafiqConversational('ماذا افعل اليوم'), isTrue);
    expect(rafiqConversational('عندي امتحان'), isTrue);
    expect(rafiqGreeting('افتح يس'), isFalse);
  });

  test('stems drop the article and prepositions only', () {
    expect(rafiqStem('للمذاكره'), 'مذاكره');
    expect(rafiqStem('السفر'), 'سفر');
    expect(rafiqStem('سفر'), 'سفر');
  });
}
