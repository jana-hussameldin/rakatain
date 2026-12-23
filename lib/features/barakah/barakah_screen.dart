import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/focus_tasks.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/sahaba/sahaba_screens.dart';

const _tasksKey = 'barakah_tasks';
const _sessionKey = 'barakah_session';
const _breakKey = 'barakah_breaks';

final _tasksProvider = FutureProvider.autoDispose<List<FocusTask>>((ref) async {
  ref.watch(revisionProvider);
  final raw = await ref.read(storeProvider).setting(_tasksKey);
  if (raw == null) return const [];
  try {
    return [for (final j in jsonDecode(raw) as List) FocusTask.fromJson(j as Map<String, dynamic>)];
  } on Object {
    return const [];
  }
});

/// Today's tasks, with yesterday's unfinished ones carried over to today.
List<FocusTask> _forToday(List<FocusTask> all, String today) => [
  for (final t in all)
    if (t.date == today) t else if (!t.done && t.date.compareTo(today) < 0) t.copyWith(date: today),
];

Future<void> _save(AppStore store, List<FocusTask> tasks) =>
    store.setSetting(_tasksKey, jsonEncode([for (final t in tasks) t.toJson()]));

/// "يومي بالبركة": the day's to-do list, each task done in a timed session
/// that opens and closes with a dhikr, stops for the prayer, and ends with a
/// break that offers something good to read.
class BarakahScreen extends ConsumerStatefulWidget {
  const BarakahScreen({super.key});

  @override
  ConsumerState<BarakahScreen> createState() => _BarakahScreenState();
}

class _BarakahScreenState extends ConsumerState<BarakahScreen> {
  String? _running;
  DateTime? _endsAt;

  /// The session was cut short to end at the adhan.
  bool _forPrayer = false;
  Timer? _tick;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// A session survives leaving the page: its task and end are kept.
  Future<void> _restore() async {
    final s = await ref.read(storeProvider).jsonSetting(_sessionKey);
    final ends = DateTime.tryParse(s['endsAt'] as String? ?? '');
    if (!mounted || ends == null) return;
    setState(() {
      _running = s['id'] as String?;
      _endsAt = ends;
      _forPrayer = s['prayer'] == true;
    });
  }

  void _onTick() {
    if (!mounted || _endsAt == null) return;
    if (!DateTime.now().isBefore(_endsAt!) && !_finishing) {
      unawaited(_forPrayer ? _stopForPrayer() : _finish());
    } else {
      setState(() {});
    }
  }

  String get _today => dateKey(ref.read(storeProvider).now);

  Future<List<FocusTask>> _all() async {
    final raw = await ref.read(storeProvider).setting(_tasksKey);
    if (raw == null) return [];
    return [for (final j in jsonDecode(raw) as List) FocusTask.fromJson(j as Map<String, dynamic>)];
  }

  Future<void> _update(FocusTask task) async {
    final store = ref.read(storeProvider);
    final all = await _all();
    final i = all.indexWhere((t) => t.id == task.id);
    if (i >= 0) {
      all[i] = task;
    } else {
      all.add(task);
    }
    // Only this week is kept; older days are gone from the list.
    final cutoff = dateKey(store.now.subtract(const Duration(days: 7)));
    await _save(store, all.where((t) => t.date.compareTo(cutoff) >= 0).toList());
    ref.invalidate(_tasksProvider);
  }

  Future<void> _remove(FocusTask task) async {
    final all = (await _all())..removeWhere((t) => t.id == task.id);
    await _save(ref.read(storeProvider), all);
    ref.invalidate(_tasksProvider);
  }

