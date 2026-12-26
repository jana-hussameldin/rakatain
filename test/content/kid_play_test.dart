import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';

void main() {
  final play = jsonDecode(File('assets/content/kid_play.json').readAsStringSync()) as Map<String, dynamic>;
  final quran = QuranData.fromJson(
    jsonDecode(File('assets/content/quran.json').readAsStringSync()) as Map<String, dynamic>,
  );

  test('every answer Rafiq gives a child rests on a verse or a cited hadith', () {
    for (final r in (play['rafiq'] as List).cast<Map<String, dynamic>>()) {
      final ayah = r['ayah'] as List?;
      final hadith = r['hadith'] as Map?;
      expect(ayah != null || hadith != null, isTrue, reason: r['q'] as String);
      if (ayah != null) {
        final words = quran.ayah(ayah[0] as int, ayah[1] as int).split(' ');
        final from = ayah[2] as int;
        final until = ayah[3] as int? ?? words.length;
        expect(from >= 0 && until <= words.length && from < until, isTrue, reason: r['q'] as String);
      }
      if (hadith != null) expect(RegExp(r'^(البخاري|مسلم) \d+$').hasMatch(hadith['src'] as String), isTrue);
    }
  });

  test('games have their pictures and a right answer', () {
    for (final m in (play['manners'] as List).cast<Map<String, dynamic>>()) {
      expect((m['o'] as List).length, 3);
      expect(m['a'], inInclusiveRange(0, 2));
    }
    for (final p in play['memory'] as List) {
      expect(File('assets/kid_art/${(p as List)[0]}.svg').existsSync(), isTrue, reason: '$p');
    }
    for (final r in (play['riddles'] as List).cast<Map<String, dynamic>>()) {
      expect(File('assets/kid_art/${r['art']}.svg').existsSync(), isTrue, reason: '$r');
    }
  });

  test('every told tale names its sources and recites real verses', () {
    final tales = jsonDecode(File('assets/content/kid_tales.json').readAsStringSync()) as Map<String, dynamic>;
    for (final MapEntry(:key, :value) in tales.entries) {
      final t = value as Map<String, dynamic>;
      expect((t['sources'] as List?)?.isNotEmpty ?? false, isTrue, reason: key);
      final v = (t['verses'] as List?)?.cast<int>();
      if (v == null) continue;
      expect(quran.isValid(v[0], v[1]) && quran.isValid(v[0], v[2]) && v[1] <= v[2], isTrue, reason: key);
    }
  });

  test('every tale explains its hard words, each one found in the telling', () {
    final tales = jsonDecode(File('assets/content/kid_tales.json').readAsStringSync()) as Map<String, dynamic>;
    String plain(String s) => s.replaceAll(RegExp('[\u064B-\u0652\u0670]'), '');
    for (final MapEntry(:key, :value) in tales.entries) {
      final t = value as Map<String, dynamic>;
      final words = ((t['words'] as List?) ?? const []).cast<Map<String, dynamic>>();
      expect(words, isNotEmpty, reason: key);
      final body = plain([t['title'], ...(t['tell'] as List), t['lesson']].join(' '));
      for (final w in words) {
        expect(body.contains(plain(w['w'] as String)), isTrue, reason: '$key ${w['w']}');
        expect((w['m'] as String).isNotEmpty, isTrue, reason: '$key ${w['w']}');
      }
    }
  });

  test('quiz and true-or-false cards each have a right answer, a lesson and no repeats', () {
    final quiz = (play['quiz'] as List).cast<Map<String, dynamic>>();
    for (final q in quiz) {
      final options = (q['o'] as List).cast<String>();
      expect(options.length, 3, reason: q['q'] as String);
      expect(options.toSet().length, 3, reason: q['q'] as String);
      expect(q['a'], inInclusiveRange(0, 2));
      expect((q['why'] as String).isNotEmpty, isTrue);
    }
    final claims = (play['truefalse'] as List).cast<Map<String, dynamic>>();
    for (final c in claims) {
      expect(c['t'], isA<bool>());
      expect((c['why'] as String).isNotEmpty, isTrue);
    }
    expect(quiz.map((q) => q['q']).toSet().length, quiz.length);
    expect(claims.map((c) => c['s']).toSet().length, claims.length);
    final manners = (play['manners'] as List).cast<Map<String, dynamic>>();
    expect(manners.map((m) => m['q']).toSet().length, manners.length);
  });
}
