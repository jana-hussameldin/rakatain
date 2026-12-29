import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/routes.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/home_widget.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/features/library/verse_screens.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/broadcast/broadcast_screens.dart';
import 'package:rakatain/features/home/daypart_mode.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/settings/install.dart';
import 'package:rakatain/features/settings/inbox_screen.dart';
import 'package:rakatain/features/sahaba/sahaba_screens.dart';
import 'package:rakatain/features/tools/widget_screen.dart';
import 'package:rakatain/features/settings/web_reminders.dart';
import 'package:rakatain/features/tools/self_screens.dart';

class NextStep {
  const NextStep(this.title, this.minutes, this.route);
  final String title;
  final int minutes;
  final String route;
}

/// The home screen is where a launch lands, so it is where a tap on the home
/// screen widget is turned into a screen. The widget asks for `/prayer/log`;
/// without this the app would open on whatever was last on screen.
BuildContext? _lastContext;
bool _routesWired = false;
String? _openedRoute;

void _wireWidgetRoutes() {
  if (_routesWired) return;
  _routesWired = true;
  // A tap while the app is already running arrives as a new intent, which the
  // activity forwards here.
  HomeWidgetBridge.listenRoutes((route) async => _openWidgetRoute(route));
}

void _openWidgetRoute(String? route, {bool once = false}) {
  if (route == null) return;
  // A launch route is the same on every rebuild, so it is opened once. A tap
  // while the app is running always opens, even to the screen it is already on.
  if (once && route == _openedRoute) return;
  final context = _lastContext;
  if (context == null || !context.mounted) return;
  if (once) _openedRoute = route;
  openRoute(context, route);
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  NextStep _step(BuildContext context, DateTime now, PrayerSchedule schedule) {
    return switch (daypartOf(now)) {
      Daypart.dawn || Daypart.morning => NextStep(context.l.adhkarMorning, 5, '/adhkar/morning'),
      Daypart.noon => NextStep(context.l.stepPage, 3, '/mushaf'),
      Daypart.afternoon || Daypart.evening => NextStep(context.l.adhkarEvening, 5, '/adhkar/evening'),
      Daypart.night => NextStep(context.l.stepNightReview, 1, '/night-review'),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(minuteProvider).valueOrNull ?? DateTime.now();
    final schedule = ref.watch(scheduleProvider);
    final profile = ref.watch(activeProfileProvider).valueOrNull;
    final position = ref.watch(readPositionProvider).valueOrNull;
    final habit = ref.watch(activeHabitProvider).valueOrNull;
    final next = schedule.next(now);
    final hijri = HijriDate.fromGregorian(now);
    final step = _step(context, now, schedule);
    final name = profile?.name;
    final greeting = now.hour < 12 ? context.l.greetMorning : context.l.greetEvening;
    final intakeDue = ref.watch(intakeDueProvider).valueOrNull ?? false;
    final habitDay = ref.watch(_habitDayProvider).valueOrNull ?? 0;
    final excused = ref.watch(excusedSinceProvider).valueOrNull;
    final away = ref.watch(travelProvider).valueOrNull ?? false;
    final qada = ref.watch(qadaProvider).valueOrNull;
    _lastContext = context;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      unawaited(syncHomeWidget(context, ref));
      if (excused != null) unawaited(_markExcusedToday(ref));
      _wireWidgetRoutes();
      _openWidgetRoute(HomeWidgetBridge.initialRoute(), once: true);
      unawaited(maybeStartTour(context, ref));
    });

    return AppScreen(
      back: false,
      showBar: false,
      children: [
        SizedBox(height: 4.u),
        Row(
          children: [
            Expanded(child: Heading(name == null ? greeting : context.l.greetNamed(greeting, name), size: 15)),
            const TourAnchor(id: 'bell', child: InboxBell()),
            SizedBox(width: 6.u),
            Pressable(
              onTap: () => ref.read(storeProvider).setSetting('theme', isNight(context) ? 'light' : 'dark'),
              semanticLabel: isNight(context) ? context.l.modeLight : context.l.modeDark,
              child: Container(
                width: 28.u,
                height: 28.u,
                decoration: BoxDecoration(
                  color: surfaceOf(context),
                  shape: BoxShape.circle,
                  border: Border.all(color: isNight(context) ? AppColors.nightLine : context.tone.line),
                ),
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  transitionBuilder: (child, a) => RotationTransition(
                    turns: a,
                    child: FadeTransition(opacity: a, child: child),
                  ),
                  child: Icon(
                    isNight(context) ? Ic.sunMedium : Ic.moon,
                    key: ValueKey(isNight(context)),
                    size: 13.u,
                    color: isNight(context) ? AppColors.kidSun : context.tone.pine,
                  ),
                ),
              ),
            ),
          ],
        ),
        Muted(
          context.l.homeDate(weekdayName(context, now), toArabicDigits(hijri.day), hijriMonth(context, hijri.month)),
          size: 10,
        ),
        TourAnchor(
          id: 'prayer',
          child: Pressable(
            onTap: () => context.go('/worship'),
            child: ArchCard(
              child: Column(
                children: [
                  Text(
                    context.l.nextPrayer,
                    style: TextStyle(fontSize: 9.5.u, color: const Color(0xCCFFFFFF)),
                  ),
                  SizedBox(height: 4.u),
                  PrayerCountdown(schedule: schedule, nameOf: (p) => prayerName(context, p)),
                  SizedBox(height: 4.u),
                  Text(
                    '${prayerName(context, next.prayer)} ${clock(next.at)} ${clockPeriod(context, next.at)}',
                    style: TextStyle(fontSize: 10.u, color: const Color(0xCCFFFFFF)),
                  ),
                ],
              ),
            ),
          ),
        ),
        const BroadcastHomeCard(),
        const InstallCard(),
        const WidgetOfferCard(),
        const WebRemindersCard(),
        const MissedNoticesCard(),
        const TourAnchor(id: 'daily', child: _TodayLine()),
        Pressable(
          onTap: () => context.push('/rafiq?ask=${Uri.encodeComponent(context.l.sugToday)}'),
          semanticLabel: context.l.sugToday,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 7.u),
            decoration: BoxDecoration(
              color: surfaceOf(context),
              borderRadius: BorderRadius.circular(12.u),
              border: Border.all(color: isNight(context) ? AppColors.nightLine : context.tone.line),
            ),
            child: Row(
              children: [
                FeatureArt(Ic.sparkles, size: 12),
                SizedBox(width: 8.u),
                Expanded(child: Heading(context.l.sugToday, size: 10.5)),
                BarIcon(Ic.search, label: context.l.searchAll, onTap: () => context.push('/search')),
              ],
            ),
          ),
        ),
        if (excused != null)
          _Banner(
            icon: Ic.moon,
            title: context.l.excusedOn(toArabicDigits(now.difference(excused).inDays + 1)),
            sub: context.l.excusedBanner,
            onTap: () => context.push('/excused'),
          ),
        if (away)
          _Banner(
            icon: Ic.mapPin,
            title: context.l.travelTitle,
            sub: context.l.travelBanner,
            onTap: () => context.push('/travel'),
          ),
        if (qada != null && qada.totalLeft > 0)
          _Banner(
            icon: Ic.calendarCheck,
            title: context.l.qadaTitle,
            sub: context.l.qadaLeft(toArabicDigits(qada.totalLeft)),
            onTap: () => context.push('/qada'),
          ),
        Heading(context.l.homeAsk),
        Reveal(
          child: AppCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Muted(context.l.yourStep),
                      Heading(step.title, size: 12),
                      Muted(context.l.nMinutes(step.minutes)),
                    ],
                  ),
                ),
                SizedBox(
                  width: 60.u,
                  child: AppButton(
                    context.l.start,
                    onTap: () => step.route == '/mushaf' ? openWird(context, ref) : openRoute(context, step.route),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (intakeDue) Reveal(index: 1, child: _IntakeCard()),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Shortcut(
                  icon: Ic.bookOpen,
                  title: context.l.homeContinueQuran,
                  sub: position == null ? context.l.homeStartQuran : context.l.pageN(toArabicDigits(position['page']!)),
                  onTap: () => context.push('/mushaf'),
                ),
              ),
              SizedBox(width: 8.u),
              Expanded(
                child: _Shortcut(
                  icon: Ic.sprout,
                  title: context.l.myHabit,
                  sub: habit == null ? context.l.homeNoHabit : context.l.dayOf40(habitDay),
                  onTap: () => context.go('/habit'),
                ),
              ),
            ],
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: switch (DaypartMode.of(daypartOf(now))) {
                  // The tile follows the clock: sleep at night, a lighter mode by day.
                  final mode? => _SkyTile(
                    image: mode.image,
                    title: mode.title(context),
                    sub: mode.sub(context),
                    onTap: () => context.push('/mode/${mode.part}'),
                  ),
                  null => _SkyTile(
                    image: Sky.night,
                    title: context.l.sleepTitle,
                    sub: context.l.homeBeforeSleep,
                    onTap: () => context.push('/sleep'),
                  ),
                },
              ),
              SizedBox(width: 8.u),
              Expanded(
                child: _Shortcut(
                  icon: Ic.heartHandshake,
                  title: context.l.homeDua,
                  sub: context.l.homeDuaSub,
                  onTap: () => context.push('/duas'),
                ),
              ),
            ],
          ),
        ),
        const StoryInviteCard(),
        Pressable(
          onTap: () => context.push('/progress'),
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(4.u),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Ic.trendingUp, size: 12.u, color: context.tone.pine),
                  SizedBox(width: 4.u),
                  Heading(context.l.myProgress, size: 10.5),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String? _excusedMarked;

