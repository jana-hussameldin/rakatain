import 'package:flutter_test/flutter_test.dart';

import '../support/repo.dart';

void main() {
  test('every dhikr of the beads has its text, a whole count and a source', () {
    final items = (readJson('assets/content/tasbih.json')! as List).cast<Map<String, dynamic>>();
    expect(items.length, greaterThanOrEqualTo(10));
    for (final item in items) {
      expect((item['text'] as String).trim(), isNotEmpty);
      expect(item['count'], isA<int>());
      expect((item['src'] as String).trim(), isNotEmpty, reason: item['text'] as String);
    }
  });
}
