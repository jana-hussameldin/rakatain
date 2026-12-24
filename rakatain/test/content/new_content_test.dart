import 'package:flutter_test/flutter_test.dart';

import '../support/repo.dart';

void main() {
  final quran = (readJson('assets/content/quran.json')! as Map<String, dynamic>)['surahs'] as List;
  int count(int surah) => ((quran[surah - 1] as Map)['ayahs'] as List).length;
  final hadith = readJson('assets/content/hadith.json')! as Map<String, dynamic>;
  final source = RegExp(r'^(البخاري|مسلم|الترمذي|أبو داود|النسائي|ابن ماجه) \d+(، (البخاري|مسلم) \d+)?$');

  test('every companion station names a source and a real verse', () {
    final sahaba = (readJson('assets/content/sahaba.json')! as List).cast<Map<String, dynamic>>();
    expect(sahaba.length, greaterThanOrEqualTo(49));
    expect(sahaba.map((c) => c['key']).toSet().length, sahaba.length);
    for (final c in sahaba) {
      expect(c['lesson'], isNotEmpty);
      for (final s in (c['stations'] as List).cast<Map<String, dynamic>>()) {
        final src = s['src'] as String;
        final fromVerse = (src == 'القرآن الكريم' || src == 'التفسير الميسر') && s['ayah'] != null;
        final fromSira = src.startsWith('كتب السيرة');
        expect(fromVerse || fromSira || source.hasMatch(src), isTrue, reason: '${c['key']}: $src');
        expect((s['text'] as String).length, greaterThan(40));
        if (s['ayah'] case [final int surah, final int from, final int to]) {
          expect(from <= to && to <= count(surah), isTrue, reason: '${c['key']} $surah:$from-$to');
        }
      }
    }
  });

  test('qiyam content points at hadith that exist', () {
    final q = readJson('assets/content/qiyam.json')! as Map<String, dynamic>;
    final keys = [
      for (final d in q['duas'] as List) (d as Map)['h'],
      for (final i in q['intentions'] as List) ...((i as Map)['h'] as List),
      for (final w in q['witr'] as List) (w as Map)['h'],
      ...q['virtues'] as List,
    ];
    for (final k in keys) {
      expect(hadith.containsKey(k), isTrue, reason: '$k');
    }
    for (final i in (q['intentions'] as List).cast<Map<String, dynamic>>()) {
      final [surah, from, to] = (i['ayah'] as List).cast<int>();
      expect(from <= to && to <= count(surah), isTrue);
    }
  });

  test('every surah has a reflection on its opening and closing', () {
    final facts = (readJson('assets/content/surah_facts.json')! as List).cast<Map<String, dynamic>>();
    for (final f in facts) {
      final t = f['touch'] as Map<String, dynamic>;
      final n = f['n'] as int;
      final [a, b] = (t['open'] as List).cast<int>();
      final [x, y] = (t['close'] as List).cast<int>();
      expect(1 <= a && a <= b && b <= count(n), isTrue, reason: '$n open');
      expect(1 <= x && x <= y && y <= count(n), isTrue, reason: '$n close');
      expect((t['text'] as String).length, greaterThan(30));
    }
  });

  test('the prayer explained cites a source or a verse for every step', () {
    final sections = ((readJson('assets/content/understand.json')! as Map<String, dynamic>)['sections'] as List)
        .cast<Map<String, dynamic>>();
    expect(sections.length, 3);
    for (final s in sections) {
      for (final item in (s['items'] as List).cast<Map<String, dynamic>>()) {
        final src = item['src'] as String?;
        final ayah = (item['ayah'] as List?)?.cast<int>();
        expect(src != null || ayah != null, isTrue, reason: item['t'] as String);
        if (src != null) expect(source.hasMatch(src), isTrue, reason: src);
        if (ayah != null) expect(ayah[1] <= ayah[2] && ayah[2] <= count(ayah[0]), isTrue);
      }
    }
  });
}
