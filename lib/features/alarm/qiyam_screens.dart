import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/domain/qiyam_plan.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// Tonight's qiyam: where the reader stands, a reading planned for the
/// rak'ahs and verses they choose, an intention with its duas, the night's
/// dua and the witr. Everything that can turn does, so a second visit is not a
/// repeat of the first.
class QiyamWhyScreen extends ConsumerStatefulWidget {
  const QiyamWhyScreen({this.rakaat, this.verses, super.key});

  /// Chosen before the page opened, as when Rafiq sends the reader here.
  final int? rakaat;
  final int? verses;

  @override
  ConsumerState<QiyamWhyScreen> createState() => _QiyamWhyScreenState();
}

final _qiyamContentProvider = FutureProvider<Map<String, dynamic>>(
  (ref) async =>
      jsonDecode(await ref.read(assetBundleProvider).loadString('assets/content/qiyam.json')) as Map<String, dynamic>,
);

final _qiyamStandingProvider = FutureProvider.autoDispose<QiyamStanding>((ref) async {
  ref.watch(revisionProvider);
  final store = ref.read(storeProvider);
  final month = store.now.subtract(const Duration(days: 30));
  return QiyamStanding.of(
    now: store.now,
    prayed: await store.eventsSince('qiyam', month),
    visits: [for (final (at, _) in await store.eventsSince('qiyam_seen', month)) at],
  );
});

const _rakaatChoices = [1, 2, 4, 8, 11];

String _rakaatText(BuildContext context, int n) =>
    counted(n, one: context.l.rakahOne, two: context.l.rakahTwo, few: context.l.rakahFew, many: context.l.rakahMany);

String _versesText(BuildContext context, int n) =>
    counted(n, one: context.l.ayahOne, two: context.l.ayahTwo, few: context.l.ayahFew, many: context.l.ayahMany);
const _verseChoices = [10, 100, 500, 1000];

