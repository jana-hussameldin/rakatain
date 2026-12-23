import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/focus_tasks.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

void main() {
  final d = DateTime(2027, 1, 10);
  final day = PrayerDay(
    date: d,
    fajr: DateTime(2027, 1, 10, 5, 10),
    sunrise: DateTime(2027, 1, 10, 6, 40),
    dhuhr: DateTime(2027, 1, 10, 11, 55),
    asr: DateTime(2027, 1, 10, 14, 45),
    maghrib: DateTime(2027, 1, 10, 17),
    isha: DateTime(2027, 1, 10, 18, 20),
  );
  FocusTask t(String id, TaskSlot slot, {bool done = false}) =>
      FocusTask(id: id, title: id, minutes: 25, date: '2027-01-10', slot: slot, done: done);

  test('tasks follow the prayers, then the rest, then the finished', () {
    final ordered = orderTasks([
      t('free', const TaskSlot.any()),
      t('afterAsr', const TaskSlot.after(Prayer.asr)),
      t('done', const TaskSlot.before(Prayer.fajr), done: true),
      t('beforeAsr', const TaskSlot.before(Prayer.asr)),
      t('afterDhuhr', const TaskSlot.after(Prayer.dhuhr)),
    ], day);
    expect(ordered.map((e) => e.id).toList(), ['afterDhuhr', 'beforeAsr', 'afterAsr', 'free', 'done']);
  });

  test('a slot survives being saved and read back', () {
    final task = t('x', const TaskSlot.after(Prayer.maghrib));
    expect(FocusTask.fromJson(task.toJson().cast<String, dynamic>()).slot.id, 'after:maghrib');
    expect(TaskSlot.parse('nonsense').prayer, isNull);
  });

  test('a session ends at the adhan if the adhan comes first', () {
    final now = DateTime(2027, 1, 10, 11, 40);
    expect(sessionEnd(now, 25, day.dhuhr), day.dhuhr);
    expect(sessionEnd(now, 10, day.dhuhr), DateTime(2027, 1, 10, 11, 50));
  });

  test('breaks take turns', () {
    expect([for (var i = 0; i < 4; i++) breakKind(i)], [
      BreakKind.companion,
      BreakKind.surah,
      BreakKind.dua,
      BreakKind.companion,
    ]);
  });
}
