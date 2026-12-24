import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/data/curated_notices_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/curated_notices.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Every notice the admin added, active or not. Null for anyone else: the
/// server refuses the list to anyone who is not an admin.
final curatedAdminListProvider = FutureProvider.autoDispose<List<CuratedNotice>?>((ref) async {
  if (!(await ref.watch(isAdminProvider.future))) return null;
  final res = await ref.watch(accountServiceProvider).rpc('curated_list');
  if (res is! List) return null;
  return parseCurated(res);
});

/// One line of the day's planned notifications, as the admin previews it.
class PlannedNotice {
  const PlannedNotice(this.at, this.title, this.body, {this.prayer = false, this.curated = false});

  final DateTime at;
  final String title;
  final String body;
  final bool prayer;
  final bool curated;
}

/// The notifications a device plans for today (0) or tomorrow (1): the
/// prayers and the day's companion, with the admin's notices laid over it.
final plannedDayProvider = FutureProvider.autoDispose.family<List<PlannedNotice>, int>((ref, offset) async {
  await ref.watch(curatedAdminListProvider.future);
  final schedule = ref.watch(scheduleProvider);
  final store = ref.watch(storeProvider);
  final date = store.now.add(Duration(days: offset));
  final day = schedule.day(date);
  final companion = await ref.watch(remindersProvider).companionDay(schedule, date);
  final out = [
    for (final p in Prayer.values) PlannedNotice(day.timeOf(p), p.name, '', prayer: true),
    for (final c in companion) PlannedNotice(c.at, c.title, c.body, curated: c.slot == 'curated'),
  ]..sort((a, b) => a.at.compareTo(b.at));
  return out;
});

Future<void> _afterChange(WidgetRef ref) async {
  await refreshCuratedNotices(ref.read(accountServiceProvider), ref.read(storeProvider));
  ref.invalidate(curatedAdminListProvider);
  await ref.read(remindersProvider).planCompanion(ref.read(scheduleProvider));
}

String _slotName(BuildContext context, CuratedSlot slot) => switch (slot) {
  CuratedSlot.morning => context.l.curatedSlotMorning,
  CuratedSlot.midday => context.l.curatedSlotMidday,
  CuratedSlot.noon => context.l.curatedSlotNoon,
  CuratedSlot.evening => context.l.curatedSlotEvening,
  CuratedSlot.maghrib => context.l.curatedSlotMaghrib,
  CuratedSlot.night => context.l.curatedSlotNight,
  CuratedSlot.lastThird => context.l.curatedSlotLastThird,
};

String _modeName(BuildContext context, CuratedMode mode) => switch (mode) {
  CuratedMode.add => context.l.curatedModeAdd,
  CuratedMode.replace => context.l.curatedModeReplace,
  CuratedMode.skip => context.l.curatedModeSkip,
};

String _everyName(BuildContext context, int days) => switch (days) {
  1 => context.l.curatedEveryDay,
  7 => context.l.curatedEveryWeek,
  14 => context.l.curatedEveryTwoWeeks,
  30 => context.l.curatedEveryMonth,
  _ => context.l.curatedEveryNDays(toArabicDigits(days)),
};

String _dateText(DateTime d) => '${toArabicDigits(d.day)}/${toArabicDigits(d.month)}/${toArabicDigits(d.year)}';

String _windowName(BuildContext context, CuratedNotice c) {
  if (c.hijriMonth != null) return context.l.curatedInMonth(hijriMonth(context, c.hijriMonth!));
  if (c.startsOn != null || c.endsOn != null) {
    return context.l.curatedBetween(
      c.startsOn == null ? '…' : _dateText(c.startsOn!),
      c.endsOn == null ? '…' : _dateText(c.endsOn!),
    );
  }
  return context.l.curatedAlways;
}

/// The admin's notices: what goes out today and tomorrow, and every notice
/// added from here, to edit, pause or remove.
class CuratedNoticesScreen extends ConsumerStatefulWidget {
  const CuratedNoticesScreen({super.key});

  @override
  ConsumerState<CuratedNoticesScreen> createState() => _CuratedNoticesScreenState();
}

