import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/domain/qiyam_plan.dart';

/// The reader's day as Rafiq knows it, read once from the encrypted database
/// and kept until something in the store changes. Rebuilding this before every
/// send meant about eight SQLCipher queries in the middle of the reply path.
class ReaderFacts {
  const ReaderFacts({
    required this.day,
    this.name,
    this.gender,
    this.logs = const {},
    this.khatmaRead,
    this.khatmaTotal,
    this.habitTitle,
    this.habitDone = false,
    this.qadaLeft,
    this.reviews = 0,
    this.tadabbur,
    this.week,
    this.memorised = 0,
    this.adhkarToday = const {},
    this.lastRead,
    this.qiyam,
  });

  /// The day the prayer log belongs to, so a session left open overnight does
  /// not report yesterday's prayers as today's.
  final String day;
  final String? name;
  final String? gender;
  final Map<String, PrayerState> logs;
  final int? khatmaRead;
  final int? khatmaTotal;
  final String? habitTitle;
  final bool habitDone;
  final int? qadaLeft;
  final int reviews;

  /// The page the reader last reached, as the setting stores it.
  final String? tadabbur;

  /// The last seven days: prayers on time, pages read, verses learned.
  final ProgressSummary? week;

  /// Verses in the memorisation list.
  final int memorised;

  /// Adhkar sets the reader has opened today ('morning', 'evening', ...).
  final Set<String> adhkarToday;

  /// Where the reader stopped in the mushaf, as surah and ayah.
  final (int, int)? lastRead;

  /// Where the reader stands with night prayer.
  final QiyamStanding? qiyam;
}

const _trackedAdhkar = ['morning', 'evening', 'sleep', 'prayer'];

/// Today's date, recomputed on the minute tick but only notifying when the day
/// actually turns over.
final rafiqDayProvider = Provider<String>((ref) {
  ref.watch(minuteProvider);
  return dateKey(ref.read(storeProvider).now);
});

/// Read once per change of day or change of data, not once per question.
final readerFactsProvider = FutureProvider<ReaderFacts>((ref) async {
  ref.watch(revisionProvider);
  final day = ref.watch(rafiqDayProvider);
  final store = ref.read(storeProvider);
  final now = store.now;
  try {
    final profile = await store.adultProfile();
    final logs = await store.prayerLogs(now, now);
    final khatma = await store.khatma();
    final habit = await store.activeHabit();
    final progress = habit == null ? null : await store.habitProgress(habit.id);
    final qada = await store.setting('qada_plan');
    final reviews = (await store.dueReviews()).length;
    final tadabbur = await store.setting('tadabbur_page');
    final week = await store.progress(7);
    final memorised = (await store.hifzItems()).length;
    final adhkar = {
      for (final category in _trackedAdhkar)
        if ((await store.adhkarCounts(category)).values.any((c) => c > 0)) category,
    };
    final position = await store.readPosition();
    final month = now.subtract(const Duration(days: 30));
    final qiyam = QiyamStanding.of(
      now: now,
      prayed: await store.eventsSince('qiyam', month),
      visits: [for (final (at, _) in await store.eventsSince('qiyam_seen', month)) at],
    );
    return ReaderFacts(
      day: day,
      name: profile?.name,
      gender: profile?.gender,
      logs: logs,
      khatmaRead: khatma?.pagesRead,
      khatmaTotal: khatma?.totalPages,
      habitTitle: habit?.title,
      habitDone: progress?.isDone(now) ?? false,
      qadaLeft: qada == null ? null : _qadaLeft(qada),
      reviews: reviews,
      tadabbur: tadabbur,
      week: week,
      memorised: memorised,
      adhkarToday: adhkar,
      lastRead: position == null ? null : (position['surah']! as int, position['ayah']! as int),
      qiyam: qiyam,
    );
  } on Object {
    // Whatever could be gathered is enough; Rafiq still answers without it.
    return ReaderFacts(day: day);
  }
});