/// Keeps the prayer record filled while excused mode is on, once a day.
Future<void> _markExcusedToday(WidgetRef ref) async {
  final store = ref.read(storeProvider);
  final today = dateKey(store.now);
  if (_excusedMarked == today) return;
  _excusedMarked = today;
  await fillExcusedDays(store, store.now, store.now);
}

final _habitDayProvider = storeQuery<int>((store, _) async {
  final run = await store.activeHabit();
  return run == null ? 0 : (await store.habitProgress(run.id)).day;
});

final intakeDueProvider = storeQuery<bool>((store, _) async {
  final at = await store.setting('next_intake_at');
  final parsed = at == null ? null : DateTime.tryParse(at);
  return parsed != null && store.now.isAfter(parsed);
});

class _IntakeCard extends ConsumerWidget {
  Future<void> _later(WidgetRef ref) {
    final store = ref.read(storeProvider);
    return store.setSetting('next_intake_at', store.now.add(const Duration(hours: 48)).toIso8601String());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.listChecks, size: 13.u, color: context.tone.pine),
              SizedBox(width: 4.u),
              Expanded(child: Heading(context.l.intakeReady, size: 12)),
            ],
          ),
          SizedBox(height: 3.u),
          Muted(context.l.intakeWhy),
          SizedBox(height: 6.u),
          AppButton(context.l.intakeNow, onTap: () => context.push('/intake')),
          SizedBox(height: 4.u),
          AppButton(
            context.l.intakeOne,
            tone: ButtonTone.soft,
            onTap: () async {
              await _later(ref);
              if (context.mounted) await context.push('/intake?single=1');
            },
          ),
          AppButton(context.l.intakeLater, tone: ButtonTone.text, onTap: () => _later(ref)),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.title, required this.sub, required this.onTap});

  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Reveal(
    child: InfoCard(
      color: context.tone.sage,
      child: Pressable(
        onTap: onTap,
        child: Row(
          children: [
            FeatureArt(icon, size: 12),
            SizedBox(width: 8.u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Heading(title, size: 10.5), Muted(sub, size: 9.2)],
              ),
            ),
            Icon(Ic.chevronLeft, size: 12.u, color: context.tone.pine),
          ],
        ),
      ),
    ),
  );
}

