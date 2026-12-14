import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';

final _openDuasProvider = storeQuery((s, _) => s.privateDuas('open'));
final _answeredDuasProvider = storeQuery((s, _) => s.privateDuas('answered'));

/// Lives only on this device; reminders never carry the text.
class MyDuasScreen extends ConsumerStatefulWidget {
  const MyDuasScreen({super.key});

  @override
  ConsumerState<MyDuasScreen> createState() => _MyDuasScreenState();
}

class _MyDuasScreenState extends ConsumerState<MyDuasScreen> {
  int _tab = 0;

  Future<void> _add() async {
    final controller = TextEditingController();
    final text = await showAppSheet<String>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.writeDua),
          SizedBox(height: 6.u),
          TextField(
            controller: controller,
            maxLines: 3,
            autofocus: true,
            decoration: InputDecoration(hintText: context.l.duaPrivateHint),
          ),
          SizedBox(height: 6.u),
          AppButton(context.l.save, onTap: () => Navigator.pop(context, controller.text.trim())),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.isEmpty) return;
    await ref.read(storeProvider).addPrivateDua(text);
    await _replanDuaNotices();
  }

  /// Reminders quote open duas, so they follow every change to the list.
  Future<void> _replanDuaNotices() async {
    if (!mounted) return;
    final l = context.l;
    final reminders = ref.read(remindersProvider);
    final schedule = ref.read(scheduleProvider);
    await reminders.planAdhan(schedule, l);
    await reminders.planCompanion(schedule);
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(_openDuasProvider).valueOrNull ?? const <DbRow>[];
    final answered = ref.watch(_answeredDuasProvider).valueOrNull ?? const <DbRow>[];
    final list = _tab == 0 ? open : answered;
    final now = DateTime.now();
    return AppScreen(
      title: context.l.myDuasTitle,
      footer: AppButton(context.l.writeDua, icon: Ic.plus, onTap: _add),
      children: [
        Segmented(
          items: [context.l.duasOpen(open.length), context.l.duasAnswered(answered.length)],
          selected: _tab,
          onChanged: (v) => setState(() => _tab = v),
        ),
        if (_tab == 0 && open.isNotEmpty) const _KeepAsking(),
        if (list.isEmpty) EmptyNote(context.l.duasEmpty, icon: Ic.feather),
        for (final d in list)
          AppCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Body(d['body']! as String, size: 10.5),
                      Muted(
                        context.l.sinceDays(
                          now.difference(DateTime.fromMillisecondsSinceEpoch(d['created_at']! as int)).inDays,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_tab == 0)
                  Pressable(
                    onTap: () async {
                      await ref.read(storeProvider).answerPrivateDua(d);
                      await _replanDuaNotices();
                    },
                    semanticLabel: context.l.duaAnsweredAction,
                    child: Icon(Ic.heart, size: 15.u, color: context.tone.amber),
                  ),
              ],
            ),
          ),
        if (now.weekday == DateTime.thursday) InfoCard(child: Body(context.l.fridayReminder, size: 10)),
      ],
    );
  }
}

/// Shown above duas still waiting for an answer: one reason to keep asking
/// each day, from the Quran or an authenticated hadith.
class _KeepAsking extends StatefulWidget {
  const _KeepAsking();

  @override
  State<_KeepAsking> createState() => _KeepAskingState();
}

class _KeepAskingState extends State<_KeepAsking> {
  static const _count = 6;
  late int _index = DateTime.now().difference(DateTime(2026)).inDays % _count;

