import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// Approved maqraa teachers, fetched once while the screen is open
/// rather than again on every rebuild.
final _maqraaProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.read(accountServiceProvider).select('maqraa_teachers', where: {'status': 'approved'}),
);

class HifzPlan {
  const HifzPlan(this.surah, this.dailyAyahs, this.reciter);
  final int surah;
  final int dailyAyahs;
  final String reciter;
}

final hifzPlanProvider = storeQuery<HifzPlan>((store, ref) async {
  final answers = await store.answers('hifz');
  final dailyLabels = ref.read(contentProvider).parts['hifz']!.questions[4].options;
  final daily = dailyLabels.indexOf(answers[4] ?? '');
  final surah = int.tryParse(await store.setting('hifz_surah') ?? '') ?? 67;
  return HifzPlan(surah, daily < 0 ? 2 : const [1, 2, 5, 5][daily], await store.setting('reciter') ?? 'husary');
});

/// The summary after the section's questions.
class HifzSummaryScreen extends ConsumerWidget {
  const HifzSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(hifzPlanProvider).valueOrNull;
    final quran = ref.watch(contentProvider).quran;
    if (plan == null) return const SizedBox.shrink();
    return AppScreen(
      title: context.l.choicesSummary,
      rafiq: false,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              context.l.start,
              onTap: () async {
                await ref.read(storeProvider).setSetting('hifz_surah', '${plan.surah}');
                if (context.mounted) context.pushReplacement('/hifz');
              },
            ),
          ),
          SizedBox(width: 5.u),
          Expanded(
            child: AppButton(context.l.edit, tone: ButtonTone.outline, onTap: () => _pickSurah(context, ref)),
          ),
        ],
      ),
      children: [
        Muted(context.l.summaryNote, size: 10),
        AppCard(
          child: Column(
            children: [
              KeyValueRow(
                context.l.sumStart,
                context.l.sumStartValue(
                  quran.surah(plan.surah).name,
                  plan.dailyAyahs == 1
                      ? context.l.oneAyah
                      : plan.dailyAyahs == 2
                      ? context.l.twoAyahs
                      : context.l.nAyahs(plan.dailyAyahs),
                ),
              ),
              KeyValueRow(context.l.sumListen, reciterName(context, plan.reciter)),
              KeyValueRow(context.l.sumReview, context.l.sumReviewValue),
              KeyValueRow(context.l.sumTest, context.l.sumTestValue),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickSurah(BuildContext context, WidgetRef ref) async {
    final quran = ref.read(contentProvider).quran;
    final chosen = await showAppSheet<int>(
      context,
      (context) => ListView(
        shrinkWrap: true,
        children: [
          for (var n = 114; n >= 1; n--)
            Padding(
              padding: EdgeInsets.only(bottom: 4.u),
              child: Reveal(
                child: OptionTile(
                  quran.surah(n).name,
                  sub: context.ayahs(quran.surah(n).count),
                  trailing: const SizedBox.shrink(),
                  onTap: () => Navigator.pop(context, n),
                ),
              ),
            ),
        ],
      ),
    );
    if (chosen != null) await ref.read(storeProvider).setSetting('hifz_surah', '$chosen');
  }
}

/// Screen 19.
class HifzPlanScreen extends ConsumerWidget {
  const HifzPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(hifzPlanProvider).valueOrNull;
    final items = ref.watch(hifzProvider).valueOrNull ?? const <HifzItem>[];
    final due = ref.watch(dueReviewsProvider).valueOrNull ?? const <HifzItem>[];
    final quran = ref.watch(contentProvider).quran;
    if (plan == null) return const SizedBox.shrink();
    final info = quran.surah(plan.surah);
    final inSurah = items.where((i) => i.surah == plan.surah).map((i) => i.ayah).toSet();
    final nextAyah = [for (var a = 1; a <= info.count; a++) a].where((a) => !inSurah.contains(a)).firstOrNull;
    final needs = items.where((i) => i.misses >= 2).toList()..sort((a, b) => b.misses - a.misses);
    final ratio = inSurah.length / info.count;
    return AppScreen(
      title: context.l.tabHifz,
      trailing: BarIcon(Ic.sparkles, label: context.l.prayerSurahsTitle, onTap: () => context.push('/prayer-surahs')),
      footer: AppButton(
        nextAyah == null ? context.l.hifzPickNext : context.l.startTodayAyah,
        onTap: () {
          if (nextAyah == null) {
            context.push('/prayer-surahs');
          } else {
            context.push('/hifz/ayah?surah=${plan.surah}&ayah=$nextAyah');
          }
        },
      ),
      children: [
        Body(context.l.hifzPitch, size: 10),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Heading(context.l.reachedAyah(inSurah.length, info.name))),
                  SizedBox(width: 6.u),
                  Text(
                    '${(ratio * 100).round()}%',
                    style: TextStyle(fontSize: 11.u, fontWeight: FontWeight.w700, color: context.tone.pineText),
                  ),
                ],
              ),
              SizedBox(height: 4.u),
              ProgressBar(ratio),
            ],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(context.l.todayLabel),
              if (nextAyah != null) Body(context.l.todayAyah(info.name, nextAyah), size: 10),
              Body(context.l.reviewDue(due.length), size: 10),
              if (due.isNotEmpty) ...[
                SizedBox(height: 4.u),
                AppButton(
                  context.l.reviewNow,
                  tone: ButtonTone.soft,
                  onTap: () => context.push('/hifz/ayah?surah=${due.first.surah}&ayah=${due.first.ayah}&review=1'),
                ),
              ],
            ],
          ),
        ),
        if (needs.isNotEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(context.l.needsFocus),
                Muted(context.l.needsFocusLine(needs.first.ayah, needs.first.misses), size: 10),
              ],
            ),
          ),
        Heading(context.l.yourMap),
        DotGrid(total: info.count, done: 0, columns: 15, pending: {for (final a in inSurah) a - 1}),
      ],
    );
  }
}

