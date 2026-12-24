import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/arabic.dart';

void main() {
  test('digits become Arabic-Indic', () {
    expect(toArabicDigits(2026), '٢٠٢٦');
    expect(toArabicDigits('آية 7'), 'آية ٧');
  });

  test('search folding ignores marks, alef forms and open tanween', () {
    expect(normalizeArabic('ٱلرَّحۡمَٰنِ'), normalizeArabic('الرحمن'));
    expect(normalizeArabic('قَدِيرٞ'), normalizeArabic('قدير'));
    expect(normalizeArabic('قَدِيرࣱ'), normalizeArabic('قدير'));
    expect(normalizeArabic('أَإِنَّا'), normalizeArabic('اانا'));
  });
}
