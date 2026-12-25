import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/sharh.dart';

void main() {
  final source = File('assets/content/sharh.json').readAsStringSync();
  final index = SharhIndex.parse(source);
  final pinned = ((jsonDecode(source) as Map<String, dynamic>)['pin'] as Map<String, dynamic>).cast<String, String>();
  final hadith = jsonDecode(File('assets/content/hadith.json').readAsStringSync()) as Map<String, dynamic>;

  test('every hadith checked by hand opens its own explanation', () {
    var found = 0;
    for (final h in hadith.values.cast<Map<String, dynamic>>()) {
      final text = h['text'] as String;
      final citation = (h['src'] as List).cast<String>().join('، ');
      final id = pinned[arabicWords(text).join(' ')];
      final sharh = index.find(text, citation);
      if (id == null) continue;
      expect(sharh?.id, id, reason: text);
      found++;
    }
    expect(found, greaterThan(160));
  });

  test('a text that is not in the encyclopedia gets no explanation', () {
    expect(index.find('هذا نص ليس حديثا ولا يشبه أي حديث في الموسوعة أبدا', 'البخاري 1'), isNull);
  });

  test('a hadith from the six books is linked to its page on sunnah.com', () {
    expect(hadithSourceUrl('البخاري 6099'), 'https://sunnah.com/bukhari:6099');
    expect(hadithSourceUrl('أبو داود 5090'), 'https://sunnah.com/abudawud:5090');
    expect(hadithSourceUrl('رياض الصالحين 12'), isNull);
  });
}
