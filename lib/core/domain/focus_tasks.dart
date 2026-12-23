import 'package:rakatain/core/domain/prayer_schedule.dart';

/// When a task is meant to be done: at any time, or just before or after one
/// of the five prayers.
class TaskSlot {
  const TaskSlot.any() : prayer = null, after = false;
  const TaskSlot.before(Prayer this.prayer) : after = false;
  const TaskSlot.after(Prayer this.prayer) : after = true;

  final Prayer? prayer;
  final bool after;

  static TaskSlot parse(String? raw) {
    final parts = (raw ?? '').split(':');
    final prayer = parts.length == 2 ? Prayer.values.where((p) => p.name == parts[1]).firstOrNull : null;
    if (prayer == null) return const TaskSlot.any();
    return parts[0] == 'after' ? TaskSlot.after(prayer) : TaskSlot.before(prayer);
  }

  String get id => prayer == null ? 'any' : '${after ? 'after' : 'before'}:${prayer!.name}';

  /// The moment the slot points at on [day]: the prayer time, or null for
  /// a task with no slot.
  DateTime? anchor(PrayerDay day) => prayer == null ? null : day.timeOf(prayer!);
}

/// One thing to get done today, worked on in timed focus sessions.
class FocusTask {
  const FocusTask({
    required this.id,
    required this.title,
    required this.minutes,
    required this.date,
    this.slot = const TaskSlot.any(),
    this.done = false,
  });

  factory FocusTask.fromJson(Map<String, dynamic> j) => FocusTask(
    id: j['id'] as String,
    title: j['title'] as String,
    minutes: (j['minutes'] as num?)?.toInt() ?? 25,
    date: j['date'] as String,
    slot: TaskSlot.parse(j['slot'] as String?),
    done: j['done'] as bool? ?? false,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'minutes': minutes,
    'date': date,
    'slot': slot.id,
    'done': done,
  };

  final String id;
  final String title;
  final int minutes;

  /// The day it was planned for, as yyyy-mm-dd.
  final String date;
  final TaskSlot slot;
  final bool done;

  FocusTask copyWith({bool? done, String? date}) =>
      FocusTask(id: id, title: title, minutes: minutes, date: date ?? this.date, slot: slot, done: done ?? this.done);
}

/// Today's list in the order to do it: tasks tied to a prayer by the time of
/// that prayer (before it, then after it), the rest after them in the order
/// added, and finished tasks last.
List<FocusTask> orderTasks(List<FocusTask> tasks, PrayerDay day) {
  int rank(FocusTask t) {
    final at = t.slot.anchor(day);
    if (at == null) return 1 << 40;
    return at.millisecondsSinceEpoch ~/ 60000 * 2 + (t.slot.after ? 1 : 0);
  }

  final indexed = tasks.indexed.toList()
    ..sort((a, b) {
      if (a.$2.done != b.$2.done) return a.$2.done ? 1 : -1;
      final r = rank(a.$2).compareTo(rank(b.$2));
      return r != 0 ? r : a.$1.compareTo(b.$1);
    });
  return [for (final (_, t) in indexed) t];
}

/// When a session started now should end: after its minutes, or at the next
/// prayer if that comes first, so the prayer is never missed for work.
DateTime sessionEnd(DateTime now, int minutes, DateTime nextPrayer) {
  final planned = now.add(Duration(minutes: minutes));
  return nextPrayer.isAfter(now) && nextPrayer.isBefore(planned) ? nextPrayer : planned;
}

/// What a break offers, taking turns: a companion's story, then a surah's
/// opening and close, then a dua, so no two breaks in a row are alike.
enum BreakKind { companion, surah, dua }

BreakKind breakKind(int n) => BreakKind.values[n % BreakKind.values.length];
