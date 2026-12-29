import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/features/quran/quran_common.dart';

final _habitProgressProvider = storeQuery<HabitProgress?>((store, _) async {
  final run = await store.activeHabit();
  return run == null ? null : store.habitProgress(run.id);
});

/// One entry of the habit catalogue in assets/content/habits.json.
class HabitOption {
  HabitOption.fromJson(Map<String, dynamic> j)
    : key = j['key'] as String,
      title = j['title'] as String,
      category = j['cat'] as String,
      unit = j['unit'] as String,
      hadith = j['hadith'] as String?,
      verse = (j['verse'] as List?)?.cast<int>(),
      small = j['small'] as String,
      targets = (j['targets'] as List?)?.cast<int>() ?? const [],
      target = j['target'] as int?,
      route = j['route'] as String?,
      reminder = j['reminder'] as int?,
      featured = j['featured'] as bool? ?? false,
      also = (j['also'] as List?)?.cast<String>() ?? const [];

  final String key;
  final String title;
  final String category;
  final String unit;

  /// The evidence: a hadith id, or a verse as [surah, ayah] when the habit
  /// rests on the Quran.
  final String? hadith;
  final List<int>? verse;
  final String small;
  final List<int> targets;
  final int? target;
  final String? route;
  final int? reminder;

  /// Suggested above the catalogue.
  final bool featured;

  /// Further evidence shown on the setup screen.
  final List<String> also;
}

final habitCatalogProvider = FutureProvider<List<HabitOption>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/habits.json');
  return [for (final e in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) HabitOption.fromJson(e)];
});

/// Tab root: the catalogue when nothing is running, otherwise today's card.
class HabitTabScreen extends ConsumerWidget {
  const HabitTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(activeHabitProvider);
    return run.when(
      loading: () => const LoadingScreen(),
      error: (_, _) => const LoadingScreen(),
      data: (habit) => habit == null ? const HabitOfferScreen() : const HabitTodayScreen(),
    );
  }
}

String habitCategoryLabel(BuildContext context, String key) => switch (key) {
  'quran' => context.l.habitCatQuran,
  'dhikr' => context.l.habitCatDhikr,
  'prayer' => context.l.habitCatPrayer,
  _ => context.l.habitCatGood,
};

class HabitOfferScreen extends ConsumerWidget {
  const HabitOfferScreen({this.back = false, super.key});