  @override
  Widget build(BuildContext context) {
    final (String lead, Widget text) = switch (_index) {
      0 => (context.l.persistYujab, const HadithCard('yujab', size: 11.5, boxed: false)),
      1 => (context.l.persistAktharu, const HadithCard('aktharu', size: 11.5, boxed: false)),
      2 => (context.l.persistSifran, const HadithCard('sifran', size: 11.5, boxed: false)),
      3 => (context.l.persistZakariya, const AyahCard(surah: 19, ayah: 4, from: 9, size: 13, boxed: false)),
      4 => (
        context.l.persistYaqub,
        const AyahCard(surah: 12, ayah: 87, from: 6, until: 11, size: 13, boxed: false),
      ),
      _ => (context.l.persistNear, const AyahCard(surah: 2, ayah: 186, until: 11, size: 13, boxed: false)),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.heart, size: 13.u, color: context.tone.amber),
              SizedBox(width: 5.u),
              Expanded(child: Heading(context.l.persistTitle, size: 11)),
              Pressable(
                onTap: () => setState(() => _index = (_index + 1) % _count),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4.u, vertical: 2.u),
                  child: Muted(context.l.persistNext, size: 9.5),
                ),
              ),
            ],
          ),
          SizedBox(height: 6.u),
          AnimatedSwitcher(
            duration: Motion.medium,
            switchInCurve: Motion.swapIn,
            switchOutCurve: Motion.swapOut,
            child: Column(
              key: ValueKey(_index),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Body(lead, size: 10), SizedBox(height: 4.u), text],
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 27. Device only, behind biometrics, with an immediate wipe.
class RepentanceScreen extends ConsumerStatefulWidget {
  const RepentanceScreen({super.key});

  @override
  ConsumerState<RepentanceScreen> createState() => _RepentanceScreenState();
}

class _RepentanceScreenState extends ConsumerState<RepentanceScreen> {
  bool _unlocked = false;
  bool _denied = false;
  String? _topic;
  Set<int> _steps = {};
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _unlock();
  }

  Future<void> _unlock() async {
    final ok = await ref.read(externalServiceProvider).authenticate('Rakatain');
    final saved = await ref.read(storeProvider).repentance();
    if (!mounted) return;
    setState(() {
      _unlocked = ok;
      _denied = !ok;
      _topic = saved?['topic'] as String?;
      _steps =
          saved?['steps'] == null ? {} : (jsonDecode(saved!['steps']! as String) as List).cast<int>().toSet();
    });
  }

  Future<void> _save() => ref.read(storeProvider).saveRepentance(_topic, _steps);

  @override
  Widget build(BuildContext context) {
    final topics = [context.l.topicBackbite, context.l.topicOaths, context.l.topicGaze, context.l.topicOther];
    final steps = [context.l.stepStopped, context.l.stepRegret, context.l.stepRestore];
    if (!_unlocked) {
      return AppScreen(
        title: context.l.repentTitle,
        rafiq: false,
        children: [
          EmptyNote(_denied ? context.l.lockFailed : context.l.unlocking, icon: Ic.lock),
          if (_denied) AppButton(context.l.tryAgain, onTap: _unlock),
        ],
      );
    }
    final hadith = ref.watch(contentProvider).hadith['sayyid']!;
    return AppScreen(
      title: context.l.myPage,
      rafiq: false,
      children: [
        InfoCard(child: Body(context.l.repentPrivate, size: 9.8)),
        Heading(context.l.repentAsk),
        Wrap(
          spacing: 5.u,
          runSpacing: 5.u,
          children: [
            for (final t in topics)
              Pill(
                t,
                size: 10,
                selected: _topic == t,
                onTap: () {
                  setState(() => _topic = t);
                  _save();
                },
              ),
          ],
        ),
        Heading(context.l.yourSteps),
        for (final (i, s) in steps.indexed)
          OptionTile(
            s,
            multi: true,
            selected: _steps.contains(i),
            onTap: () {
              setState(() => _steps.contains(i) ? _steps.remove(i) : _steps.add(i));
              _save();
            },
          ),
        AppCard(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.sayyidTitle),
              SizedBox(height: 3.u),
              Text(
                _expanded ? hadith.text : '${hadith.text.split('\u060C').first}…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.naskh,
                  fontSize: 12.u,
                  height: 1.8,
                  color: context.tone.pineText,
                ),
              ),
              RefLine(context.citation(hadith.sources)),
              if (!_expanded) Muted(context.l.openFullText, center: true),
            ],
          ),
        ),
        AppButton(
          context.l.wipeNow,
          tone: ButtonTone.text,
          onTap: () async {
            await ref.read(storeProvider).wipeRepentance();
            if (context.mounted) context.pop();
          },
        ),
      ],
    );
  }
}