class _CuratedNoticesScreenState extends ConsumerState<CuratedNoticesScreen> {
  int _day = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final admin = ref.watch(isAdminProvider).valueOrNull ?? false;
    if (!admin) {
      return AppScreen(
        title: l.curatedTitle,
        children: [EmptyNote(l.broadcastNotAdmin, icon: Ic.lock)],
      );
    }
    final list = ref.watch(curatedAdminListProvider);
    final planned = ref.watch(plannedDayProvider(_day));
    return AppScreen(
      title: l.curatedTitle,
      trailing: BarIcon(Ic.plus, label: l.curatedAdd, onTap: () => context.push('/admin/notices/edit')),
      children: [
        Muted(l.curatedIntro, size: 9.5),
        SectionLabel(l.curatedPlanned),
        Wrap(
          spacing: 5.u,
          children: [
            Pill(l.curatedToday, selected: _day == 0, onTap: () => setState(() => _day = 0)),
            Pill(l.curatedTomorrow, selected: _day == 1, onTap: () => setState(() => _day = 1)),
          ],
        ),
        ...switch (planned) {
          AsyncData(:final value) => [for (final p in value) _PlannedRow(p)],
          AsyncError() => [EmptyNote(l.curatedLoadFailed, icon: Ic.bell)],
          _ => [const VerseLoader()],
        },
        SectionLabel(l.curatedMine),
        ...switch (list) {
          AsyncData(:final value) when value == null => [EmptyNote(l.curatedLoadFailed, icon: Ic.bell)],
          AsyncData(:final value) when value!.isEmpty => [EmptyNote(l.curatedEmpty, icon: Ic.bellRing)],
          AsyncData(:final value) => [for (final c in value!) _CuratedCard(c)],
          AsyncError() => [EmptyNote(l.curatedLoadFailed, icon: Ic.bell)],
          _ => [const VerseLoader()],
        },
      ],
    );
  }
}

class _PlannedRow extends StatelessWidget {
  const _PlannedRow(this.item);

  final PlannedNotice item;

  @override
  Widget build(BuildContext context) {
    final title = item.prayer
        ? context.l.noticeAdhanTitle(prayerName(context, Prayer.values.byName(item.title)))
        : item.title;
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34.u,
            child: Column(
              children: [
                Heading(toArabicDigits(clock(item.at)), size: 10.5),
                Muted(clockPeriod(context, item.at), size: 8.5),
              ],
            ),
          ),
          SizedBox(width: 6.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Heading(title, size: 10)),
                    if (item.curated) Pill(context.l.curatedBadge, selected: true, size: 8),
                  ],
                ),
                if (item.body.isNotEmpty) ...[
                  SizedBox(height: 2.u),
                  Text(
                    item.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.u, height: 1.6, color: context.tone.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CuratedCard extends ConsumerWidget {
  const _CuratedCard(this.item);

  final CuratedNotice item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final line = [
      _slotName(context, item.slot),
      _modeName(context, item.mode),
      _windowName(context, item),
      _everyName(context, item.everyDays),
    ].join(' · ');
    return AppCard(
      onTap: () => context.push('/admin/notices/edit?id=${item.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Heading(
                  item.mode == CuratedMode.skip
                      ? l.curatedSkipCard(_slotName(context, item.slot))
                      : (item.title ?? l.curatedUntitled),
                  size: 10,
                ),
              ),
              Pill(
                item.active ? l.curatedOn : l.curatedOff,
                selected: item.active,
                size: 8.5,
                onTap: () async {
                  final ok = await saveCuratedNotice(ref, {...item.toJson(), 'active': !item.active});
                  if (!ok && context.mounted) showNote(context, l.curatedSaveFailed);
                },
              ),
            ],
          ),
          if (item.body.isNotEmpty) ...[
            SizedBox(height: 3.u),
            Text(
              item.body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5.u, height: 1.6),
            ),
          ],
          SizedBox(height: 4.u),
          Muted(line, size: 8.5),
        ],
      ),
    );
  }
}