  /// Shown as a pushed screen when changing a running habit.
  final bool back;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(habitCatalogProvider).valueOrNull ?? const <HabitOption>[];
    final hadith = ref.watch(contentProvider).hadith;
    return AppScreen(
      back: back,
      title: back ? context.l.habitChange : context.l.tabHabit,
      children: [
        Muted(context.l.habitPickIntro, size: 10),
        for (final h in catalog.where((h) => h.featured))
          InfoCard(
            color: context.tone.sage,
            child: Pressable(
              onTap: () => context.push('/habit/setup/${h.key}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Muted(context.l.habitSuggested, size: 9),
                  Heading(h.title, size: 12),
                  if (h.hadith case final id?) HadithCard(id, size: 10.5, boxed: false),
                  SizedBox(height: 4.u),
                  AppButton(context.l.habitStartThis, onTap: () => context.push('/habit/setup/${h.key}')),
                ],
              ),
            ),
          ),
        for (final category in const ['quran', 'dhikr', 'prayer', 'good']) ...[
          SectionLabel(habitCategoryLabel(context, category)),
          for (final h in catalog.where((h) => h.category == category))
            AppCard(
              onTap: () => context.push('/habit/setup/${h.key}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Heading(h.title, size: 10.8)),
                      if (h.target != null) Pill(context.l.habitPerDay(h.target!), size: 8.4),
                    ],
                  ),
                  if (hadith[h.hadith] case final entry?)
                    Muted('«${entry.text.length > 80 ? '${entry.text.substring(0, 80)}…' : entry.text}»', size: 8.8)
                  else if (h.verse case [final s, final a])
                    AyahCard(surah: s, ayah: a, size: 10, boxed: false),
                ],
              ),
            ),
        ],
        SectionLabel(context.l.habitCustom),
        AppCard(
          onTap: () => context.push('/habit/setup/custom'),
          child: Row(
            children: [
              Icon(Ic.plus, size: 13.u, color: context.tone.amber),
              SizedBox(width: 6.u),
              Expanded(child: Body(context.l.habitCustomSub, size: 10.2)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Amount, length, reminder and an optional reason before the run starts.
class HabitSetupScreen extends ConsumerStatefulWidget {
  const HabitSetupScreen({required this.habitKey, super.key});

  /// A catalogue key, or 'custom'.
  final String habitKey;

  @override
  ConsumerState<HabitSetupScreen> createState() => _HabitSetupScreenState();
}

class _HabitSetupScreenState extends ConsumerState<HabitSetupScreen> {
  final _title = TextEditingController();
  final _reason = TextEditingController();
  final _amount = TextEditingController();
  int? _target;
  int _days = 40;
  TimeOfDay? _time;
  bool _initialised = false;
  bool _saving = false;

  static const _lengths = [7, 21, 40];

  @override
  void dispose() {
    _title.dispose();
    _reason.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _initialise(HabitOption? option) {
    if (_initialised) return;
    _initialised = true;
    _target = option?.target;
    // Habits tied to a prayer or a moment (Fajr, after wudu) have no fixed
    // clock time; the prayer reminders already carry them.
    final minutes = option == null ? 21 * 60 : option.reminder;
    _time = minutes == null ? null : TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
  }

  Future<void> _start(HabitOption? option) async {
    final l = context.l;
    final title = option?.title ?? _title.text.trim();
    if (title.isEmpty) {
      showNote(context, l.habitNameNeeded);
      return;
    }
    final custom = option == null;
    final amount = custom ? int.tryParse(_amount.text.trim()) : _target;
    final unit = custom ? (amount != null && amount > 1 ? 'count' : 'once') : option.unit;
    setState(() => _saving = true);
    final store = ref.read(storeProvider);
    await store.startHabit(
      title: title.length > 60 ? title.substring(0, 60) : title,
      habitKey: option?.key,
      unit: unit,
      target: unit == 'once' ? null : amount?.clamp(1, 100000),
      days: _days,
      reference: option?.route,
      reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      smallVersion: option?.small,
      reminderMinutes: _time == null ? null : _time!.hour * 60 + _time!.minute,
    );
    await ref.read(remindersProvider).planHabit(l);
    if (!mounted) return;
    showNote(context, l.habitStarted);
    context.go('/habit');
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(habitCatalogProvider).valueOrNull;
    if (catalog == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final option = catalog.where((h) => h.key == widget.habitKey).firstOrNull;
    _initialise(option);
    final time = _time;
    return AppScreen(
      title: option?.title ?? context.l.habitCustom,
      footer: AppButton(context.l.habitStart, busy: _saving, onTap: _saving ? null : () => _start(option)),
      children: [
        if (option != null) ...[
          if (option.hadith case final id?) HadithCard(id, size: 11),
          if (option.verse case [final s, final a]) AyahCard(surah: s, ayah: a, size: 12),
        ] else ...[
          TextField(
            controller: _title,
            maxLength: 60,
            decoration: InputDecoration(hintText: context.l.habitCustomHint),
          ),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            decoration: InputDecoration(hintText: context.l.habitAmountHint),
          ),
        ],
        if (option != null && option.targets.isNotEmpty) ...[
          SectionLabel(option.unit == 'pages' ? context.l.habitPagesDaily : context.l.habitCountDaily),
          Wrap(
            spacing: 4.u,
            runSpacing: 6.u,
            children: [
              for (final t in option.targets)
                Pill(toArabicDigits(t), selected: _target == t, onTap: () => setState(() => _target = t)),
            ],
          ),
        ],
        SectionLabel(context.l.habitLength),
        Wrap(
          spacing: 4.u,
          runSpacing: 5.u,
          children: [
            for (final d in _lengths)
              Pill(context.l.habitDays(d), selected: _days == d, onTap: () => setState(() => _days = d)),
          ],
        ),
        SectionLabel(context.l.habitReminder),
        Row(
          children: [
            Expanded(
              child: AppButton(
                time == null ? context.l.habitNoReminder : time.format(context),
                icon: Ic.bell,
                tone: ButtonTone.soft,
                onTap: () async {
                  final picked = await showTimePicker(context: context, initialTime: time ?? TimeOfDay.now());
                  if (picked != null) setState(() => _time = picked);
                },
              ),
            ),
            if (time != null) ...[
              SizedBox(width: 5.u),
              AppButton(context.l.habitReminderOff, tone: ButtonTone.text, onTap: () => setState(() => _time = null)),
            ],
          ],
        ),
        if (option != null && option.reminder == null) Muted(context.l.habitReminderByPrayer, size: 9.4),
        if (option?.key == 'fajr')
          AppButton(
            context.l.habitFajrAlarm,
            icon: Ic.alarmClock,
            tone: ButtonTone.outline,
            onTap: () => context.push('/alarm/setup'),
          ),
        SectionLabel(context.l.habitWhyOptional),
        TextField(
          controller: _reason,
          maxLength: 120,
          decoration: InputDecoration(hintText: context.l.habitWhyHint),
        ),
        if (option != null) Muted(context.l.habitSmallNote(option.small), size: 9.4),
      ],
    );
  }
}

class HabitTodayScreen extends ConsumerWidget {
  const HabitTodayScreen({super.key});

  Future<void> _set(BuildContext context, WidgetRef ref, HabitRun run, String? state, {int? count}) async {
    final store = ref.read(storeProvider);
    final now = store.now;
    final l = context.l;
    if (state == null) {
      await store.clearHabitDay(run.id, now);
    } else {
      await store.markHabit(run.id, now, state, count: count);
    }
    await ref.read(remindersProvider).planHabit(l);
    if (!context.mounted) return;
    showNote(context, switch (state) {
      'done' => () {
        final lines = l.habitDoneLines.split('|');
        return lines[now.difference(DateTime(2026)).inDays % lines.length];
      }(),
      'excused' => l.habitSavedExcused,
      _ => l.habitSavedCleared,
    });
  }

  Future<void> _add(BuildContext context, WidgetRef ref, HabitRun run, int current, int by) async {
    final target = run.target!;
    final next = (current + by).clamp(0, 100000);
    final store = ref.read(storeProvider);
    final now = store.now;
    final reached = next >= target && current < target;
    await store.markHabit(run.id, now, next >= target ? 'done' : 'progress', count: next);
    if (reached && context.mounted) {
      final l = context.l;
      await ref.read(remindersProvider).planHabit(l);
      if (context.mounted) showNote(context, l.habitTargetReached);
    }
  }

  Future<void> _stop(BuildContext context, WidgetRef ref, HabitRun run) async {
    final ok = await showAppSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.habitStopTitle),
          SizedBox(height: 3.u),
          Muted(context.l.habitStopBody, size: 10),
          SizedBox(height: 6.u),
          AppButton(context.l.habitStopConfirm, onTap: () => Navigator.pop(context, true)),
          AppButton(context.l.cancel, tone: ButtonTone.text, onTap: () => Navigator.pop(context, false)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final l = context.l;
    await ref.read(storeProvider).stopHabit(run.id);
    await ref.read(remindersProvider).planHabit(l);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(activeHabitProvider).valueOrNull;
    final progress = ref.watch(_habitProgressProvider).valueOrNull;
    if (run == null) return const LoadingScreen();
    final now = ref.read(storeProvider).now;
    final done = progress?.isDone(now) ?? false;
    final excused = progress?.isExcused(now) ?? false;
    final day = progress?.day ?? 0;
    final count = progress?.countOn(now) ?? 0;
    final finished = day >= run.days;
    return AppScreen(
      back: false,
      title: context.l.tabHabit,
      trailing: BarIcon(Ic.smile, label: context.l.weeklyTrait, onTap: () => context.push('/weekly-trait')),
      children: [
        Heading(run.title, size: 14, center: true),
        Center(child: Pill(context.l.habitDayOf(toArabicDigits(day), toArabicDigits(run.days)), selected: true)),
        AppCard(
          child: DotGrid(total: run.days, done: day),
        ),
        if (finished)
          InfoCard(
            color: context.tone.sage,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.habitFinished),
                Muted(context.l.habitFinishedSub, size: 9.6),
                SizedBox(height: 4.u),
                AppButton(context.l.habitPickNext, onTap: () => context.push('/habit/pick')),
              ],
            ),
          ),
        if (run.counted) ...[
          AppCard(
            child: Column(
              children: [
                Text(
                  '${toArabicDigits(count)} / ${toArabicDigits(run.target!)}',
                  style: TextStyle(fontSize: 22.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                ),
                SizedBox(height: 4.u),
                ProgressBar((count / run.target!).clamp(0.0, 1.0), height: 5),
                SizedBox(height: 6.u),
                Row(
                  children: [
                    for (final by in run.unit == 'pages' ? const [1, 5] : const [1, 10, 33, 100])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 2.u),
                          child: AppButton(
                            '+${toArabicDigits(by)}',
                            tone: ButtonTone.soft,
                            onTap: () => _add(context, ref, run, count, by),
                          ),
                        ),
                      ),
                  ],
                ),
                if (count > 0)
                  AppButton(
                    context.l.habitUndoOne,
                    tone: ButtonTone.text,
                    onTap: () => _add(context, ref, run, count, -1),
                  ),
              ],
            ),
          ),
        ] else
          Row(
            children: [
              Expanded(
                child: _DayChoice(
                  icon: Ic.circleCheck,
                  label: context.l.habitDone,
                  selected: done,
                  color: context.tone.pine,
                  onTap: () => _set(context, ref, run, done ? null : 'done'),
                ),
              ),
              SizedBox(width: 5.u),
              Expanded(
                child: _DayChoice(
                  icon: Ic.moon,
                  label: context.l.excuseDay,
                  selected: excused,
                  color: context.tone.amber,
                  onTap: () => _set(context, ref, run, excused ? null : 'excused'),
                ),
              ),
            ],
          ),
        Muted(
          done
              ? context.l.habitTodayDone
              : excused
              ? context.l.habitTodayExcused
              : context.l.habitTodayOpen,
          size: 9.4,
          center: true,
        ),
        if (run.reference != null) AppButton(context.l.openHabit, onTap: () => context.push(run.reference!)),
        if (run.smallVersion != null && !done && !run.counted)
          AppButton(
            context.l.smallVersion(run.smallVersion!),
            tone: ButtonTone.soft,
            onTap: () => _set(context, ref, run, 'done'),
          ),
        if (run.reason != null) InfoCard(child: Body(context.l.yourReason(run.reason!), size: 10)),
        const HadithCard('adwam', size: 11),
        AppButton(context.l.habitSummary, tone: ButtonTone.soft, onTap: () => context.push('/habit/summary')),
        AppButton(context.l.habitChange, tone: ButtonTone.outline, onTap: () => context.push('/habit/pick')),
        AppButton(context.l.habitStop, tone: ButtonTone.text, onTap: () => _stop(context, ref, run)),
      ],
    );
  }
}

