import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/arabic.dart';

import '../support/repo.dart';

void main() {
  final index = readJson('assets/sunnah/index.json')! as Map<String, dynamic>;
  final collections = (index['collections'] as List).cast<Map<String, dynamic>>();

  List<List<dynamic>> book(String collection, int n) =>
      (readJson('assets/sunnah/$collection/$n.json')! as List).cast<List<dynamic>>();

  String find(String collection, int number) {
    final books = (collections.firstWhere((c) => c['key'] == collection)['books'] as List).cast<Map<String, dynamic>>();
    for (final (i, b) in books.indexed) {
      if (number >= (b['from'] as int) && number <= (b['to'] as int)) {
        for (final row in book(collection, i + 1)) {
          if (row[0] == number) return normalizeArabic(row[1] as String);
        }
      }
    }
    return '';
  }

  test('every book file exists and holds exactly the count the index gives', () {
    for (final c in collections) {
      final books = (c['books'] as List).cast<Map<String, dynamic>>();
      for (final (i, b) in books.indexed) {
        final rows = book(c['key'] as String, i + 1);
        expect(rows.length, b['count'], reason: '${c['key']} ${i + 1}');
        expect(rows.every((r) => (r[1] as String).trim().isNotEmpty), isTrue);
      }
    }
  });

  test('the two Sahihs are complete and cited by their standard numbers', () {
    int total(String key) => (collections.firstWhere((c) => c['key'] == key)['books'] as List).fold(
      0,
      (sum, b) => sum + ((b as Map<String, dynamic>)['count'] as int),
    );
    expect(total('bukhari'), greaterThan(7000));
    expect(total('muslim'), greaterThan(5000));
    expect(find('bukhari', 1), contains('انما الاعمال بالنيات'));
    expect(find('bukhari', 6307), contains('استغفر الله'));
    expect(find('muslim', 2723), contains('امسينا وامسي الملك لله'));
  });

  test('only sound narrations are taken from the Forty and Riyad as-Salihin', () {
    final forty = book('nawawi40', 1).map((r) => r[0] as int).toList();
    expect(forty.contains(30), isFalse);
    expect(forty.contains(41), isFalse);
    final riyad = collections.firstWhere((c) => c['key'] == 'riyad');
    for (var i = 1; i <= (riyad['books'] as List).length; i++) {
      for (final row in book('riyad', i)) {
        expect(row[0], 0, reason: 'Riyad numbers are not carried, the source note is');
      }
    }
  });

  test('Hisn al-Muslim carries a source on every entry and none of the weak ones', () {
    final chapters = (readJson('assets/content/hisn.json')! as List).cast<Map<String, dynamic>>();
    expect(chapters.length, greaterThan(90));
    const weak = {'أبو داود 5078', 'أبو داود 5084', 'أبو داود 5096', 'أبو داود 764', 'ابن ماجه 1753'};
    for (final c in chapters) {
      for (final item in (c['items'] as List).cast<Map<String, dynamic>>()) {
        expect((item['src'] as String).isNotEmpty, isTrue);
        expect(weak.contains(item['src']), isFalse, reason: item['src'] as String);
        expect(item['count'] as int, greaterThan(0));
        expect(item['text'] != null || item['q'] != null, isTrue);
      }
    }
  });
}
