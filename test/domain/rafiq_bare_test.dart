import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/features/rafiq/rafiq_rules.dart';

void main() {
  test('a kind with nothing chosen is asked back', () {
    expect(rafiqBareTopic('قصة'), RafiqBare.story);
    expect(rafiqBareTopic('احكيلي قصة'), RafiqBare.story);
    expect(rafiqBareTopic('قصة نبي'), RafiqBare.prophet);
    expect(rafiqBareTopic('عايز اعرف عن صحابي'), RafiqBare.companion);
    expect(rafiqBareTopic('قصة غزوة'), RafiqBare.battle);
    expect(rafiqBareTopic('قصص النساء'), RafiqBare.women);
    expect(rafiqBareTopic('سورة'), RafiqBare.surah);
    expect(rafiqBareTopic('هاتلي حديث'), RafiqBare.hadith);
    expect(rafiqBareTopic('الصلاة'), RafiqBare.prayer);
    expect(rafiqBareTopic('أذكار'), RafiqBare.adhkar);
    expect(rafiqBareTopic('أسماء الله الحسنى'), RafiqBare.name);
  });

  test('a named thing is left to its own answer', () {
    expect(rafiqBareTopic('احكيلي قصة يوسف'), isNull);
    expect(rafiqBareTopic('سورة الكهف'), isNull);
    expect(rafiqBareTopic('حديث عن الصبر'), isNull);
    expect(rafiqBareTopic('اسمي محمد'), isNull);
    expect(rafiqBareTopic('ازاي اصلي الفجر'), isNull);
  });
}