/// The habit so far: days done, excused and missed since it started, the
/// current and longest run, and the last two weeks day by day.
class HabitSummaryScreen extends ConsumerWidget {
  const HabitSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(activeHabitProvider).valueOrNull;
    final progress = ref.watch(_habitProgressProvider).valueOrNull;
    if (run == null || progress == null) {
      return AppScreen(
        title: context.l.habitSummary,
        children: [
          EmptyNote(context.l.habitNone),
          AppButton(context.l.habitPickNext, onTap: () => context.push('/habit/pick')),
        ],
      );
    }
    final now = ref.read(storeProvider).now;
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime.tryParse(run.startedOn) ?? today;
    final days = [
      for (
        var d = DateTime(start.year, start.month, start.day);
        !d.isAfter(today);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
    var done = 0, excused = 0, missed = 0, best = 0, current = 0;
    for (final d in days) {
      if (progress.isDone(d)) {
        done++;
        current++;
      } else if (progress.isExcused(d)) {
        excused++;
      } else if (d != today) {
        missed++;
        current = 0;
      }
      if (current > best) best = current;
    }
    final streak = current;
    final recent = days.length > 14 ? days.sublist(days.length - 14) : days;
    return AppScreen(
      title: context.l.habitSummary,
      children: [
        Heading(run.title, size: 14, center: true),
        Muted(
          context.l.habitSummaryStarted('${toArabicDigits(start.day)} ${gregorianMonth(context, start.month)}'),
          size: 9.5,
          center: true,
        ),
        AppCard(
          child: Column(
            children: [
              KeyValueRow(context.l.habitSummaryDone, toArabicDigits(done)),
              KeyValueRow(context.l.habitSummaryExcused, toArabicDigits(excused)),
              KeyValueRow(context.l.habitSummaryMissed, toArabicDigits(missed)),
              KeyValueRow(context.l.habitSummaryStreak, toArabicDigits(streak)),
              KeyValueRow(context.l.habitSummaryBest, toArabicDigits(best)),
            ],
          ),
        ),
        SectionLabel(context.l.habitSummaryLast),
        AppCard(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 6.u,
            runSpacing: 6.u,
            children: [
              for (final d in recent)
                Container(
                  width: 30.u,
                  height: 30.u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: progress.isDone(d)
                        ? context.tone.pine
                        : progress.isExcused(d)
                        ? context.tone.amberLight
                        : context.tone.sand,
                  ),
                  child: Text(
                    toArabicDigits(d.day),
                    style: TextStyle(fontSize: 9.u, color: progress.isDone(d) ? Colors.white : context.tone.ink),
                  ),
                ),
            ],
          ),
        ),
        Muted(context.l.habitSummaryNote, size: 9.4, center: true),
      ],
    );
  }
}