/// The time-of-day tile: the sky outside, with what this hour is for.
class _SkyTile extends StatelessWidget {
  const _SkyTile({required this.image, required this.title, required this.sub, required this.onTap});

  final String image;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: title,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: 52.u),
      child: SkyBackdrop(
        image: image,
        child: Padding(
          padding: EdgeInsets.fromLTRB(9.u, 14.u, 9.u, 7.u),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(title, style: onSky(10.5, weight: FontWeight.w700)),
              ),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: onSky(8.8, alpha: 0.9)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.title, required this.sub, required this.onTap});

  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    child: Row(
      children: [
        FeatureArt(icon, size: 12),
        SizedBox(width: 6.u),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // One line each, so every tile in the grid keeps the same shape.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Heading(title, size: 10.5),
              ),
              Muted(sub, size: 9),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A number of this install's own, kept once made, so the day's message is
/// drawn from an order no one else shares.
final _readerSeedProvider = FutureProvider<int>((ref) async {
  final store = ref.read(storeProvider);
  final saved = int.tryParse(await store.setting('reader_seed') ?? '');
  if (saved != null) return saved;
  final seed = math.Random.secure().nextInt(1 << 30);
  await store.setSetting('reader_seed', '$seed');
  return seed;
});

/// The day's message: whole verses and sound hadiths chosen to start the day
/// settled and encouraged, each with what it is for (calm, prayer, work,
/// answered prayer, hope, trust, remembrance). Verses are always whole, so
/// none reads out of its context.
final _dailyMessagesProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await rootBundle.loadString('assets/content/daily_message.json');
  return (jsonDecode(raw) as List).cast<Json>();
});

