import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

/// A few plain facts about the reader's day, so Rafiq can encourage the next
/// small step. Only first names and counts are shared, never contact details.
Future<String> describeReader(WidgetRef ref) async {
  final store = ref.read(storeProvider);
  final now = store.now;
  final lines = <String>[];
  try {
    final profile = await store.adultProfile();
    final name = profile?.name?.trim().split(' ').first;
    if (name != null && name.isNotEmpty) lines.add('first name (use exactly as written): $name');
    if (profile?.gender case 'f' || 'm') lines.add('address as: ${profile!.gender == 'f' ? 'female' : 'male'}');

    final hijri = HijriDate.fromGregorian(now);
    lines.add(
      'local time: ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}, '
      'weekday ${now.weekday} (1 = Monday), hijri ${hijri.day}/${hijri.month}/${hijri.year}',
    );

    final schedule = ref.read(scheduleProvider);
    final day = schedule.day(now);
    final logs = await store.prayerLogs(now, now);
    final due = [for (final p in Prayer.values) if (!day.timeOf(p).isAfter(now)) p];
    final logged = [for (final p in due) if (logs.containsKey('${dateKey(now)}:${p.index}')) p.name];
    final missing = [for (final p in due) if (!logs.containsKey('${dateKey(now)}:${p.index}')) p.name];
    final next = schedule.next(now);
    lines.add('prayers logged today: ${logged.isEmpty ? 'none yet' : logged.join(', ')}');
    if (missing.isNotEmpty) lines.add('prayers due but not logged yet: ${missing.join(', ')}');
    lines.add('next prayer: ${next.prayer.name} in ${next.at.difference(now).inMinutes} minutes');

    final khatma = await store.khatma();
    if (khatma != null) lines.add('khatma plan: ${khatma.pagesRead} of ${khatma.totalPages} pages read');

    final habit = await store.activeHabit();
    if (habit != null) {
      final progress = await store.habitProgress(habit.id);
      lines.add('habit being built: ${habit.title} (done today: ${progress.isDone(now)})');
    }

    final qada = await store.setting('qada_plan');
    if (qada != null) {
      final left = ((jsonDecode(qada) as Map<String, dynamic>)['left'] as List).cast<int>();
      lines.add('missed prayers and fasts still to make up: ${left.fold(0, (a, b) => a + b)}');
    }

    final reviews = (await store.dueReviews()).length;
    if (reviews > 0) lines.add('memorisation reviews due today: $reviews');

    final tadabbur = await store.setting('tadabbur_page');
    if (tadabbur != null) lines.add('daily reflection reached mushaf page $tadabbur of 604');
  } on Object {
    // Whatever could be gathered is enough; Rafiq still answers without it.
  }
  return lines.join('\n');
}