/// Fill-in-the-rest over mushaf text, then listen, repeat, recite.
class HifzAyahScreen extends ConsumerStatefulWidget {
  const HifzAyahScreen({required this.surah, required this.ayah, this.review = false, super.key});

  final int surah;
  final int ayah;
  final bool review;

  @override
  ConsumerState<HifzAyahScreen> createState() => _HifzAyahScreenState();
}

class _HifzAyahScreenState extends ConsumerState<HifzAyahScreen> {
  bool _revealed = false;
  bool _recording = false;
  String? _recordingPath;

  /// Stays on this device: saved privately, played back here, replaced next time.
  Future<void> _toggleRecording() async {
    final recorder = ref.read(recorderServiceProvider);
    if (_recording) {
      final path = await recorder.stop();
      if (mounted)
        setState(() {
          _recording = false;
          _recordingPath = path;
        });
      return;
    }
    final started = await recorder.start('hifz_${widget.surah}_${widget.ayah}');
    if (mounted) {
      if (started) {
        setState(() => _recording = true);
      } else {
        showNote(context, context.l.micUnavailableShort);
      }
    }
  }

  Future<void> _done(bool correct) async {
    final store = ref.read(storeProvider);
    final items = await store.hifzItems();
    final existing = items.where((i) => i.id == '${widget.surah}:${widget.ayah}').firstOrNull;
    if (existing == null) {
      await store.learnAyah(widget.surah, widget.ayah);
    } else {
      await store.reviewAyah(existing, correct: correct, source: 'self');
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final words = quran.ayah(widget.surah, widget.ayah).split(' ');
    final split = words.length <= 3 ? 1 : (words.length * 0.55).ceil();
    final head = words.take(split).join(' ');
    final tail = words.skip(split).join(' ');
    final meaning = ref.watch(tafsirProvider(widget.surah)).valueOrNull?[widget.ayah];
    return AppScreen(
      title: context.l.todayAyahTitle,
      rafiq: false,
      footer: _revealed
          ? Row(
              children: [
                Expanded(child: AppButton(context.l.gotIt, onTap: () => _done(true))),
                SizedBox(width: 5.u),
                Expanded(
                  child: AppButton(context.l.needMore, tone: ButtonTone.outline, onTap: () => _done(false)),
                ),
              ],
            )
          : AppButton(
              context.l.reciteVoice,
              icon: Ic.mic,
              onTap: () => context.push('/test/recite?surah=${widget.surah}&ayah=${widget.ayah}'),
            ),
      children: [
        Center(child: Pill(context.ayahLabel(widget.surah, widget.ayah))),
        AppCard(
          child: Column(
            children: [
              QuranText(head, size: 15),
              SizedBox(height: 4.u),
              AnimatedCrossFade(
                duration: Motion.medium,
                crossFadeState: _revealed ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                firstChild: Center(
                  child: Container(height: 2, width: 80.u, color: context.tone.line),
                ),
                secondChild: Center(child: QuranText(tail.isEmpty ? head : tail, size: 15)),
              ),
            ],
          ),
        ),
        Heading(context.l.completeAyah),
        OptionTile(context.l.showRest, selected: _revealed, onTap: () => setState(() => _revealed = true)),
        Row(
          children: [
            Expanded(
              child: AppButton(
                context.l.listenSheikh,
                icon: Ic.volume2,
                tone: ButtonTone.soft,
                onTap: () => ref.read(quranAudioProvider).playAyah(context, widget.surah, widget.ayah),
              ),
            ),
            SizedBox(width: 5.u),
            Expanded(
              child: AppButton(
                context.l.repeatIt,
                icon: Ic.repeat,
                tone: ButtonTone.soft,
                onTap: () => context.push('/ayah/${widget.surah}/${widget.ayah}/repeat'),
              ),
            ),
          ],
        ),
        if (meaning != null)
          InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Body(context.l.meaningLine(meaning), size: 9.8), Muted(context.l.tafsirMuyassar)],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                _recording ? context.l.stopRecording : context.l.recordMe,
                icon: _recording ? Ic.square : Ic.mic,
                tone: ButtonTone.outline,
                onTap: _toggleRecording,
              ),
            ),
            if (_recordingPath != null) ...[
              SizedBox(width: 5.u),
              Expanded(
                child: AppButton(
                  context.l.hearMe,
                  icon: Ic.play,
                  tone: ButtonTone.outline,
                  onTap: () => ref.read(audioServiceProvider).playFile(_recordingPath!),
                ),
              ),
            ],
          ],
        ),
        Muted(context.l.recordingLocal, center: true),
      ],
    );
  }
}

