import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/guide.dart';
import 'package:rakatain/core/content/quran_data.dart';

import '../support/repo.dart';

void main() {
  test('the app map answers how-to questions', () {
    final guide = AppGuide([
      for (final e in (readJson('assets/content/guide.json')! as List).cast<Json>()) GuideEntry.fromJson(e),
    ]);
    expect(guide.best('عايز أسبّح، أضغط فين؟')?.route, '/tasbih');
    expect(guide.best('عايز اعمل خطة جديدة')?.route, '/intake?edit=1');
    expect(guide.best('فين حاسبة الزكاة')?.route, '/zakat');
    expect(guide.named('افتحلي خلق الاسبوع')?.route, '/weekly-trait');
    expect(guide.named('افتح شكل السبحة')?.route, '/tasbih/style');
    expect(guide.named('افتح المحفوظات')?.route, '/saved');
  });
}