/// Creates or updates a notice. Returns false when the server refused it.
Future<bool> saveCuratedNotice(WidgetRef ref, Map<String, Object?> row) async {
  final res = await ref.read(accountServiceProvider).rpc('curated_save', {'p': row});
  if (res is! String) return false;
  await _afterChange(ref);
  return true;
}

Future<bool> deleteCuratedNotice(WidgetRef ref, String id) async {
  final res = await ref.read(accountServiceProvider).rpc('curated_delete', {'p_id': id});
  if (res != true) return false;
  await _afterChange(ref);
  return true;
}

/// Adds a notice, or edits the one named by [id]. A new one may arrive filled
/// with a message the admin has just broadcast.
class CuratedEditScreen extends ConsumerStatefulWidget {
  const CuratedEditScreen({this.id, this.body, this.title, this.source, super.key});

  final String? id;
  final String? body;
  final String? title;
  final String? source;

  @override
  ConsumerState<CuratedEditScreen> createState() => _CuratedEditScreenState();
}

enum _Window { always, hijri, dates }

class _CuratedEditScreenState extends ConsumerState<CuratedEditScreen> {
  late final _body = TextEditingController(text: widget.body);
  late final _title = TextEditingController(text: widget.title);
  late final _source = TextEditingController(text: widget.source);
  CuratedSlot _slot = CuratedSlot.night;
  CuratedMode _mode = CuratedMode.add;
  _Window _window = _Window.always;
  int _hijri = 7;
  DateTime? _from;
  DateTime? _until;
  int _every = 14;
  bool _active = true;
  bool _busy = false;
  bool _loaded = false;

  static const _rhythms = [1, 2, 3, 7, 14, 30];

  @override
  void dispose() {
    _body.dispose();
    _title.dispose();
    _source.dispose();
    super.dispose();
  }

  void _load(CuratedNotice c) {
    _loaded = true;
    _body.text = c.body;
    _title.text = c.title ?? '';
    _source.text = c.source ?? '';
    _slot = c.slot;
    _mode = c.mode;
    _every = c.everyDays;
    _active = c.active;
    _hijri = c.hijriMonth ?? _hijri;
    _from = c.startsOn;
    _until = c.endsOn;
    _window = c.hijriMonth != null
        ? _Window.hijri
        : (c.startsOn != null || c.endsOn != null ? _Window.dates : _Window.always);
  }

  bool get _ready =>
      !_busy &&
      (_mode == CuratedMode.skip || _body.text.trim().isNotEmpty) &&
      (_window != _Window.dates || (_from != null && _until != null && !_until!.isBefore(_from!)));

