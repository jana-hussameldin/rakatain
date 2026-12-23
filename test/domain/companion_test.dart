import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

import '../support/repo.dart';

void main() {
  final content = readJson('assets/content/companion.json')! as Map<String, dynamic>;
  final hadith = readJson('assets/content/hadith.json')! as Map<String, dynamic>;
  final quran = readJson('assets/content/quran.json')! as Map<String, dynamic>;
  final surahs = (quran['surahs'] as List).cast<Map<String, dynamic>>();
  final sound = [
    for (final MapEntry(:key, :value) in hadith.entries)
      if (!((value['grade'] as String?) ?? '').contains('ضعيف')) key,
  ];

  CompanionHadith? lookup(String id) {
    final h = hadith[id] as Map<String, dynamic>?;
    return h == null ? null : CompanionHadith(h['text'] as String, (h['src'] as List).first as String);
  }

  final planner = CompanionPlanner(
    content: content,
    hadith: lookup,
    hadithOfDay: (n) => lookup(sound[n % sound.length])!,
    surahName: (n) => surahs[n - 1]['name'] as String,
    surahWords: (n) => (surahs[n - 1]['ayahs'] as List).join(' ').split(' ').length,
  );

  PrayerDay cairo(DateTime date) => PrayerDay(
    date: date,
    fajr: DateTime(date.year, date.month, date.day, 5, 10),
    sunrise: DateTime(date.year, date.month, date.day, 6, 40),
    dhuhr: DateTime(date.year, date.month, date.day, 11, 55),
    asr: DateTime(date.year, date.month, date.day, 14, 45),
    maghrib: DateTime(date.year, date.month, date.day, 17, 0),
    isha: DateTime(date.year, date.month, date.day, 18, 20),
  );

  List<CompanionNotice> plan(DateTime date, {List<String> duas = const []}) =>
      planner.day(cairo(date), nightThird: DateTime(date.year, date.month, date.day + 1, 1, 30), duas: duas);

  test('every content line resolves its placeholders and every hadith it cites exists', () {
    for (var d = 0; d < 21; d++) {
      for (final notice in plan(DateTime(2026, 12, 1).add(Duration(days: d)), duas: const ['dua'])) {
        expect(notice.body.contains('{'), isFalse, reason: notice.body);
        expect(notice.title.isNotEmpty, isTrue);
      }
    }
    for (final slot in (content['slots'] as Map<String, dynamic>).values.cast<Map<String, dynamic>>()) {
      final ids = switch (slot['hadith']) {
        final String id => [id],
        final List<dynamic> ids => ids.cast<String>(),
        _ => const <String>[],
      };
      for (final id in ids) {
        expect(hadith.containsKey(id), isTrue, reason: id);
      }
    }
    expect(hadith.containsKey('kahfFriday'), isTrue);
  });

  test('a weekday is spread through the day, never more than about four hours apart while awake', () {
    final day = plan(DateTime(2026, 12, 7));
    expect(day.map((n) => n.slot).toList(), [
      'morning',
      'dhikr',
      'surah',
      'salawatDaily',
      'evening',
      'hadith',
      'mulk',
      'sleep',
      'night',
    ]);
    final mulk = day.firstWhere((n) => n.slot == 'mulk');
    expect(mulk.route, '/mushaf?surah=67&visit=1');
    expect(mulk.at.isBefore(day.firstWhere((n) => n.slot == 'sleep').at), isTrue);
    expect(day.firstWhere((n) => n.slot == 'morning').route, '/adhkar/morning');
    expect(day.firstWhere((n) => n.slot == 'evening').route, '/adhkar/evening');
    final awake = day.where((n) => n.slot != 'night').toList();
    for (var i = 1; i < awake.length; i++) {
      expect(awake[i].at.difference(awake[i - 1].at).inMinutes, lessThanOrEqualTo(240));
    }
  });

  test('Friday brings the salawat, al-Kahf and the last hour before maghrib with the reader\'s dua', () {
    final friday = plan(DateTime(2026, 12, 4), duas: const ['ya rabb']);
    final slots = friday.map((n) => n.slot).toList();
    for (final slot in ['salawat', 'jumuaHour', 'jumuaLast']) {
      expect(slots.contains(slot), isTrue, reason: slot);
    }
    expect(slots.contains('dhikr'), isFalse);
    expect(friday.firstWhere((n) => n.slot == 'surah').route, '/mushaf?surah=18&visit=1');
    final last = friday.firstWhere((n) => n.slot == 'jumuaLast');
    expect(last.at, DateTime(2026, 12, 4, 16, 48));
    expect(last.body, contains('ya rabb'));
  });

  test('Thursday night\'s last third calls to stand in prayer with al-Baqarah', () {
    final thursday = plan(DateTime(2026, 12, 10), duas: const ['ya rabb']);
    final qiyam = thursday.singleWhere((n) => n.slot == 'qiyam');
    expect(thursday.any((n) => n.slot == 'night'), isFalse);
    expect(qiyam.at, DateTime(2026, 12, 11, 1, 30));
    expect(qiyam.route, '/mushaf?surah=2&visit=1');
    expect(qiyam.body, contains('ya rabb'));
    expect(plan(DateTime(2026, 12, 9)).any((n) => n.slot == 'qiyam'), isFalse);
  });

  test('al-Mulk is no longer among the midday surahs, since it has its own night reminder', () {
    expect((content['surahs'] as List).contains(67), isFalse);
  });

  test('no slot says the same thing two days running', () {
    final days = [for (var d = 0; d < 60; d++) plan(DateTime(2026, 12, 1).add(Duration(days: d)))];
    for (var d = 1; d < days.length; d++) {
      for (final notice in days[d]) {
        final before = days[d - 1].where((n) => n.slot == notice.slot);
        for (final prior in before) {
          expect(prior.body == notice.body, isFalse, reason: '${notice.slot} on day $d');
        }
      }
    }
  });

  test('the dhikr and surah lines do not come back within a week', () {
    for (final slot in ['dhikr', 'surah']) {
      final seen = <String, int>{};
      for (var d = 0; d < 90; d++) {
        final date = DateTime(2026, 12, 1).add(Duration(days: d));
        for (final n in plan(date).where((n) => n.slot == slot)) {
          final last = seen[n.body];
          if (last != null) expect(d - last, greaterThanOrEqualTo(7), reason: '$slot: ${n.body}');
          seen[n.body] = d;
        }
      }
    }
  });

  test('the adhan notice carries the reader\'s dua, or a plain reminder without one', () {
    final date = DateTime(2026, 12, 7);
    expect(planner.adhanBody(date, 0, const ['my dua']), contains('my dua'));
    expect(planner.adhanBody(date, 0, const []).isNotEmpty, isTrue);
  });

  test('after each prayer comes a cited dhikr, and the unanswered-dua promise carries its source', () {
    final date = DateTime(2026, 12, 13);
    final after = {for (var p = 0; p < 5; p++) planner.afterPrayer(date, p, 'الظهر')};
    expect(after.length, greaterThan(1));
    for (final (title, body) in after) {
      expect(title, isNot(contains('{prayer}')));
      expect(RegExp(r'\(مسلم \d+\)').hasMatch(body), isTrue, reason: body);
    }
    for (var p = 0; p < 20; p++) {
      for (final duas in [
        const <String>[],
        const ['اللهم اشفِ أبي'],
      ]) {
        final body = planner.adhanBody(date.add(Duration(days: p)), p % 5, duas);
        if (body.replaceAll(RegExp('[\u064B-\u0652]'), '').contains('لا يرد')) expect(body, contains('أبو داود 521'));
      }
    }
  });

  test('the wudu call cites its hadith and the unprayed reminder names the prayer and its end', () {
    final date = DateTime(2026, 12, 13);
    for (var p = 0; p < 5; p++) {
      final (title, body) = planner.wudu(date.add(Duration(days: p)), p, 'العصر');
      expect(title, isNot(contains('{')));
      expect(RegExp(r'\(مسلم \d+\)').hasMatch(body), isTrue, reason: body);
    }
    final (title, body) = planner.pending(date, 'الظهر', 'العصر');
    expect(title, contains('الظهر'));
    expect(body, contains('أذان العصر'));
    expect(body, isNot(contains('{')));
    expect(planner.pending(date, 'الفجر', null).$2, contains('الشروق'));
  });

  test('the daily surah says what it is about and what reading it earns, with the source', () {
    final withFacts = CompanionPlanner(
      content: content,
      hadith: lookup,
      hadithOfDay: (n) => lookup(sound[n % sound.length])!,
      surahName: (n) => surahs[n - 1]['name'] as String,
      surahWords: (n) => (surahs[n - 1]['ayahs'] as List).join(' ').split(' ').length,
      surahFacts: (n) => SurahFacts(letters: 1075, theme: 'خلق الإنسان وابتلاؤه'),
    );
    final notices = withFacts.day(cairo(DateTime(2026, 12, 13)), nightThird: DateTime(2026, 12, 14, 2));
    final surah = notices.firstWhere((n) => n.slot == 'surah');
    expect(surah.body, contains('موضوعها: خلق الإنسان وابتلاؤه'));
    expect(surah.body, contains('أكثر من ١٠٠٠ حرف'));
    expect(surah.body, contains('(الترمذي 2910'));
  });

  test('sacred-month mornings quote the mushaf exactly and fasting eves cite their hadith', () {
    final withVerses = CompanionPlanner(
      content: content,
      hadith: lookup,
      hadithOfDay: (n) => lookup(sound[n % sound.length])!,
      surahName: (n) => surahs[n - 1]['name'] as String,
      surahWords: (n) => (surahs[n - 1]['ayahs'] as List).join(' ').split(' ').length,
      ayahText: (s, a) => ((surahs[s - 1]['ayahs'] as List)[a - 1] as String),
    );
    final verse = (surahs[8]['ayahs'] as List)[35] as String;
    var sacred = 0;
    var fasting = 0;
    for (var d = 0; d < 400; d++) {
      final date = DateTime(2026, 12, 1).add(Duration(days: d));
      final notices = withVerses.day(cairo(date), nightThird: date.add(const Duration(hours: 27)));
      final morning = notices.firstWhere((n) => n.slot == 'morning');
      expect(morning.title, contains('·'));
      final m = RegExp('﴿(.+)﴾').firstMatch(morning.body);
      if (m != null) {
        sacred++;
        expect(verse.contains(m.group(1)!), isTrue);
        expect(morning.body, contains('(التوبة ٣٦)'));
      }
      final sleep = notices.firstWhere((n) => n.slot == 'sleep');
      if (sleep.body.contains('غدًا')) {
        fasting++;
        expect(RegExp(r'\(الترمذي (761|747)').hasMatch(sleep.body), isTrue, reason: sleep.body);
      }
    }
    expect(sacred, greaterThan(0));
    expect(fasting, greaterThan(50));
  });

  test('every occasion of the Hijri year comes once a year, the evening before, with its source', () {
    final seen = <String>{};
    for (var d = 0; d < 400; d++) {
      final date = DateTime(2026, 12, 1).add(Duration(days: d));
      final times = cairo(date);
      // The reminders reserve twenty ids for each day.
      expect(plan(date, duas: const ['dua']).length, lessThanOrEqualTo(20));
      for (final notice in plan(date).where((n) => n.slot == 'occasion')) {
        seen.add(notice.title.contains('هلال') ? 'crescent' : notice.title);
        expect(notice.body.contains('{') || notice.title.contains('{'), isFalse, reason: notice.body);
        expect(
          RegExp(r'\((?:البخاري|مسلم|الترمذي|البقرة|التوبة) ').hasMatch(notice.body) || notice.title.contains('أضحى'),
          isTrue,
          reason: notice.body,
        );
        expect(notice.at.isAfter(times.fajr), isTrue);
      }
    }
    final titles = {for (final o in (content['occasions'] as List).cast<Map<String, dynamic>>()) o['title'] as String};
    for (final t in titles.where((t) => !t.contains('{'))) {
      expect(seen.contains(t), isTrue, reason: t);
    }
    expect(seen, contains('crescent'));
  });

  test('no fast is suggested for Ramadan, the Eids or the days of Tashreeq', () {
    for (var d = 0; d < 400; d++) {
      final date = DateTime(2026, 12, 1).add(Duration(days: d));
      final tomorrow = HijriDate.fromGregorian(date.add(const Duration(days: 1)));
      final forbidden =
          tomorrow.month == 9 ||
          (tomorrow.month == 10 && tomorrow.day == 1) ||
          (tomorrow.month == 12 && tomorrow.day >= 10 && tomorrow.day <= 13);
      if (!forbidden) continue;
      final sleep = plan(date).firstWhere((n) => n.slot == 'sleep');
      expect(sleep.body.contains('(الترمذي 747'), isFalse, reason: '$tomorrow');
      expect(plan(date).where((n) => n.title.contains('البيض')), isEmpty);
    }
  });

  test('comeback nudges alternate a mushaf-exact verse and a cited sound hadith without repeating', () {
    final withVerses = CompanionPlanner(
      content: content,
      hadith: lookup,
      hadithOfDay: (n) => lookup(sound[n % sound.length])!,
      surahName: (n) => surahs[n - 1]['name'] as String,
      surahWords: (n) => (surahs[n - 1]['ayahs'] as List).join(' ').split(' ').length,
      ayahText: (s, a) => ((surahs[s - 1]['ayahs'] as List)[a - 1] as String),
    );
    final slot = (content['slots'] as Map<String, dynamic>)['comeback'] as Map<String, dynamic>;
    final verses = (slot['verses'] as List).cast<List<dynamic>>();
    final hadith = (slot['sayings'] as List).cast<Map<String, dynamic>>();
    expect(verses.length, greaterThanOrEqualTo(200));
    expect(hadith.length, greaterThanOrEqualTo(200));
    expect(verses.map((v) => '${v[0]}:${v[1]}').toSet().length, verses.length);
    expect(hadith.map((h) => h['text']).toSet().length, hadith.length);
    for (final h in hadith) {
      expect(
        RegExp(r'^(البخاري \d+|مسلم \d+|متفق عليه|البخاري|مسلم)$').hasMatch(h['src'] as String),
        isTrue,
        reason: '$h',
      );
    }
    final bodies = <String>{};
    for (var n = 0; n < 400; n++) {
      final (title, body, route) = withVerses.comeback(n);
      expect(n.isEven ? route.startsWith('/mushaf?surah=') : route == '/sunnah', isTrue);
      expect(title, isNotEmpty);
      expect(body.contains(n.isEven ? '﴿' : '«'), isTrue, reason: body);
      bodies.add(body);
    }
    expect(bodies.length, 400);
  });

  test('minutes shown for a surah follow its length', () {
    expect(CompanionPlanner.minutesFor(70), 2);
    expect(CompanionPlanner.minutesFor(729), 11);
  });

  test('the web reminders carry the same verified content', () {
    final nudges = jsonDecode(readText('supabase/functions/push-nudge/nudges.json')) as Map<String, dynamic>;
    final slots = (nudges['slots'] as List).cast<Map<String, dynamic>>();
    expect(slots.map((s) => s['id']).toList(), [
      'qiyam',
      'morning',
      'dhikr',
      'surah',
      'evening',
      'hadith',
      'mulk',
      'sleep',
    ]);
    expect(slots.first['days'], [5]);
    for (final slot in slots) {
      expect((slot['messages'] as List).isNotEmpty, isTrue);
    }
  });
}