class _NightSummary {
  const _NightSummary(this.prayers, this.pages, this.mulk);
  final int prayers;
  final int pages;
  final bool mulk;
}

final _nightProvider = storeQuery<_NightSummary>((store, _) async {
  final now = store.now;
  final logs = await store.prayerLogs(now, now);
  final start = DateTime(now.year, now.month, now.day);
  final pages = await store.eventTotal('page_read', start);
  final habit = await store.activeHabit();
  final done = habit == null ? false : (await store.habitProgress(habit.id)).isDone(now);
  return _NightSummary(logs.length, pages, done);
});

/// Screen 28: thirty seconds, no blame.
class NightReviewScreen extends ConsumerWidget {
  const NightReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(_nightProvider).valueOrNull ?? const _NightSummary(0, 0, false);
    return AppScreen(
      night: true,
      rafiq: false,
      title: context.l.beforeSleep,
      children: [
        AppCard(
          child: Column(
            children: [
              KeyValueRow(context.l.prayersLabel, context.l.xOf5(s.prayers)),
              KeyValueRow(
                context.l.tabQuran,
                s.pages == 0 ? context.l.notYet : context.l.nPagesRead(s.pages),
              ),
              KeyValueRow(context.l.surahMulkLabel, s.mulk ? context.l.doneWord : context.l.notYet),
            ],
          ),
        ),
        if (!s.mulk) AppButton(context.l.openMulk, onTap: () => context.push('/mushaf?surah=67&visit=1')),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.hardTomorrow),
              SizedBox(height: 4.u),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      context.l.samePlan,
                      tone: ButtonTone.outline,
                      onTap: () => context.pop(),
                    ),
                  ),
                  SizedBox(width: 5.u),
                  Expanded(
                    child: AppButton(
                      context.l.smallerPlan,
                      onTap: () async {
                        await ref
                            .read(storeProvider)
                            .setSetting(
                              'plan_light_until',
                              DateTime.now().add(const Duration(days: 1)).toIso8601String(),
                            );
                        if (context.mounted) context.pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: 10.u),
          child: Text(
            context.l.sleepDua,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 15.u, height: 1.8, color: AppColors.nightInk),
          ),
        ),
        Muted(context.l.sleepDuaRef, center: true),
      ],
    );
  }
}

/// Screen 29: built from the week's log, proposing exactly one change.
class WeeklyReportScreen extends ConsumerWidget {
  const WeeklyReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(_weekProvider).valueOrNull;
    if (logs == null) return const LoadingScreen();
    final (steady, weak) = logs;
    return AppScreen(
      title: context.l.weekReportTitle,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(context.l.whatHeld),
              Body(
                steady.$2 == 0
                    ? context.l.weekNoData
                    : context.l.heldLine(prayerName(context, Prayer.values[steady.$1]), steady.$2),
                size: 10,
              ),
            ],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(context.l.needsHelp),
              Body(context.l.needsLine(prayerName(context, Prayer.values[weak.$1]), weak.$2), size: 10),
            ],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.nextWeek),
              Body(context.l.nextWeekProposal, size: 10),
              SizedBox(height: 4.u),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      context.l.agreeShort,
                      onTap: () => context.push('/settings/notifications'),
                    ),
                  ),
                  SizedBox(width: 5.u),
                  Expanded(
                    child: AppButton(
                      context.l.changeIt,
                      tone: ButtonTone.outline,
                      onTap: () => context.push('/plan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

typedef _PrayerStat = (int, int);

final _weekProvider = storeQuery<(_PrayerStat, _PrayerStat)>((store, _) async {
  final now = store.now;
  final logs = await store.prayerLogs(now.subtract(const Duration(days: 6)), now);
  final counts = List.filled(5, 0);
  logs.forEach((key, state) {
    if (state == PrayerState.onTime) counts[int.parse(key.split(':').last)]++;
  });
  var best = 0, worst = 0;
  for (var i = 0; i < 5; i++) {
    if (counts[i] > counts[best]) best = i;
    if (counts[i] < counts[worst]) worst = i;
  }
  return ((best, counts[best]), (worst, counts[worst]));
});
