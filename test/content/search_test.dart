import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/search.dart';

import '../support/repo.dart';

void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final hadith = (readJson('assets/content/hadith.json')! as Map).cast<String, Json>();
  final duas = (readJson('assets/content/duas.json')! as List).cast<Json>();
  final adhkar = (readJson('assets/content/adhkar.json')! as Map).cast<String, List<dynamic>>();
  final lexicon = readJson('assets/content/rafiq.json')! as Json;

  String verse(Json q) {
    final s = q['s']! as int;
    final from = q['a']! as int;
    final to = q['b'] as int? ?? from;
    return [for (var a = from; a <= to; a++) quran.ayah(s, a)].join(' ');
  }

  final search = ContentSearch(ignore: (lexicon['searchIgnore'] as List).cast<String>(), [
    for (final (i, d) in duas.indexed)
      SearchDoc(
        kind: 'situation',
        ref: '$i',
        title: d['key']! as String,
        body: [
          for (final item in (d['items']! as List).cast<Json>())
            if (item['quran'] case final Json q) verse(q) else hadith[item['hadith']]?['text'] as String? ?? '',
        ].join(' '),
      ),
    for (final MapEntry(key: c, value: list) in adhkar.entries)
      for (final (i, z) in list.cast<Json>().indexed)
        SearchDoc(kind: 'dhikr', ref: '$c:$i', title: z['title']! as String, body: z['text'] as String? ?? ''),
    for (final MapEntry(:key, :value) in hadith.entries)
      SearchDoc(kind: 'hadith', ref: key, title: '', body: value['text']! as String),
  ]);

  test('finds a situation by its name inside a request', () {
    final hits = search.search('عايز دعاء السفر').hits;
    expect(hits, isNotEmpty);
    expect(hits.first.kind, 'situation');
    expect(hits.first.title, 'سفر');
  });

  test('finds a dhikr by words from its text', () {
    final hits = search.search('أنت السلام ومنك السلام').hits;
    expect(hits.map((h) => h.ref), contains('prayer:0'));
  });

  test('offers the right spelling when a word is mistyped', () {
    final result = search.search('اللهم انت السلاك');
    expect(result.suggestion, isNotNull);
    expect(result.suggestion, contains('سلام'));
    expect(result.hits, isNotEmpty);
  });

  test('says nothing rather than inventing', () {
    final result = search.search('كمبيوتر');
    expect(result.hits, isEmpty);
  });
}