  Future<void> _add() async {
    final l = context.l;
    final title = TextEditingController();
    var minutes = 25;
    Prayer? prayer;
    var after = false;
    final added = await showAppSheet<bool>(
      context,
      (sheet) => StatefulBuilder(
        builder: (sheet, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Heading(l.focusAddTitle, size: 12),
            SizedBox(height: 6.u),
            TextField(
              controller: title,
              autofocus: true,
              maxLength: 80,
              decoration: InputDecoration(hintText: l.focusTaskHint),
            ),
            SectionLabel(l.focusMinutes),
            Wrap(
              spacing: 5.u,
              runSpacing: 5.u,
              children: [
                for (final m in const [15, 25, 45, 60])
                  Pill(l.focusMinutesN(toArabicDigits(m)), selected: minutes == m, onTap: () => set(() => minutes = m)),
              ],
            ),
            SectionLabel(l.focusWhen),
            Wrap(
              spacing: 5.u,
              runSpacing: 5.u,
              children: [
                Pill(l.focusAnyTime, selected: prayer == null, onTap: () => set(() => prayer = null)),
                for (final p in Prayer.values)
                  Pill(prayerName(sheet, p), selected: prayer == p, onTap: () => set(() => prayer = p)),
              ],
            ),
            if (prayer != null) ...[
              SizedBox(height: 6.u),
              Segmented(
                items: [l.focusBefore(prayerName(sheet, prayer!)), l.focusAfter(prayerName(sheet, prayer!))],
                selected: after ? 1 : 0,
                onChanged: (v) => set(() => after = v == 1),
              ),
            ],
            SizedBox(height: 10.u),
            AppButton(l.focusAdd, onTap: () => Navigator.of(sheet).pop(title.text.trim().isNotEmpty)),
          ],
        ),
      ),
    );
    final text = title.text.trim();
    title.dispose();
    if (added != true || text.isEmpty) return;
    await _update(
      FocusTask(
        id: ref.read(storeProvider).newId(),
        title: text,
        minutes: minutes,
        date: _today,
        slot: prayer == null ? const TaskSlot.any() : (after ? TaskSlot.after(prayer!) : TaskSlot.before(prayer!)),
      ),
    );
  }

  /// The opening dhikr, then the clock starts.
  Future<void> _start(FocusTask task) async {
    final l = context.l;
    final go = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(l.focusBeforeTitle(task.title), size: 12),
          SizedBox(height: 4.u),
          Muted(l.focusBeforeBody, size: 9.5),
          SizedBox(height: 6.u),
          const AyahCard(surah: 20, ayah: 25, to: 28, size: 12.5),
          SizedBox(height: 10.u),
          AppButton(l.focusBismillah, onTap: () => Navigator.of(sheet).pop(true)),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final store = ref.read(storeProvider);
    final ends = sessionEnd(store.now, task.minutes, ref.read(scheduleProvider).next(store.now).at);
    final forPrayer = ends.isBefore(store.now.add(Duration(minutes: task.minutes)));
    await store.setJsonSetting(_sessionKey, {'id': task.id, 'endsAt': ends.toIso8601String(), 'prayer': forPrayer});
    if (!mounted) return;
    await ref.read(remindersProvider).planFocusEnd(task.title, ends, context.l);
    setState(() {
      _running = task.id;
      _endsAt = ends;
      _forPrayer = forPrayer;
    });
  }

  Future<void> _cancel() async {
    await ref.read(storeProvider).setJsonSetting(_sessionKey, {});
    await ref.read(remindersProvider).cancelFocusEnd();
    if (mounted) {
      setState(() {
        _running = null;
        _endsAt = null;
      });
    }
  }

  /// The adhan came before the task's time was up: the task stays open for
  /// after the prayer.
  Future<void> _stopForPrayer() async {
    _finishing = true;
    await _cancel();
    _finishing = false;
    if (mounted) showNote(context, context.l.focusPrayerStop);
  }

  /// The task is done: it is ticked off, praised, closed with a dhikr, and a
  /// break is offered.
  Future<void> _finish() async {
    _finishing = true;
    final id = _running;
    final store = ref.read(storeProvider);
    final task = (await _all()).where((t) => t.id == id).firstOrNull;
    await store.setJsonSetting(_sessionKey, {});
    await ref.read(remindersProvider).cancelFocusEnd();
    if (task != null) {
      await _update(task.copyWith(done: true, date: _today));
      await store.logEvent('focus_done', ref: task.title, amount: task.minutes);
    }
    if (!mounted) return;
    setState(() {
      _running = null;
      _endsAt = null;
    });
    _finishing = false;
    if (task == null) return;
    final l = context.l;
    final rest = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(l.focusWellDone(task.title), size: 13, center: true),
          SizedBox(height: 6.u),
          Muted(l.focusAfterBody, size: 9.5, center: true),
          SizedBox(height: 6.u),
          const HadithCard('tatimm', size: 12),
          const HadithCard('majlis', size: 11),
          SizedBox(height: 10.u),
          AppButton(l.focusTakeBreak, onTap: () => Navigator.of(sheet).pop(true)),
          SizedBox(height: 5.u),
          AppButton(l.focusNextTask, tone: ButtonTone.text, onTap: () => Navigator.of(sheet).pop(false)),
        ],
      ),
    );
    if (rest == true && mounted) await _break();
  }

  /// A short break with something good in it, a different kind each time.
  Future<void> _break() async {
    final store = ref.read(storeProvider);
    final n = int.tryParse(await store.setting(_breakKey) ?? '') ?? 0;
    await store.setSetting(_breakKey, '${n + 1}');
    final sahaba = await ref.read(sahabaProvider.future);
    final heard = {for (final r in await store.eventsOn(store.now, kind: 'sahaba_heard')) r['ref']};
    if (!mounted) return;
    final l = context.l;
    final (String title, String sub, String route) = switch (breakKind(n)) {
      BreakKind.companion => () {
        final unheard = sahaba.where((c) => !heard.contains(c['key'])).toList();
        final pool = unheard.isEmpty ? sahaba : unheard;
        final c = pool[(n ~/ 3) % pool.length];
        return (l.breakCompanion(c['name'] as String), c['line'] as String, '/sahaba/${c['key']}');
      }(),
      BreakKind.surah => () {
        // The short surahs of the last juz, one after another.
        final surah = 78 + (n ~/ 3) % 37;
        final name = ref.read(contentProvider).quran.surah(surah).name;
        return (l.breakSurah(name), l.breakSurahSub, '/surah-story/$surah');
      }(),
      BreakKind.dua => (l.breakDua, l.breakDuaSub, '/duas'),
    };
    final go = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(l.breakTitle, size: 12, center: true),
          SizedBox(height: 8.u),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(title, size: 11),
                SizedBox(height: 3.u),
                Muted(sub, size: 9.5),
              ],
            ),
          ),
          SizedBox(height: 10.u),
          AppButton(l.breakGo, onTap: () => Navigator.of(sheet).pop(true)),
          SizedBox(height: 5.u),
          AppButton(l.breakNo, tone: ButtonTone.text, onTap: () => Navigator.of(sheet).pop(false)),
        ],
      ),
    );
    if (go == true && mounted) unawaited(context.push(route));
  }

  String _clock(Duration d) {
    final s = d.inSeconds.clamp(0, 359999);
    return toArabicDigits('${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}');
  }

  String _slotText(BuildContext context, TaskSlot slot) {
    final p = slot.prayer;
    if (p == null) return context.l.focusAnyTime;
    return slot.after ? context.l.focusAfter(prayerName(context, p)) : context.l.focusBefore(prayerName(context, p));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final store = ref.watch(storeProvider);
    final schedule = ref.watch(scheduleProvider);
    final day = schedule.day(store.now);
    final next = schedule.next(store.now);
    final all = ref.watch(_tasksProvider).valueOrNull;
    final tasks = all == null ? null : orderTasks(_forToday(all, _today), day);
    final done = tasks?.where((t) => t.done).length ?? 0;
    final running = tasks?.where((t) => t.id == _running).firstOrNull;
    final left = _endsAt?.difference(DateTime.now());

    return AppScreen(
      title: l.barakahTitle,
      trailing: BarIcon(Ic.plus, label: l.focusAdd, onTap: _add),
      footer: running != null
          ? Row(
              children: [
                Expanded(child: AppButton(l.focusDoneEarly, onTap: _finishing ? null : _finish)),
                SizedBox(width: 6.u),
                Expanded(
                  child: AppButton(l.focusStop, tone: ButtonTone.outline, onTap: _cancel),
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: AppButton(l.focusAdd, icon: Ic.plus, onTap: _add),
                ),
                SizedBox(width: 6.u),
                Expanded(
                  child: AppButton(l.focusTakeBreak, tone: ButtonTone.soft, onTap: _break),
                ),
              ],
            ),
      children: [
        if (running != null && left != null)
          AppCard(
            child: Column(
              children: [
                Muted(l.focusNow, size: 9.5),
                Heading(running.title, size: 12, center: true),
                SizedBox(height: 4.u),
                Text(
                  _clock(left),
                  style: TextStyle(fontSize: 40.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                ),
                if (_endsAt != null && !_endsAt!.isBefore(next.at.subtract(const Duration(seconds: 5))))
                  Pill(l.stopsAtPrayer(prayerName(context, next.prayer), clock(next.at)), icon: Ic.bell),
              ],
            ),
          )
        else ...[
          Center(child: Pill(l.stopsAtPrayer(prayerName(context, next.prayer), clock(next.at)), icon: Ic.bell)),
          Muted(l.barakahWhyBody, size: 9.5, center: true),
        ],
        if (tasks != null && tasks.isNotEmpty) ...[
          SectionLabel(l.focusToday(toArabicDigits(done), toArabicDigits(tasks.length))),
          ClipRRect(
            borderRadius: BorderRadius.circular(4.u),
            child: LinearProgressIndicator(
              value: done / tasks.length,
              minHeight: 4.u,
              backgroundColor: context.tone.line,
              color: context.tone.pine,
            ),
          ),
          for (final t in tasks)
            AppCard(
              child: Row(
                children: [
                  Pressable(
                    onTap: () => _update(t.copyWith(done: !t.done, date: _today)),
                    semanticLabel: t.title,
                    child: Icon(
                      t.done ? Ic.circleCheck : Ic.circle,
                      size: 16.u,
                      color: t.done ? context.tone.pine : context.tone.muted,
                    ),
                  ),
                  SizedBox(width: 7.u),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          style: TextStyle(
                            fontSize: 10.5.u,
                            fontWeight: FontWeight.w600,
                            decoration: t.done ? TextDecoration.lineThrough : null,
                            color: t.done ? context.tone.muted : context.tone.ink,
                          ),
                        ),
                        Muted(
                          '${l.focusMinutesN(toArabicDigits(t.minutes))} · ${_slotText(context, t.slot)}',
                          size: 8.8,
                        ),
                      ],
                    ),
                  ),
                  if (!t.done && running == null) BarIcon(Ic.play, label: l.focusStart, onTap: () => _start(t)),
                  BarIcon(Ic.trash, label: l.focusDelete, onTap: () => _remove(t)),
                ],
              ),
            ),
        ] else if (tasks != null)
          EmptyNote(l.focusEmpty, icon: Ic.listChecks),
        const HadithCard('bukur', size: 11),
      ],
    );
  }
}