/// One message a day, walking the whole pool in an order shuffled for this
/// reader, so two people rarely see the same message on the same day.
class _TodayLine extends ConsumerWidget {
  const _TodayLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(_dailyMessagesProvider).valueOrNull;
    final seed = ref.watch(_readerSeedProvider).valueOrNull;
    if (lines == null || lines.isEmpty || seed == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final order = [for (var i = 0; i < lines.length; i++) i]..shuffle(math.Random(seed));
    final line = lines[order[DateTime(now.year, now.month, now.day).difference(DateTime(2026)).inDays % lines.length]];
    // A verse, or a passage of verses kept together when one leans on the
    // verse before it: surah, first verse, last verse.
    final q = (line['q'] as List?)?.cast<int>();
    // Where only part of a verse is the message: the first and the end word.
    final words = (line['w'] as List?)?.cast<int?>();
    final from = words?[0] ?? 0;
    final until = words != null && words.length > 1 ? words[1] : null;
    final theme = switch (line['t']) {
      'calm' => context.l.dailyThemeCalm,
      'dua' => context.l.dailyThemeDua,
      'prayer' => context.l.dailyThemePrayer,
      'work' => context.l.dailyThemeWork,
      'hope' => context.l.dailyThemeHope,
      'trust' => context.l.dailyThemeTrust,
      'dhikr' => context.l.dailyThemeDhikr,
      'sabr' => context.l.dailyThemeSabr,
      'shukr' => context.l.dailyThemeShukr,
      _ => null,
    };
    final name = ref.watch(activeProfileProvider).valueOrNull?.name?.trim().split(' ').first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(name == null || name.isEmpty ? context.l.homeTodayLine : context.l.homeTodayLineFor(name)),
        if (theme != null) ...[
          Align(alignment: AlignmentDirectional.centerStart, child: Pill(theme, selected: true, size: 8.6)),
          SizedBox(height: 3.u),
        ],
        if (q == null)
          _ListenCard(
            tag: 'hadith:${line['h']}',
            onOpen: () {
              final h = ref.read(contentProvider).hadith[line['h']]!;
              context.push(
                Uri(path: '/explain/hadith', queryParameters: {'src': h.sources.first, 'text': h.text}).toString(),
              );
            },
            onShare: () {
              final h = ref.read(contentProvider).hadith[line['h']]!;
              shareStory(context, text: h.text, reference: h.sources.first, quran: false);
            },
            onStop: () async {},
            child: HadithCard(line['h']! as String, size: 11.5, boxed: false),
          )
        else
          _ListenCard(
            tag: '${q[0]}:${q[1]}',
            covers: (tag) {
              final parts = tag?.split(':');
              if (parts == null || parts.length != 2 || int.tryParse(parts[0]) != q[0]) return false;
              final ayah = int.tryParse(parts[1]) ?? 0;
              return ayah >= q[1] && ayah <= q[2];
            },
            onOpen: () => context.push('/explain/ayah?s=${q[0]}&a=${q[1]}'),
            onShare: () => shareStory(
              context,
              text: q[2] > q[1]
                  ? [
                      ref.read(contentProvider).quran.slice(q[0], q[1], from, null, mark: true),
                      ref.read(contentProvider).quran.range(q[0], q[1] + 1, q[2]),
                    ].join(' ')
                  : ref.read(contentProvider).quran.slice(q[0], q[1], from, until),
              reference: context.ayahLabel(q[0], q[1], q[2] > q[1] ? q[2] : null),
            ),
            onListen: () => ref.read(quranAudioProvider).playRange(context, q[0], q[1], q[2]),
            onStop: () => ref.read(audioServiceProvider).pause(),
            child: AyahCard(
              surah: q[0],
              ayah: q[1],
              to: q[2] > q[1] ? q[2] : null,
              from: from,
              until: until,
              size: 13,
              boxed: false,
            ),
          ),
      ],
    );
  }
}

