import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// A habit to build over Ramadan, one small step a week: the first week
/// asks little, the last asks the full measure.
class RamadanHabit {
  RamadanHabit.fromJson(Json j)
    : key = j['key'] as String,
      title = j['title'] as String,
      steps = (j['steps'] as List).cast<String>(),
      why = j['why'] as String?,
      route = j['route'] as String?;

  final String key;
  final String title;
  final List<String> steps;
  final String? why;
  final String? route;
}

/// Where the reader stands relative to Ramadan: the Gregorian day it starts
/// and, inside it, which day it is.
class RamadanTime {
  const RamadanTime({required this.start, required this.day});

  /// The coming (or current) 1 Ramadan.
  final DateTime start;

  /// 1 to 30 inside Ramadan, 0 before it.
  final int day;

  bool get inside => day > 0;

  /// The week's step: 0 before Ramadan and in its first week, 3 from day 22.
  int get week => inside ? ((day - 1) ~/ 7).clamp(0, 3) : 0;

  int daysLeft(DateTime today) => start.difference(today).inDays;

  static RamadanTime of(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final h = HijriDate.fromGregorian(today);
    if (h.month == 9)
      return RamadanTime(
        start: today.subtract(Duration(days: h.day - 1)),
        day: h.day,
      );
    final year = h.month < 9 ? h.year : h.year + 1;
    final g = HijriDate.toGregorian(year, 9, 1);
    return RamadanTime(start: DateTime(g.year, g.month, g.day), day: 0);
  }
}

String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

final ramadanHabitsProvider = FutureProvider<List<RamadanHabit>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/ramadan.json');
  return [for (final j in ((jsonDecode(raw) as Json)['habits'] as List).cast<Json>()) RamadanHabit.fromJson(j)];
});

/// The reader's chosen habits and the days each was done.
class RamadanProgress {
  const RamadanProgress(this.chosen, this.done);

  final List<String> chosen;
  final Map<String, List<String>> done;

  bool doneOn(DateTime day, String key) => done[_dayKey(day)]?.contains(key) ?? false;

  bool fullDay(DateTime day) => chosen.isNotEmpty && chosen.every((k) => doneOn(day, k));
}

final ramadanProgressProvider = FutureProvider.autoDispose<RamadanProgress>((ref) async {
  ref.watch(revisionProvider);
  final saved = await ref.read(storeProvider).jsonSetting('ramadan_plan');
  return RamadanProgress((saved['chosen'] as List? ?? const []).cast<String>(), {
    for (final MapEntry(:key, :value) in (saved['done'] as Map? ?? const {}).entries)
      key as String: (value as List).cast<String>(),
  });
});

Future<void> _save(WidgetRef ref, RamadanProgress p) async {
  final cutoff = DateTime.now().subtract(const Duration(days: 60));
  await ref.read(storeProvider).setJsonSetting('ramadan_plan', {
    'chosen': p.chosen,
    'done': {
      for (final MapEntry(:key, :value) in p.done.entries)
        if (DateTime.tryParse(key.split('-').map((s) => s.padLeft(2, '0')).join('-'))?.isAfter(cutoff) ?? true)
          key: value,
    },
  });
}

/// Ramadan as a few habits built step by step: pick up to three, tick them
/// each day, and watch the month fill in.
class RamadanPlanScreen extends ConsumerStatefulWidget {
  const RamadanPlanScreen({super.key});

  @override
  ConsumerState<RamadanPlanScreen> createState() => _RamadanPlanScreenState();
}

class _RamadanPlanScreenState extends ConsumerState<RamadanPlanScreen> {
  static const _max = 3;
  Set<String>? _picking;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final habits = ref.watch(ramadanHabitsProvider).valueOrNull;
    final progress = ref.watch(ramadanProgressProvider).valueOrNull;
    if (habits == null || progress == null) {
      return AppScreen(
        title: l.ramadanPlanTitle,
        children: const [Center(child: CircularProgressIndicator())],
      );
    }
    final picking = _picking ?? (progress.chosen.isEmpty ? <String>{} : null);
    if (picking != null) return _picker(context, habits, progress, picking);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final time = RamadanTime.of(today);
    final chosen = [
      for (final h in habits)
        if (progress.chosen.contains(h.key)) h,
    ];
    final fullDays = [for (var d = 0; d < 30; d++) progress.fullDay(time.start.add(Duration(days: d)))];
    final doneToday = chosen.where((h) => progress.doneOn(today, h.key)).length;