class _QiyamWhyScreenState extends ConsumerState<QiyamWhyScreen> {
  late int? _rakaat = widget.rakaat;
  late int? _verses = widget.verses;
  String? _intention;
  bool _marked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_noteVisit());
  }

  /// Opening the page is remembered once a night, so tomorrow can tell a
  /// night that was meant from one that was not thought of.
  Future<void> _noteVisit() async {
    final store = ref.read(storeProvider);
    final night = nightOf(store.now);
    final seen = await store.eventsSince('qiyam_seen', night);
    if (seen.isEmpty) await store.logEvent('qiyam_seen');
    final prayed = await store.eventsSince('qiyam', night.add(const Duration(hours: 12)));
    if (mounted && prayed.isNotEmpty) setState(() => _marked = true);
  }

  Future<void> _markPrayed(int rakaat, int verses) async {
    final store = ref.read(storeProvider);
    await store.logEvent('qiyam', ref: 'verses:$verses', amount: rakaat);
    ref.invalidate(_qiyamStandingProvider);
    if (!mounted) return;
    setState(() => _marked = true);
    showNote(context, context.l.qiyamMarked);
  }

  String _standingText(BuildContext context, QiyamStanding s) {
    final l = context.l;
    return switch (s.mood) {
      QiyamMood.start => l.qiyamMoodStart,
      QiyamMood.prayedLastNight when s.streak > 1 => l.qiyamMoodStreak(toArabicDigits(s.streak)),
      QiyamMood.prayedLastNight => l.qiyamMoodPrayed,
      QiyamMood.meantToYesterday => l.qiyamMoodMeant,
      QiyamMood.slipped => l.qiyamMoodSlipped,
      QiyamMood.away => l.qiyamMoodAway,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final content = ref.watch(_qiyamContentProvider).valueOrNull;
    final standing = ref.watch(_qiyamStandingProvider).valueOrNull;
    final store = ref.watch(storeProvider);
    if (content == null || standing == null) {
      return AppScreen(title: l.qiyamWhy, children: const [VerseLoader()]);
    }
    final quran = ref.watch(contentProvider).quran;
    final night = CompanionPlanner.dayNumber(nightOf(store.now));
    final rakaat = _rakaat ?? standing.suggestedRakaat;
    final verses = _verses ?? standing.suggestedVerses;
    final plan = planQiyam(
      counts: [for (final s in quran.surahs) s.count],
      rakaat: rakaat,
      verses: verses,
      night: night,
    );
    final duas = (content['duas'] as List).cast<Map<String, dynamic>>();
    final dua = duas[night % duas.length];
    final virtues = (content['virtues'] as List).cast<String>();
    final intentions = (content['intentions'] as List).cast<Map<String, dynamic>>();
    final intention = intentions.where((i) => i['key'] == _intention).firstOrNull;
    final witr = (content['witr'] as List).cast<Map<String, dynamic>>();

    return AppScreen(
      title: l.qiyamWhy,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              _marked ? l.qiyamMarkedShort : l.qiyamIPrayed,
              onTap: _marked ? null : () => _markPrayed(rakaat, plan.verses),
            ),
          ),
          SizedBox(width: 6.u),
          Expanded(
            child: AppButton(l.qiyamAlarm, tone: ButtonTone.soft, onTap: () => context.push('/qiyam/plan')),
          ),
        ],
      ),
      children: [
        AppCard(
          child: Row(
            children: [
              FeatureArt(Ic.moon, size: 11),
              SizedBox(width: 7.u),
              Expanded(
                child: Text(_standingText(context, standing), style: TextStyle(fontSize: 10.u, height: 1.7)),
              ),
            ],
          ),
        ),
        SectionLabel(l.qiyamTonight),
        Muted(l.qiyamRakaatAsk, size: 9.5),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            for (final r in _rakaatChoices)
              Pill(_rakaatText(context, r), selected: rakaat == r, onTap: () => setState(() => _rakaat = r)),
          ],
        ),
        Muted(l.qiyamVersesAsk, size: 9.5),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            for (final v in _verseChoices)
              Pill(_versesText(context, v), selected: verses == v, onTap: () => setState(() => _verses = v)),
          ],
        ),
        const HadithCard('qAyat', size: 11),
        _PlanCard(plan: plan),
        SectionLabel(l.qiyamIntention),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            for (final i in intentions)
              Pill(
                i['label'] as String,
                selected: _intention == i['key'],
                onTap: () => setState(() => _intention = _intention == i['key'] ? null : i['key'] as String),
              ),
          ],
        ),
        if (intention != null) ...[
          Muted(intention['tip'] as String, size: 10),
          AyahCard(
            surah: (intention['ayah'] as List)[0] as int,
            ayah: (intention['ayah'] as List)[1] as int,
            to: (intention['ayah'] as List)[2] == (intention['ayah'] as List)[1]
                ? null
                : (intention['ayah'] as List)[2] as int,
            size: 12,
          ),
          for (final h in (intention['h'] as List).cast<String>()) HadithCard(h, size: 11.5),
        ],
        SectionLabel(l.qiyamDuaTonight),
        HadithCard(dua['h'] as String, size: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(l.qiyamDuaWhy, size: 10),
              SizedBox(height: 3.u),
              Text(dua['why'] as String, style: TextStyle(fontSize: 10.u, height: 1.7)),
            ],
          ),
        ),
        SectionLabel(l.qiyamWitr),
        for (final w in witr) ...[
          Text(w['t'] as String, style: TextStyle(fontSize: 10.u, height: 1.7)),
          HadithCard(w['h'] as String, size: 11),
        ],
        SectionLabel(l.qiyamVirtue),
        HadithCard(virtues[night % virtues.length], size: 11.5),
        HadithCard(virtues[(night + 1) % virtues.length], size: 11.5),
      ],
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({required this.plan});

  final QiyamPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final quran = ref.watch(contentProvider).quran;
    String part(QiyamPart p) {
      final s = quran.surah(p.surah);
      final whole = p.from == 1 && p.to == s.count;
      return whole
          ? l.qiyamPartWhole(s.name, _versesText(context, p.length))
          : l.qiyamPartRange(s.name, toArabicDigits(p.from), toArabicDigits(p.to));
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(
            '${l.qiyamVersesLabel}: ${toArabicDigits(plan.verses)}  ·  '
            '${l.qiyamRakaatLabel}: ${toArabicDigits(plan.rakaat.length)}',
            size: 10.5,
          ),
          SizedBox(height: 6.u),
          for (final (i, r) in plan.rakaat.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: 5.u),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 52.u,
                    child: Text(
                      i == plan.rakaat.length - 1 && plan.rakaat.length.isOdd
                          ? l.qiyamWitrRakah
                          : l.qiyamRakahN(toArabicDigits(i + 1)),
                      style: TextStyle(fontSize: 9.5.u, fontWeight: FontWeight.w600, color: context.tone.pine),
                    ),
                  ),
                  Expanded(
                    child: Text(r.map(part).join('، '), style: TextStyle(fontSize: 9.5.u, height: 1.6)),
                  ),
                ],
              ),
            ),
          Muted(l.qiyamPlanNote, size: 8.8),
          SizedBox(height: 6.u),
          AppButton(
            l.qiyamStartReading,
            tone: ButtonTone.soft,
            onTap: () => context.push('/mushaf?surah=${plan.first.surah}&ayah=${plan.first.from}&visit=1'),
          ),
        ],
      ),
    );
  }
}