/// Sessions need volunteers, supervision and legal sign-off, so only
/// the booking request is live for now and the screen says what comes next.
class MaqraaScreen extends ConsumerWidget {
  const MaqraaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppScreen(
      title: context.l.maqraaTitle,
      children: [
        Body(context.l.maqraaBody),
        FutureBuilder(
          future: ref.watch(_maqraaProvider.future),
          builder: (context, snap) {
            final rows = snap.data ?? const [];
            if (rows.isEmpty) return EmptyNote(context.l.maqraaEmpty, icon: Ic.mic);
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.only(bottom: 5.u),
                    child: AppCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [Heading(r['name'] as String), Muted(r['note'] as String? ?? '')],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        InfoCard(child: Body(context.l.maqraaRules, size: 9.8)),
      ],
    );
  }
}

const _prayerSurahs = [108, 103, 107, 102, 101, 112, 113, 114];

class PrayerSurahsScreen extends ConsumerStatefulWidget {
  const PrayerSurahsScreen({super.key});

  @override
  ConsumerState<PrayerSurahsScreen> createState() => _PrayerSurahsScreenState();
}

class _PrayerSurahsScreenState extends ConsumerState<PrayerSurahsScreen> {
  int? _surah;
  int _pace = 1;

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    return AppScreen(
      title: context.l.prayerSurahsTitle,
      footer: AppButton(
        _surah == null ? context.l.pickSurah : context.l.startSurah(quran.surah(_surah!).name),
        onTap: _surah == null
            ? null
            : () async {
                final store = ref.read(storeProvider);
                await store.setSetting('hifz_surah', '$_surah');
                await store.setJsonSetting('prayer_surah_plan', {
                  'surah': _surah,
                  'pace': _pace,
                  'start': dateKey(store.now),
                });
                if (context.mounted) context.pushReplacement('/prayer-surahs/week');
              },
      ),
      children: [
        Heading(context.l.prayerSurahsPitch),
        Muted(context.l.youChoose),
        for (final n in _prayerSurahs)
          OptionTile(
            quran.surah(n).name,
            sub: context.ayahs(quran.surah(n).count),
            selected: _surah == n,
            onTap: () => setState(() => _surah = n),
          ),
        Heading(context.l.paceAsk),
        Segmented(
          items: [context.l.paceDay, context.l.paceWeek, context.l.paceTwoWeeks],
          selected: _pace,
          onChanged: (v) => setState(() => _pace = v),
        ),
      ],
    );
  }
}

final _surahPlanProvider = storeQuery((s, _) => s.jsonSetting('prayer_surah_plan'));

