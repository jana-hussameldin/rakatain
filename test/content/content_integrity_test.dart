import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';

import '../support/repo.dart';

/// Religious content is the product. These checks keep every verse tied to the
/// mushaf text, every hadith tied to a source, and every link pointing at a
/// screen that exists.
void main() {
  final quran = QuranData.fromJson(readJson('assets/content/quran.json')! as Json);
  final hadith = (readJson('assets/content/hadith.json')! as Map).cast<String, Map<String, dynamic>>();

  bool weak(String id) => (hadith[id]!['grade'] as String? ?? '').contains('ضعيف');

  group('mushaf', () {
    test('the verse text matches its recorded fingerprint', () {
      // docs/quran.sha256 is the SHA-256 of every verse, in order, joined with
      // nothing between them, exactly as stored in the bundled file.
      final raw = readJson('assets/content/quran.json')! as Map<String, dynamic>;
      final text = StringBuffer();
      for (final s in raw['surahs'] as List) {
        for (final a in (s as Map)['ayahs'] as List) {
          text.write(a);
        }
      }
      final recorded = readText('docs/quran.sha256').trim().split(RegExp(r'\s+')).first;
      expect(sha256.convert(utf8.encode(text.toString())).toString(), recorded);
    });

    test('114 surahs and 6236 verses', () {
      var total = 0;
      for (var s = 1; s <= 114; s++) {
        total += quran.surah(s).count;
      }
      expect(total, 6236);
    });

    test('pages run from 1 to 604 in reading order', () {
      expect(quran.pageOf(1, 1), 1);
      expect(quran.pageOf(114, 6), 604);
      var last = 1;
      for (var s = 1; s <= 114; s++) {
        for (var a = 1; a <= quran.surah(s).count; a++) {
          final p = quran.pageOf(s, a);
          expect(p >= last, isTrue, reason: '$s:$a');
          last = p;
        }
      }
    });

    test('no character the mushaf font cannot draw is left in the text', () {
      for (var s = 1; s <= 114; s++) {
        for (var a = 1; a <= quran.surah(s).count; a++) {
          expect(quran.ayah(s, a).contains('ٞ'), isFalse, reason: '$s:$a');
        }
      }
    });

    test('slices are exact word ranges with nothing added', () {
      final words = quran.ayah(2, 255).split(' ');
      expect(quran.slice(2, 255, 2, 5), words.sublist(2, 5).join(' '));
      expect(quran.slice(2, 255, 0, null), quran.ayah(2, 255));
    });
  });

  group('hadith', () {
    test('every hadith names at least one source', () {
      for (final MapEntry(:key, :value) in hadith.entries) {
        expect((value['src'] as List?)?.isNotEmpty ?? false, isTrue, reason: key);
        expect((value['text'] as String).trim(), isNotEmpty, reason: key);
      }
    });
  });

  group('verse references', () {
    void checkVerse(List<dynamic> q, String where) {
      final s = q[0] as int, a = q[1] as int;
      expect(s, inInclusiveRange(1, 114), reason: where);
      expect(a, inInclusiveRange(1, quran.surah(s).count), reason: where);
      if (q.length > 2) {
        final words = quran.ayah(s, a).split(' ').length;
        final from = q[2] as int;
        final until = q.length > 3 ? q[3] as int? : null;
        expect(from, inInclusiveRange(0, words - 1), reason: where);
        if (until != null) expect(until, inInclusiveRange(from + 1, words), reason: where);
      }
    }

    test('the loading lines point at real verses and authentic hadith only', () {
      final lines = (readJson('assets/content/daily.json')! as List).cast<Map<String, dynamic>>();
      expect(lines.length, greaterThanOrEqualTo(365));
      for (final line in lines) {
        if (line['q'] != null) {
          checkVerse(line['q'] as List, 'daily $line');
        } else {
          final id = line['h'] as String;
          expect(hadith.containsKey(id), isTrue, reason: id);
          expect(weak(id), isFalse, reason: id);
        }
      }
    });

    test('the day\'s message covers a year with whole verses and Bukhari or Muslim hadith', () {
      final lines = (readJson('assets/content/daily_message.json')! as List).cast<Map<String, dynamic>>();
      expect(lines.length, greaterThanOrEqualTo(365));
      const purposes = {'calm', 'dua', 'prayer', 'work', 'hope', 'trust', 'dhikr', 'sabr', 'shukr'};
      final taken = <(int, int)>{};
      for (final line in lines) {
        expect(purposes, contains(line['t']), reason: '$line');
        if (line['q'] != null) {
          // Surah, first and last verse.
          final q = (line['q'] as List).cast<int>();
          expect(q.length, 3, reason: '$line');
          expect(q[2], greaterThanOrEqualTo(q[1]), reason: '$line');
          // Part of a verse only where those words stand on their own.
          if (line['w'] case final List w) {
            final words = quran.ayah(q[0], q[1]).split(' ').length;
            expect(w[0] as int, inInclusiveRange(1, words - 1), reason: '$line');
            if (w[1] != null) {
              expect(q[2], q[1], reason: '$line');
              expect(w[1] as int, inInclusiveRange((w[0] as int) + 1, words), reason: '$line');
            }
          }
          for (var a = q[1]; a <= q[2]; a++) {
            expect(quran.ayah(q[0], a), isNotEmpty, reason: '$line');
            // No verse is given twice in the year.
            expect(taken.add((q[0], a)), isTrue, reason: '$line');
          }
        } else {
          final id = line['h'] as String;
          expect(hadith.containsKey(id), isTrue, reason: id);
          expect(weak(id), isFalse, reason: id);
          for (final src in (hadith[id]!['src'] as List).cast<String>()) {
            expect(RegExp('^(البخاري|مسلم) ').hasMatch(src), isTrue, reason: id);
          }
        }
      }
    });

    test('the web start screen quotes the mushaf word for word', () {
      final page = File('web/index.html').readAsStringSync();
      final words = quran.ayah(13, 28).split(' ');
      expect(page, contains(words.sublist(words.length - 5).join(' ')));
    });

    test('the start screen rotates through 365 whole verses, each exactly as in the mushaf', () {
      final page = File('web/index.html').readAsStringSync();
      final list = RegExp(r'var verses = (\[.*?\]);\n', dotAll: true).firstMatch(page)!.group(1)!;
      final verses = (jsonDecode(list) as List).cast<List<dynamic>>();
      expect(verses.length, 365);
      expect(verses.map((v) => v[0]).toSet().length, 365);
      String digits(String s) => s.split('').map((c) {
        final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
        return i < 0 ? c : '$i';
      }).join();
      for (final v in verses) {
        final ref = (v[1] as String).split(' ');
        final number = int.parse(digits(ref.last));
        final name = ref.sublist(0, ref.length - 1).join(' ');
        final surah = quran.surahs.indexWhere((s) => s.name == name) + 1;
        expect(surah, greaterThan(0), reason: v[1] as String);
        expect(v[0], quran.ayah(surah, number), reason: v[1] as String);
      }
    });

    test('every dua points at a real verse or an authentic hadith', () {
      for (final situation in (readJson('assets/content/duas.json')! as List).cast<Map<String, dynamic>>()) {
        for (final item in (situation['items'] as List).cast<Map<String, dynamic>>()) {
          final q = item['quran'] as Map<String, dynamic>?;
          if (q != null) {
            checkVerse([
              q['s'],
              q['a'],
              if (q['from'] != null || q['until'] != null) ...[q['from'] ?? 0, q['until']],
            ], '${situation['key']}');
            expect(q['b'] as int? ?? q['a'] as int, greaterThanOrEqualTo(q['a'] as int));
          } else {
            final id = item['hadith'] as String;
            expect(hadith.containsKey(id), isTrue, reason: id);
            expect(weak(id), isFalse, reason: id);
          }
        }
      }
    });

    test('every habit cites a hadith that exists', () {
      for (final h in (readJson('assets/content/habits.json')! as List).cast<Map<String, dynamic>>()) {
        final id = h['hadith'] as String?;
        final verse = (h['verse'] as List?)?.cast<int>();
        // The habit list fails to load if any entry has no evidence at all.
        expect(id != null || verse != null, isTrue, reason: '${h['key']} has no evidence');
        if (id != null) expect(hadith.containsKey(id), isTrue, reason: '${h['key']} -> $id');
        if (verse != null) {
          expect(verse.length, 2, reason: '${h['key']}');
          expect(verse[0], inInclusiveRange(1, 114), reason: '${h['key']}');
        }
      }
    });
  });

  group('study material', () {
    void checkSpan(List<dynamic> v, String where) {
      final s = v[0] as int, a = v[1] as int, b = v[2] as int;
      expect(s, inInclusiveRange(1, 114), reason: where);
      expect(a, inInclusiveRange(1, quran.surah(s).count), reason: where);
      expect(b, inInclusiveRange(a, quran.surah(s).count), reason: where);
    }

    test('every near-repeat group points at real verses in more than one place', () {
      final data = readJson('assets/content/mutashabihat.json')! as Map<String, dynamic>;
      final groups = data['groups'] as List;
      expect(groups.length, greaterThan(600));
      for (final (i, g) in groups.indexed) {
        expect((g as List).length, greaterThanOrEqualTo(2), reason: 'group $i');
        for (final v in g) {
          checkSpan(v as List, 'group $i');
        }
      }
      for (final st in (data['stories'] as List).cast<Map<String, dynamic>>()) {
        for (final v in st['refs'] as List) {
          checkSpan(v as List, st['title'] as String);
        }
      }
    });

    test('the daily reflections cover the mushaf page by page without gaps', () {
      final pages = ((readJson('assets/content/tadabbur/index.json')! as Map)['pages'] as List).cast<List<dynamic>>();
      expect(pages.length, 604);
      var next = (1, 1);
      for (final (i, p) in pages.indexed) {
        expect((p[0] as int, p[1] as int), next, reason: 'page ${i + 1}');
        final (s, a) = (p[2] as int, p[3] as int);
        next = a == quran.surah(s).count ? (s + 1, 1) : (s, a + 1);
        final body = readJson('assets/content/tadabbur/${i + 1}.json')! as Map<String, dynamic>;
        expect((body['pauses'] as List).isNotEmpty, isTrue, reason: 'page ${i + 1}');
      }
      expect(next, (115, 1));
    });

    test('every dhikr has a source and real verses', () {
      final adhkar = (readJson('assets/content/adhkar.json')! as Map).cast<String, List<dynamic>>();
      for (final MapEntry(:key, :value) in adhkar.entries) {
        final ids = <String>{};
        for (final z in value.cast<Map<String, dynamic>>()) {
          expect(ids.add(z['id'] as String), isTrue, reason: '$key ${z['id']}');
          expect((z['src'] as List).isNotEmpty, isTrue, reason: '$key ${z['id']}');
          final q = z['quran'] as Map<String, dynamic>?;
          expect(q != null || (z['text'] as String? ?? '').isNotEmpty, isTrue, reason: '$key ${z['id']}');
          if (q != null) checkSpan([q['s'], q['a'], q['b']], '$key ${z['id']}');
        }
      }
    });

    test('every verse quoted in a quiz is word for word from the mushaf', () {
      final raw = readJson('assets/content/quran.json')! as Map<String, dynamic>;
      final verses = [
        for (final s in (raw['surahs'] as List).cast<Map<String, dynamic>>()) ...(s['ayahs'] as List).cast<String>(),
      ];
      for (final q in (readJson('assets/content/quiz.json')! as List).cast<Map<String, dynamic>>()) {
        for (final m in RegExp(
          '\u{FD3F}([^\u{FD3E}]+)\u{FD3E}',
          unicode: true,
        ).allMatches('${q['q']} ${q['explain']}')) {
          expect(verses.any((v) => v.contains(m.group(1)!)), isTrue, reason: m.group(1));
        }
      }
    });

    test('story chapters and listening tracks point at real verses', () {
      final chapters = readJson('assets/content/chapters.json')! as Map<String, dynamic>;
      for (final kind in chapters.values.cast<Map<String, dynamic>>()) {
        for (final MapEntry(:key, :value) in kind.entries) {
          for (final c in (value as List).cast<Map<String, dynamic>>()) {
            expect((c['b'] as String).trim(), isNotEmpty, reason: key);
            if (c['q'] case final List<dynamic> q) checkSpan(q, '$key ${c['t']}');
          }
        }
      }
      for (final t in (readJson('assets/content/tracks.json')! as List).cast<Map<String, dynamic>>()) {
        for (final p in t['passages'] as List) {
          checkSpan(p as List, t['key'] as String);
        }
      }
    });

    test('no weak or merely sound-graded saying is carried', () {
      final weakIds = ((readJson('assets/content/library.json')! as Map)['weak'] as List).cast<String>();
      expect(weakIds, isEmpty);
      for (final MapEntry(:key, :value) in hadith.entries) {
        final grade = (value as Map)['grade'] as String? ?? '';
        expect(grade.contains('ضعيف') || grade.contains('موضوع') || grade == 'حسن', isFalse, reason: key);
      }
    });
  });

  group('navigation targets in content', () {
    final patterns = RegExp(r"AppRoute\(\s*'([^']+)'")
        .allMatches(readText('lib/app/routes.dart'))
        .map((m) => RegExp('^${m.group(1)!.replaceAll(RegExp(r':\w+'), r'[^/]+')}\$'))
        .toList();

    bool exists(String route) => patterns.any((p) => p.hasMatch(route.split('?').first));

    test('the app map Rafiq uses only opens real screens', () {
      for (final e in (readJson('assets/content/guide.json')! as List).cast<Map<String, dynamic>>()) {
        expect(exists(e['route'] as String), isTrue, reason: e['route'] as String);
      }
    });

    test('habit shortcuts only open real screens', () {
      for (final h in (readJson('assets/content/habits.json')! as List).cast<Map<String, dynamic>>()) {
        final route = h['route'] as String?;
        if (route != null) expect(exists(route), isTrue, reason: route);
      }
    });
  });

  group('children', () {
    final values = (readJson('assets/content/kid_values.json')! as List).cast<Map<String, dynamic>>();
    final tales = (readJson('assets/content/kid_tales.json')! as Map).cast<String, Map<String, dynamic>>();

    void checkQuiz(Map<String, dynamic> q, String where) {
      final options = (q['o'] as List).cast<String>();
      expect(options.length, greaterThanOrEqualTo(2), reason: where);
      expect(options.toSet().length, options.length, reason: where);
      expect(q['a'], inInclusiveRange(0, options.length - 1), reason: where);
    }

    test('every value has art, a quiz, and a verse or a sourced hadith', () {
      expect(values.length, greaterThanOrEqualTo(30));
      expect(values.map((v) => v['key']).toSet().length, values.length);
      for (final v in values) {
        final key = v['key'] as String;
        expect(File('assets/kid_art/${v['art']}.svg').existsSync(), isTrue, reason: key);
        checkQuiz(v['quiz'] as Map<String, dynamic>, key);
        final ayah = (v['ayah'] as List?)?.cast<int>();
        final h = v['hadith'] as Map<String, dynamic>?;
        expect(ayah != null || h != null, isTrue, reason: key);
        if (ayah != null) {
          final words = quran.ayah(ayah[0], ayah[1]).split(' ');
          expect(ayah[2], inInclusiveRange(0, words.length - 1), reason: key);
          expect(ayah[3], inInclusiveRange(ayah[2] + 1, words.length), reason: key);
        } else {
          final cited = RegExp(r'^(البخاري|مسلم|الترمذي|النسائي|أبو داود|ابن ماجه) \d+');
          expect(cited.hasMatch(h!['src'] as String), isTrue, reason: key);
        }
      }
    });

    test('every tale for children has its told version', () {
      final stories = (readJson('assets/content/stories.json')! as List).cast<Map<String, dynamic>>();
      for (final s in stories.where((s) => s['cat'] != 'quran')) {
        final t = tales[s['key']];
        expect(t, isNotNull, reason: s['key'] as String);
        expect(File('assets/kid_art/${t!['art']}.svg').existsSync(), isTrue, reason: s['key'] as String);
        expect((t['tell'] as List).isNotEmpty, isTrue);
        checkQuiz(t['quiz'] as Map<String, dynamic>, s['key'] as String);
      }
    });
  });

  test('every verse listed for a name holds that name', () {
    final mentions = (readJson('assets/content/quran_mentions.json')! as Map).cast<String, Map<String, dynamic>>();
    expect(mentions['lut']!['places'], hasLength(27));
    expect(mentions['adam']!['places'], hasLength(25));
    expect(mentions['muhammad']!['places'], hasLength(4));
    for (final MapEntry(:key, :value) in mentions.entries) {
      for (final p in (value['places'] as List).cast<List>()) {
        expect(quran.isValid(p[0] as int, p[1] as int), isTrue, reason: '$key $p');
      }
    }
  });
}