class QiyamPlanScreen extends ConsumerStatefulWidget {
  const QiyamPlanScreen({super.key});

  @override
  ConsumerState<QiyamPlanScreen> createState() => _QiyamPlanScreenState();
}

class _QiyamPlanScreenState extends ConsumerState<QiyamPlanScreen> {
  String _plan = 'weekly';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final third = ref.watch(scheduleProvider).lastThirdStart(now);
    return AppScreen(
      title: context.l.qiyamPlanTitle,
      footer: AppButton(
        context.l.setAlarm,
        onTap: () async {
          final store = ref.read(storeProvider);
          final l = context.l;
          await store.setSetting('qiyam_plan', _plan);
          await ref.read(remindersProvider).planQiyam(ref.read(scheduleProvider), l);
          if (context.mounted) {
            showNote(context, context.l.alarmSet);
            context.pop();
          }
        },
      ),
      children: [
        Muted(context.l.startSmallStay, size: 10),
        OptionTile(context.l.qiyamWeekly, selected: _plan == 'weekly', onTap: () => setState(() => _plan = 'weekly')),
        OptionTile(context.l.qiyamThuFri, selected: _plan == 'thu_fri', onTap: () => setState(() => _plan = 'thu_fri')),
        OptionTile(
          context.l.qiyamNightly,
          selected: _plan == 'nightly',
          onTap: () => setState(() => _plan = 'nightly'),
        ),
        const HadithCard('adwam', size: 11.5),
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Muted(context.l.lastThirdToday), Muted(context.l.computedFromYou)],
                ),
              ),
              SizedBox(width: 6.u),
              Flexible(child: Heading('${clock(third)} ${clockPeriod(context, third)}', size: 13)),
            ],
          ),
        ),
      ],
    );
  }
}

class QiyamRingScreen extends ConsumerWidget {
  const QiyamRingScreen({this.alarmId, super.key});

  final int? alarmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(activeProfileProvider).valueOrNull?.name;
    final now = DateTime.now();
    Future<void> stop() async {
      if (alarmId != null) await ref.read(alarmServiceProvider).stop(alarmId!);
    }

    return AppScreen(
      night: true,
      showBar: false,
      rafiq: false,
      scroll: false,
      children: [
        const Spacer(),
        Text(
          clock(now),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 42.u, fontWeight: FontWeight.w700, color: AppColors.nightInk),
        ),
        Muted(context.l.lastThirdCity, size: 10, center: true),
        SizedBox(height: 12.u),
        Text(
          name == null ? context.l.qiyamCall : context.l.qiyamCallNamed(name),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15.u, fontWeight: FontWeight.w600, color: AppColors.nightInk),
        ),
        SizedBox(height: 10.u),
        Muted(context.l.whyThisTime, center: true),
        const HadithCard('nuzul', size: 11.5),
        const Spacer(),
        AppButton(
          context.l.iRose,
          onTap: () async {
            await stop();
            await ref.read(storeProvider).logEvent('qiyam');
            if (context.mounted) context.go('/mushaf');
          },
        ),
        AppButton(
          context.l.notTonight,
          tone: ButtonTone.text,
          onTap: () async {
            await stop();
            if (context.mounted) context.go('/home');
          },
        ),
        SizedBox(height: 8.u),
      ],
    );
  }
}