class PrayerSurahWeekScreen extends ConsumerWidget {
  const PrayerSurahWeekScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(_surahPlanProvider).valueOrNull;
    if (plan == null || plan['surah'] == null)
      return AppScreen(title: context.l.prayerSurahsTitle, children: [EmptyNote(context.l.noSurahPlan)]);
    final quran = ref.watch(contentProvider).quran;
    final surah = plan['surah'] as int;
    final count = quran.surah(surah).count;
    final items = ref.watch(hifzProvider).valueOrNull ?? const <HifzItem>[];
    final known = items.where((i) => i.surah == surah).map((i) => i.ayah).toSet();
    final start = DateTime.parse(plan['start'] as String);
    final day = DateTime.now().difference(start).inDays.clamp(0, 6);
    final perDay = (count / 5).ceil();
    final next = [for (var a = 1; a <= count; a++) a].where((a) => !known.contains(a)).firstOrNull;
    final hourly = ref.watch(_hourlyProvider).valueOrNull ?? false;
    return AppScreen(
      title: context.l.surahThisWeek(quran.surah(surah).name),
      footer: AppButton(
        context.l.todaySurahAyah,
        onTap: next == null ? null : () => context.push('/hifz/ayah?surah=$surah&ayah=$next'),
      ),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Pill(context.l.dayOf7(day + 1))),
            SizedBox(width: 6.u),
            Flexible(child: Muted(context.l.memorizedOf(known.length, count), size: 10)),
          ],
        ),
        AppCard(
          child: Column(
            children: [
              for (var d = 0; d < 7; d++)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 2.5.u),
                  child: Row(
                    children: [
                      Icon(
                        d < day ? Ic.circleCheck : (d == day ? Ic.circleDot : Ic.circle),
                        size: 11.u,
                        color: d <= day ? context.tone.pine : context.tone.outline,
                      ),
                      SizedBox(width: 6.u),
                      SizedBox(
                        width: 50.u,
                        child: Body(weekdayName(context, start.add(Duration(days: d))), size: 10),
                      ),
                      Expanded(
                        child: Muted(
                          d < 5
                              ? context.l.ayahRange(
                                  d * perDay + 1 > count ? count : d * perDay + 1,
                                  (d + 1) * perDay > count ? count : (d + 1) * perDay,
                                )
                              : (d == 5 ? context.l.wholeSurah : context.l.prayWithIt),
                          size: 10,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        OptionTile(
          context.l.hourlyNotice,
          sub: context.l.hourlyWindow,
          multi: true,
          selected: hourly,
          onTap: () async {
            final store = ref.read(storeProvider);
            final l = context.l;
            await store.setFlag('hifz_hourly', !hourly);
            if (hourly) {
              await ref.read(notificationServiceProvider).cancelRange(NoticeIds.hifz, NoticeIds.hifz + 29);
            } else if (next != null) {
              await planHourly(ref, surah, next, l.noticeHourlyTitle(quran.surah(surah).name), [
                l.actListen,
                l.actRepeat,
                l.actExplain,
                l.gotIt,
              ]);
            }
          },
        ),
      ],
    );
  }
}

final _hourlyProvider = storeQuery((s, _) => s.flag('hifz_hourly'));

/// Plans one notification an hour for the verse being memorized, 9am to 9pm for
/// the next two days. Prayer notices stay in a separate channel and take priority.
Future<void> planHourly(WidgetRef ref, int surah, int ayah, String title, List<String> labels) async {
  final notifications = ref.read(notificationServiceProvider);
  final quran = ref.read(contentProvider).quran;
  final now = DateTime.now();
  // Only this verse's own range: the wird and custom reminders sit right after it.
  await notifications.cancelRange(NoticeIds.hifz, NoticeIds.hifz + 29);
  var id = NoticeIds.hifz;
  for (var d = 0; d < 2; d++) {
    final date = now.add(Duration(days: d));
    for (var h = 9; h <= 21; h++) {
      final at = DateTime(date.year, date.month, date.day, h);
      if (at.isBefore(now)) continue;
      await notifications.schedule(
        LocalNotice(
          id: id++,
          at: at,
          title: title,
          body: '${quran.ayah(surah, ayah)} (${quran.surah(surah).name} $ayah)',
          channel: 'hifz',
          payload: '/hifz/ayah?surah=$surah&ayah=$ayah',
          actions: [
            NoticeAction('listen:$surah:$ayah', labels[0]),
            NoticeAction('repeat:$surah:$ayah', labels[1]),
            NoticeAction('explain:$surah:$ayah', labels[2]),
            NoticeAction('learned:$surah:$ayah', labels[3]),
          ],
        ),
      );
    }
  }
}