/// A day state the user can set and take back with a second tap.
class _DayChoice extends StatelessWidget {
  const _DayChoice({
    required this.icon,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    child: AnimatedContainer(
      duration: Motion.medium,
      padding: EdgeInsets.symmetric(vertical: 10.u),
      decoration: BoxDecoration(
        color: selected ? color : surfaceOf(context),
        borderRadius: BorderRadius.circular(12.u),
        border: Border.all(color: selected ? color : context.tone.line),
      ),
      child: Column(
        children: [
          Icon(selected ? Ic.circleCheck : icon, size: 16.u, color: selected ? Colors.white : color),
          SizedBox(height: 3.u),
          Text(
            label,
            style: TextStyle(fontSize: 10.u, color: selected ? Colors.white : inkOf(context)),
          ),
        ],
      ),
    ),
  );
}

/// Before sleep: what the Prophet ﷺ did each night, each with its source and
/// a tap to do it now. Al-Mulk is one of them, beside as-Sajdah, Ayat
/// al-Kursi, the end of al-Baqarah, the three Quls and the sleep duas.
class NightMessageScreen extends ConsumerWidget {
  const NightMessageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final name = ref.watch(activeProfileProvider).valueOrNull?.name;
    Future<void> listen(int surah, int from, int to) async {
      await ref.read(quranAudioProvider).playRange(context, surah, from, to);
      if (context.mounted) unawaited(context.push('/player'));
    }

