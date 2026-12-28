import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/features/rafiq/rafiq_rules.dart';

void main() {
  final quran = QuranData.fromJson(
    jsonDecode(File('assets/content/quran.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final lexicon = jsonDecode(File('assets/content/rafiq.json').readAsStringSync()) as Map<String, dynamic>;
  final aliases = (lexicon['surahAliases'] as Map).cast<String, int>();

  String? command(String text) {
    final c = rafiqSurahCommand(quran, lexicon, text);
    return c == null ? null : '${c.act.name}:${c.surah}';
  }

  test('every surah plays, opens and is found by its own name', () {
    final failures = <String>[];
    for (final s in quran.surahs) {
      final name = s.name;
      final expectations = {
        'شغلي سورة $name': 'play:${s.number}',
        'رفيق شغل سورة $name': 'play:${s.number}',
        'عايز اسمع سورة $name': 'play:${s.number}',
        'افتح سورة $name': 'open:${s.number}',
        'افتحلي سورة $name': 'open:${s.number}',
        'سورة $name': 'open:${s.number}',
      };
      for (final MapEntry(:key, :value) in expectations.entries) {
        final got = command(key);
        if (got != value) failures.add('$key => $got (want $value)');
      }
      final named = quran.surahsNamed(name, aliases: aliases);
      if (named.isEmpty || named.first.number != s.number)
        failures.add('search $name => ${named.map((e) => e.number)}');
      final plain = normalizeArabic(name).replaceFirst(RegExp('^ال'), '').trim();
      final bare = quran.surahsNamed(plain, aliases: aliases);
      if (bare.isEmpty || bare.first.number != s.number) failures.add('search $plain => ${bare.map((e) => e.number)}');
      final number = quran.surahsNamed('${s.number}', aliases: aliases);
      if (number.length != 1 || number.first.number != s.number) failures.add('search ${s.number}');
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('everyday ways of asking', () {
    const cases = {
      'شغلي سورة يس': 'play:36',
      'شغلي يس': 'play:36',
      'شغل ياسين': 'play:36',
      'عايزة اسمع سورة الكهف': 'play:18',
      'اقرالي سورة الملك': 'play:67',
      'شغلي تبارك': 'play:67',
      'شغلي آل عمران': 'play:3',
      'شغلي سورة ال عمران': 'play:3',
      'شغلي قل هو الله احد': 'play:112',
      'شغلي سورة ق': 'play:50',
      'افتح يس': 'open:36',
      'افتحلي سورة البقره': 'open:2',
      'وديني سورة الرحمن': 'open:55',
      'يس': 'open:36',
      'ياسين': 'open:36',
      'الكهف': 'open:18',
      'سورة الفجر': 'open:89',
      'سورة يونس': 'open:10',
      'رفيق سورة مريم لو سمحت': 'open:19',
      'عم يتساءلون': 'open:78',
    };
    final failures = [
      for (final MapEntry(:key, :value) in cases.entries)
        if (command(key) != value) '$key => ${command(key)} (want $value)',
    ];
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('questions about a surah or other things are not commands', () {
    const cases = [
      'تفسير سورة يس',
      'معلومات عن سورة الكهف',
      'فضل سورة الملك',
      'سبب نزول سورة عبس',
      'سورة يس مكية ولا مدنية',
      'اشرحلي سورة الفاتحة',
      'الفجر',
      'صليت العصر',
      'يونس',
      'قصة يونس',
      'دعاء يونس',
      'ليس كمثله شيء',
      'قم الليل إلا قليلا',
      'عايز ادعي',
      'مواقيت الصلاة',
      'ق',
    ];
    final failures = [
      for (final text in cases)
        if (command(text) != null) '$text => ${command(text)}',
    ];
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('the surah list search puts the surah before verses', () {
    expect(quran.surahsNamed('يس', aliases: aliases).first.number, 36);
    expect(quran.surahsNamed('ياسين', aliases: aliases).first.number, 36);
    expect(quran.surahsNamed('سورة يس', aliases: aliases).first.number, 36);
    expect(quran.surahsNamed('البقر', aliases: aliases).first.number, 2);
    expect(quran.surahsNamed('٣٦', aliases: aliases).first.number, 36);
    // A name is found from its first letters, with or without the article.
    for (final typed in ['الو', 'الوا', 'الواق', 'وا', 'واق', 'الواقعة', 'واقعه']) {
      expect(quran.surahsNamed(typed, aliases: aliases).map((s) => s.number).toList(), contains(56), reason: typed);
    }
    expect(quran.surahsNamed('عمران', aliases: aliases).first.number, 3);
    expect(quran.surahsNamed('الكه', aliases: aliases).first.number, 18);
    // Verses where the letters begin a word come before "ليس".
    final hits = quran.search('يس');
    expect(hits.first.position.surah, 36);
    expect(hits.first.position.ayah, 1);
  });

  test('verses known by a name', () {
    expect(rafiqNamedVerses(lexicon, 'تفسير آية الكرسي'), [(surah: 2, ayah: 255)]);
    expect(rafiqNamedVerses(lexicon, 'خواتيم سورة البقرة'), [(surah: 2, ayah: 285), (surah: 2, ayah: 286)]);
    expect(rafiqNamedVerses(lexicon, 'آية النور'), [(surah: 24, ayah: 35)]);
    expect(rafiqNamedVerses(lexicon, 'سورة النور'), isEmpty);
  });
}
