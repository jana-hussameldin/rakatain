import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';

import '../support/repo.dart';

/// Quran text is only ever drawn from the bundled mushaf by reference. These
/// checks stop hand-typed verses from creeping into interface strings.
void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final mushaf = [
    for (final s in quran.surahs)
      for (var a = 1; a <= s.count; a++) skeleton(quran.ayah(s.number, a)),
  ].join(' ');

  test('interface strings carry no verses', () {
    final strings = (readJson('lib/l10n/app_ar.arb')! as Map).cast<String, Object?>();
    final harakat = RegExp('[ً-ْ]');
    final typed = <String>[];
    for (final MapEntry(:key, :value) in strings.entries) {
      if (key.startsWith('@') || value is! String) continue;
      for (final chunk in value.split(RegExp('[.،؟!«»":\n]'))) {
        final text = chunk.trim();
        if (harakat.allMatches(text).length < 4 || text.split(' ').length < 3) continue;
        if (mushaf.contains(skeleton(text))) typed.add('$key: $text');
      }
    }
    expect(typed, isEmpty, reason: 'render these from the mushaf by surah and ayah');
  });

  test('text leaving the app returns to the published encoding', () {
    final withOpenTanween = quran.ayah(2, 7);
    expect(withOpenTanween, contains('ࣱ'));
    expect(forSystemFont(withOpenTanween), isNot(contains('ࣱ')));
    expect(forQuranFont(forSystemFont(withOpenTanween)), withOpenTanween);
  });
}