/// A few plain facts about the reader's day, so Rafiq can encourage the next
/// small step. Only first names and counts are shared, never contact details.
/// The lines that move with the clock are built here from the cached facts, so
/// the snapshot never goes stale while staying cheap to produce.
String describeReader(ReaderFacts facts, {required DateTime now, required PrayerSchedule schedule}) {
  final lines = <String>[];
  final name = facts.name?.trim().split(' ').first;
  if (name != null && name.isNotEmpty) lines.add('first name (use exactly as written): $name');
  if (facts.gender case 'f' || 'm') lines.add('address as: ${facts.gender == 'f' ? 'female' : 'male'}');

  final hijri = HijriDate.fromGregorian(now);
  lines.add(
    'local time: ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}, '
    'weekday ${now.weekday} (1 = Monday), hijri ${hijri.day}/${hijri.month}/${hijri.year}',
  );

  final key = dateKey(now);
  final logs = facts.day == key ? facts.logs : const <String, PrayerState>{};
  final day = schedule.day(now);
  final due = [
    for (final p in Prayer.values)
      if (!day.timeOf(p).isAfter(now)) p,
  ];
  final logged = [
    for (final p in due)
      if (logs.containsKey('$key:${p.index}')) p.name,
  ];
  final missing = [
    for (final p in due)
      if (!logs.containsKey('$key:${p.index}')) p.name,
  ];
  final next = schedule.next(now);
  lines.add('prayers logged today: ${logged.isEmpty ? 'none yet' : logged.join(', ')}');
  if (missing.isNotEmpty) lines.add('prayers due but not logged yet: ${missing.join(', ')}');
  lines.add('next prayer: ${next.prayer.name} in ${next.at.difference(now).inMinutes} minutes');

  if (facts.khatmaRead != null && facts.khatmaTotal != null) {
    lines.add('khatma plan: ${facts.khatmaRead} of ${facts.khatmaTotal} pages read');
  }
  if (facts.habitTitle != null) lines.add('habit being built: ${facts.habitTitle} (done today: ${facts.habitDone})');
  if (facts.qadaLeft case final left?) lines.add('missed prayers and fasts still to make up: $left');
  if (facts.reviews > 0) lines.add('memorisation reviews due today: ${facts.reviews}');
  if (facts.tadabbur != null) lines.add('daily reflection reached mushaf page ${facts.tadabbur} of 604');
  if (facts.day == key) {
    final opened = [
      for (final a in _trackedAdhkar)
        if (facts.adhkarToday.contains(a)) a,
    ];
    lines.add('adhkar opened today: ${opened.isEmpty ? 'none yet' : opened.join(', ')}');
  }
  if (facts.lastRead case (final surah, final ayah))
    lines.add('last place read in the mushaf: surah $surah, ayah $ayah');
  if (facts.memorised > 0) lines.add('verses memorised so far: ${facts.memorised}');
  if (facts.qiyam case final q?) {
    lines.add(switch (q.mood) {
      QiyamMood.start => 'night prayer (qiyam): never marked yet',
      QiyamMood.prayedLastNight => 'night prayer (qiyam): prayed last night, ${q.streak} nights in a row',
      QiyamMood.meantToYesterday => 'night prayer (qiyam): opened the qiyam page yesterday but did not pray',
      QiyamMood.slipped => 'night prayer (qiyam): last prayed ${q.daysSince} nights ago',
      QiyamMood.away => 'night prayer (qiyam): has not prayed for ${q.daysSince} nights',
    });
  }
  if (facts.week case final w?) {
    lines.add(
      'last 7 days: ${w.onTime} prayers on time (fajr ${w.fajr}), ${w.pages} mushaf pages read, '
      '${w.ayahs} verses learned, ${w.duas} duas read, ${w.qiyam} nights of qiyam marked as prayed, '
      'app opened on ${w.opens} occasions',
    );
    if (w.weekly.length == 4) lines.add('prayers logged per week, oldest to this week: ${w.weekly.join(', ')}');
  }
  return lines.join('\n');
}

int? _qadaLeft(String raw) {
  try {
    final left = ((jsonDecode(raw) as Map<String, dynamic>)['left'] as List).cast<int>();
    return left.fold<int>(0, (a, b) => a + b);
  } on Object {
    return null;
  }
}