    final acts = <(String, String, VoidCallback)>[
      (l.nightActSajdaMulk, 'mulk2', () => context.push('/mushaf?surah=32&visit=1')),
      (l.nightActMulk, 'mulk2', () => context.push('/mushaf?surah=67&visit=1')),
      (l.nightActKursi, 'kursi', () => listen(2, 255, 255)),
      (l.nightActBaqara, 'baqaraEnd', () => listen(2, 285, 286)),
      (l.nightActQuls, 'muawwidh', () => listen(112, 1, 4)),
      (l.nightActWudu, 'naum', () => context.push('/adhkar/sleep')),
      (l.nightActDuas, 'sleepName', () => context.push('/adhkar/sleep')),
      (l.nightActTasbih, 'fatimaTasbih', () => context.push('/tasbih')),
    ];
    final hadith = ref.watch(contentProvider).hadith;
    return AppScreen(
      night: true,
      rafiq: false,
      title: l.beforeSleep,
      footer: AppButton(l.nightOpenSleepAdhkar, onTap: () => context.push('/adhkar/sleep')),
      children: [
        Text(
          name == null ? l.nightMsg : l.nightMsgNamed(name),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.u, height: 1.6, color: AppColors.nightInk),
        ),
        Muted(l.nightPickIntro, size: 9.5, center: true),
        for (final (title, key, onTap) in acts)
          if (hadith.containsKey(key))
            AppCard(
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Heading(title, size: 11)),
                      Icon(Ic.chevronLeft, size: 13.u, color: AppColors.nightMuted),
                    ],
                  ),
                  SizedBox(height: 4.u),
                  HadithCard(key, size: 10.5),
                ],
              ),
            ),
      ],
    );
  }
}

/// Weekly character focus, private and pointless to compare.
class WeeklyTraitScreen extends ConsumerStatefulWidget {
  const WeeklyTraitScreen({super.key});

  @override
  ConsumerState<WeeklyTraitScreen> createState() => _WeeklyTraitScreenState();
}

class _WeeklyTraitScreenState extends ConsumerState<WeeklyTraitScreen> {
  bool? _result;

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.weeklyTrait,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              context.l.succeeded,
              onTap: () async {
                setState(() => _result = true);
                await ref.read(storeProvider).logEvent('trait', ref: 'tongue');
              },
            ),
          ),
          SizedBox(width: 5.u),
          Expanded(
            child: AppButton(
              context.l.hardToday,
              tone: ButtonTone.outline,
              onTap: () => setState(() => _result = false),
            ),
          ),
        ],
      ),
      children: [
        Muted(context.l.thisWeek, size: 10),
        Heading(context.l.traitTongue, size: 15),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.whyLabel), Body(context.l.traitWhy, size: 10)],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.todaySituation), Body(context.l.traitSituation, size: 10)],
          ),
        ),
        if (_result != null)
          Reveal(child: InfoCard(child: Body(_result! ? context.l.traitWin : context.l.traitHard, size: 10))),
      ],
    );
  }
}