    return AppScreen(
      night: true,
      title: l.ramadanPlanTitle,
      trailing: BarIcon(
        Ic.settings2,
        label: l.ramadanPlanEdit,
        onTap: () => setState(() => _picking = {...progress.chosen}),
      ),
      children: [
        InfoCard(
          child: Column(
            children: [
              Heading(
                time.inside
                    ? l.ramadanPlanDay(toArabicDigits(time.day))
                    : l.ramadanPlanDaysLeft(toArabicDigits(time.daysLeft(today))),
                size: 13,
                center: true,
              ),
              SizedBox(height: 3.u),
              Muted(
                time.inside ? l.ramadanPlanWeek(toArabicDigits(time.week + 1)) : l.ramadanPlanWarmup,
                size: 9.5,
                center: true,
              ),
            ],
          ),
        ),
        SectionLabel(l.ramadanPlanToday(toArabicDigits(doneToday), toArabicDigits(chosen.length))),
        for (final h in chosen)
          _HabitToday(
            habit: h,
            step: h.steps[time.week.clamp(0, h.steps.length - 1)],
            done: progress.doneOn(today, h.key),
            onToggle: () async {
              final key = _dayKey(today);
              final list = [...?progress.done[key]];
              list.contains(h.key) ? list.remove(h.key) : list.add(h.key);
              await _save(ref, RamadanProgress(progress.chosen, {...progress.done, key: list}));
            },
          ),
        if (chosen.isNotEmpty && doneToday == chosen.length) InfoCard(child: Body(l.ramadanPlanAllDone, size: 10.5)),
        SectionLabel(l.ramadanPlanMonth),
        _MonthGrid(full: fullDays, today: time.inside ? time.day : 0),
        Muted(l.ramadanPlanMonthNote(toArabicDigits(fullDays.where((d) => d).length)), size: 9, center: true),
        if (!time.inside || time.day >= 20) ...[
          SectionLabel(l.ramadanPlanLastTen),
          const HadithCard('ramAshr', size: 11),
          const HadithCard('ramTaharraw', size: 11),
          const HadithCard('ramQadr', size: 11),
          const HadithCard('qadr', size: 11),
        ] else ...[
          const HadithCard('ramSiyam', size: 11),
          const HadithCard('ramFarha', size: 11),
        ],
        Muted(l.ramadanPlanGrowNote, size: 9, center: true),
      ],
    );
  }

  Widget _picker(BuildContext context, List<RamadanHabit> habits, RamadanProgress progress, Set<String> picking) {
    final l = context.l;
    return AppScreen(
      title: l.ramadanPlanTitle,
      footer: AppButton(
        l.ramadanPlanStart,
        onTap: picking.isEmpty
            ? null
            : () async {
                await _save(
                  ref,
                  RamadanProgress(habits.map((h) => h.key).where(picking.contains).toList(), progress.done),
                );
                if (mounted) setState(() => _picking = null);
              },
      ),
      children: [
        Heading(l.ramadanPlanPickTitle, size: 13),
        Muted(l.ramadanPlanPickBody, size: 9.8),
        for (final h in habits)
          OptionTile(
            h.title,
            sub: l.ramadanPlanFromTo(h.steps.first, h.steps.last),
            multi: true,
            selected: picking.contains(h.key),
            onTap: () => setState(() {
              final next = {...picking};
              if (!next.remove(h.key) && next.length < _max) next.add(h.key);
              _picking = next;
            }),
          ),
        Muted(l.ramadanPlanPickLimit(toArabicDigits(_max)), size: 9, center: true),
      ],
    );
  }
}

class _HabitToday extends StatelessWidget {
  const _HabitToday({required this.habit, required this.step, required this.done, required this.onToggle});

  final RamadanHabit habit;
  final String step;
  final bool done;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Pressable(
              onTap: onToggle,
              semanticLabel: step,
              child: Container(
                width: 26.u,
                height: 26.u,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AppColors.pine : null,
                  border: Border.all(color: done ? AppColors.pine : AppColors.nightMuted, width: 1.5),
                ),
                child: done ? Icon(Ic.check, size: 14.u, color: Colors.white) : null,
              ),
            ),
            SizedBox(width: 8.u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Muted(habit.title, size: 8.8), Heading(step, size: 11)],
              ),
            ),
            if (habit.route != null) Pill(context.l.open, size: 8.5, onTap: () => context.push(habit.route!)),
          ],
        ),
        if (habit.why != null) ...[SizedBox(height: 4.u), HadithCard(habit.why!, size: 9.8, boxed: false)],
      ],
    ),
  );
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.full, required this.today});

  final List<bool> full;
  final int today;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 5.u,
    runSpacing: 5.u,
    children: [
      for (final (i, f) in full.indexed)
        Container(
          width: 24.u,
          height: 24.u,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: f ? AppColors.pine : null,
            border: Border.all(
              color: i + 1 == today ? AppColors.amber : (f ? AppColors.pine : AppColors.nightLine),
              width: i + 1 == today ? 2 : 1,
            ),
          ),
          child: Text(
            toArabicDigits(i + 1),
            style: TextStyle(
              fontSize: 8.5.u,
              color: f ? Colors.white : (i + 1 > today && today > 0 ? AppColors.nightMuted : AppColors.nightInk),
            ),
          ),
        ),
    ],
  );
}