  Future<void> _pickDate({required bool start}) async {
    final now = ref.read(storeProvider).now;
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? _from : _until) ?? _from ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked == null || !mounted) return;
    setState(() => start ? _from = picked : _until = picked);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await saveCuratedNotice(ref, {
      'id': widget.id,
      'slot': _slot.name,
      'mode': _mode.name,
      'body': _mode == CuratedMode.skip ? '' : _body.text.trim(),
      'title': _mode == CuratedMode.skip ? null : _title.text.trim(),
      'source': _mode == CuratedMode.skip ? null : _source.text.trim(),
      'every_days': _every,
      'hijri_month': _window == _Window.hijri ? _hijri : null,
      'starts_on': _window == _Window.dates ? CuratedNotice.dateText(_from!) : null,
      'ends_on': _window == _Window.dates ? CuratedNotice.dateText(_until!) : null,
      'active': _active,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    showNote(context, ok ? context.l.curatedSaved : context.l.curatedSaveFailed);
    if (ok) context.pop();
  }

  Future<void> _delete() async {
    final l = context.l;
    final sure = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(l.curatedDeleteAsk),
          SizedBox(height: 10.u),
          AppButton(l.curatedDelete, onTap: () => Navigator.of(sheet).pop(true)),
          SizedBox(height: 6.u),
          AppButton(l.cancel, tone: ButtonTone.text, onTap: () => Navigator.of(sheet).pop(false)),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final ok = await deleteCuratedNotice(ref, widget.id!);
    if (!mounted) return;
    setState(() => _busy = false);
    showNote(context, ok ? l.curatedDeleted : l.curatedSaveFailed);
    if (ok) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final admin = ref.watch(isAdminProvider).valueOrNull ?? false;
    if (!admin) {
      return AppScreen(
        title: l.curatedTitle,
        children: [EmptyNote(l.broadcastNotAdmin, icon: Ic.lock)],
      );
    }
    final id = widget.id;
    if (id != null && !_loaded) {
      final list = ref.watch(curatedAdminListProvider);
      final found = list.valueOrNull?.where((c) => c.id == id).firstOrNull;
      if (found == null) {
        return AppScreen(
          title: l.curatedEdit,
          children: [if (list.isLoading) const VerseLoader() else EmptyNote(l.curatedLoadFailed, icon: Ic.bell)],
        );
      }
      _load(found);
    }
    final skip = _mode == CuratedMode.skip;
    return AppScreen(
      title: id == null ? l.curatedAdd : l.curatedEdit,
      footer: AppButton(l.curatedSave, busy: _busy, onTap: _ready ? _save : null),
      children: [
        SectionLabel(l.curatedWhat),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            for (final m in CuratedMode.values)
              Pill(_modeName(context, m), selected: _mode == m, onTap: () => setState(() => _mode = m)),
          ],
        ),
        Muted(switch (_mode) {
          CuratedMode.add => l.curatedModeAddSub,
          CuratedMode.replace => l.curatedModeReplaceSub,
          CuratedMode.skip => l.curatedModeSkipSub,
        }, size: 9),
        if (!skip) ...[
          TextField(
            controller: _body,
            minLines: 3,
            maxLines: 8,
            maxLength: 700,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: l.curatedBodyHint),
          ),
          TextField(
            controller: _source,
            maxLength: 160,
            decoration: InputDecoration(hintText: l.broadcastSourceHint),
          ),
          TextField(
            controller: _title,
            maxLength: 80,
            decoration: InputDecoration(hintText: l.curatedTitleHint),
          ),
        ],
        SectionLabel(l.curatedWhen),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            for (final s in CuratedSlot.values)
              Pill(_slotName(context, s), selected: _slot == s, onTap: () => setState(() => _slot = s)),
          ],
        ),
        SectionLabel(l.curatedWindow),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            Pill(
              l.curatedAlways,
              selected: _window == _Window.always,
              onTap: () => setState(() => _window = _Window.always),
            ),
            Pill(
              l.curatedHijriMonth,
              selected: _window == _Window.hijri,
              onTap: () => setState(() => _window = _Window.hijri),
            ),
            Pill(
              l.curatedDates,
              selected: _window == _Window.dates,
              onTap: () => setState(() => _window = _Window.dates),
            ),
          ],
        ),
        if (_window == _Window.hijri)
          Wrap(
            spacing: 5.u,
            runSpacing: 6.u,
            children: [
              for (var m = 1; m <= 12; m++)
                Pill(hijriMonth(context, m), selected: _hijri == m, size: 8.8, onTap: () => setState(() => _hijri = m)),
            ],
          ),
        if (_window == _Window.dates)
          Row(
            children: [
              Expanded(
                child: AppButton(
                  _from == null ? l.curatedFrom : _dateText(_from!),
                  tone: ButtonTone.outline,
                  onTap: () => _pickDate(start: true),
                ),
              ),
              SizedBox(width: 6.u),
              Expanded(
                child: AppButton(
                  _until == null ? l.curatedUntil : _dateText(_until!),
                  tone: ButtonTone.outline,
                  onTap: () => _pickDate(start: false),
                ),
              ),
            ],
          ),
        SectionLabel(l.curatedRhythm),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            for (final d in {..._rhythms, _every})
              Pill(_everyName(context, d), selected: _every == d, onTap: () => setState(() => _every = d)),
          ],
        ),
        Muted(l.curatedRhythmSub, size: 9),
        OptionTile(l.curatedActive, multi: true, selected: _active, onTap: () => setState(() => _active = !_active)),
        if (id != null) AppButton(l.curatedDelete, tone: ButtonTone.text, onTap: _busy ? null : _delete),
      ],
    );
  }
}