/// Today's line as a card. A verse is heard in the reader's chosen reciter;
/// a hadith has no listen button, since no machine voice is ever used.
class _ListenCard extends ConsumerStatefulWidget {
  const _ListenCard({
    required this.tag,
    required this.onStop,
    required this.onShare,
    required this.onOpen,
    required this.child,
    this.onListen,
    this.covers,
  });

  /// For a passage, whether the verse now playing is one of its verses.
  final bool Function(String? tag)? covers;

  /// Matches the audio queue's tag for verses, so the card knows it is playing.
  final String tag;
  final Future<void> Function()? onListen;
  final Future<void> Function() onStop;
  final VoidCallback onShare;

  /// Opens the line's own page: its meaning, explanation and story.
  final VoidCallback onOpen;
  final Widget child;

  @override
  ConsumerState<_ListenCard> createState() => _ListenCardState();
}

class _ListenCardState extends ConsumerState<_ListenCard> {
  bool _speaking = false;

  Future<void> _toggle(bool playing) async {
    if (playing) {
      setState(() => _speaking = false);
      await widget.onStop();
      return;
    }
    setState(() => _speaking = true);
    try {
      await widget.onListen?.call();
    } on Object {
      if (mounted) showNote(context, context.l.networkError);
    }
    // A spoken hadith has no queue to report its end, so it reads as playing
    // only while the call that speaks it is running.
    if (mounted && widget.tag.startsWith('hadith:')) setState(() => _speaking = false);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AudioStatus>(
      stream: ref.watch(audioServiceProvider).status,
      builder: (context, snap) {
        final status = snap.data;
        final verse = !widget.tag.startsWith('hadith:');
        final playing = verse
            ? (status?.playing ?? false) && (widget.covers?.call(status?.tag) ?? status?.tag == widget.tag)
            : _speaking;
        final loading = verse && _speaking && !playing && (status?.loading ?? false);
        return AppCard(
          onTap: widget.onOpen,
          child: Column(
            children: [
              AnimatedSize(duration: Motion.medium, alignment: Alignment.topCenter, child: widget.child),
              SizedBox(height: 4.u),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.onListen != null) ...[
                    if (loading)
                      SizedBox(
                        width: 12.u,
                        height: 12.u,
                        child: CircularProgressIndicator(strokeWidth: 1.6, color: context.tone.pineText),
                      )
                    else
                      Pressable(
                        onTap: () => _toggle(playing),
                        semanticLabel: playing ? context.l.homeListenStop : context.l.homeListen,
                        child: Icon(playing ? Ic.pause : Ic.volume2, size: 13.u, color: context.tone.pineText),
                      ),
                    SizedBox(width: 4.u),
                    Pressable(
                      onTap: () => _toggle(playing),
                      child: Text(
                        playing ? context.l.homeListenStop : context.l.homeListen,
                        style: TextStyle(fontSize: 10.u, fontWeight: FontWeight.w600, color: context.tone.pineText),
                      ),
                    ),
                    SizedBox(width: 12.u),
                  ],
                  Pressable(
                    onTap: widget.onOpen,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Ic.lightbulb, size: 13.u, color: context.tone.pineText),
                        SizedBox(width: 3.u),
                        Text(
                          context.l.homeMeaning,
                          style: TextStyle(fontSize: 10.u, fontWeight: FontWeight.w600, color: context.tone.pineText),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 12.u),
                  Pressable(
                    onTap: widget.onShare,
                    semanticLabel: context.l.shareAsStory,
                    child: Padding(
                      padding: EdgeInsets.all(3.u),
                      child: Icon(Ic.share2, size: 13.u, color: context.tone.pineText),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

bool _tourChecked = false;

/// The first time home opens, and whenever the reader asks for it again,
/// Rafiq walks them through the app with the rest of the screen dimmed.
Future<void> maybeStartTour(BuildContext context, WidgetRef ref, {bool again = false}) async {
  if (AppTour.running) return;
  final store = ref.read(storeProvider);
  if (!again) {
    if (_tourChecked) return;
    _tourChecked = true;
    if (await store.flag('tour_done')) return;
  }
  // Let the page settle so every place the tour points at has its size.
  await Future<void>.delayed(const Duration(milliseconds: 700));
  if (!context.mounted) return;
  final l = context.l;
  final router = GoRouter.of(context);
  // The tour walks into Rafiq to show how he is used, then comes back home
  // for the tabs.
  var inRafiq = false;
  Future<void> openRafiq() async {
    if (inRafiq) return;
    inRafiq = true;
    unawaited(router.push('/rafiq'));
  }

  Future<void> leaveRafiq() async {
    if (!inRafiq) return;
    inRafiq = false;
    if (router.canPop()) router.pop();
  }

  AppTour.start(
    context,
    steps: [
      TourStep(l.tourHello),
      TourStep(l.tourPrayer, anchor: 'prayer'),
      TourStep(l.tourDaily, anchor: 'daily'),
      TourStep(l.tourBell, anchor: 'bell'),
      TourStep(l.tourRafiq, anchor: 'rafiq'),
      TourStep(l.tourRafiqModes, anchor: 'rafiqModes', before: openRafiq),
      TourStep(l.tourRafiqInput, anchor: 'rafiqInput', before: openRafiq),
      TourStep(l.tourRafiqChips, anchor: 'rafiqChips'),
      TourStep(l.tourRafiqModesButton, anchor: 'rafiqModesButton'),
      TourStep(l.tourRafiqAbout, anchor: 'rafiqAbout'),
      TourStep(l.tourQuran, anchor: 'tab1', before: leaveRafiq),
      TourStep(l.tourHabit, anchor: 'tab2'),
      TourStep(l.tourWorship, anchor: 'tab3'),
      TourStep(l.tourMore, anchor: 'tab4'),
      TourStep(l.tourEnd),
    ],
    next: l.tourNext,
    last: l.tourLast,
    stop: l.tourStop,
    onEnd: () => unawaited(store.setFlag('tour_done', true)),
  );
}
