import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/declination.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/nearby_mosques.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/flow/flow_screen.dart';
import 'package:rakatain/features/prayer/permissions_screen.dart';
import 'package:rakatain/features/quran/quran_common.dart';

class WorshipLink {
  const WorshipLink(this.icon, this.title, this.onTap);
  final IconData icon;
  final String title;
  final void Function(BuildContext context, WidgetRef ref) onTap;
}

/// Screen 22 is the root of the worship tab: today's times, then everything else
/// the tab holds.
class WorshipScreen extends ConsumerWidget {
  const WorshipScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(minuteProvider).valueOrNull ?? DateTime.now();
    final schedule = ref.watch(scheduleProvider);
    final place = ref.watch(placeProvider).valueOrNull;
    final day = schedule.day(now);
    final next = schedule.next(now);
    final rows = [
      (context.l.prayerFajr, day.fajr, Prayer.fajr),
      (context.l.sunrise, day.sunrise, null),
      (context.l.prayerDhuhr, day.dhuhr, Prayer.dhuhr),
      (context.l.prayerAsr, day.asr, Prayer.asr),
      (context.l.prayerMaghrib, day.maghrib, Prayer.maghrib),
      (context.l.prayerIsha, day.isha, Prayer.isha),
    ];
    void go(String route) => context.push(route);
    final links = [
      (Ic.calendarCheck, context.l.prayerLogTitle, () => context.openWithIntro(ref, 'prayer', '/prayer/log')),
      (Ic.alarmClock, context.l.alarmTitle, () => go('/alarm/setup')),
      (Ic.bookMarked, context.l.adhkarTitle, () => context.openWithIntro(ref, 'adhkar', '/adhkar')),
      (Ic.circleDot, context.l.tasbihTitle, () => go('/tasbih')),
      (Ic.heartHandshake, context.l.duaTitle, () => go('/duas')),
      (Ic.feather, context.l.myDuasTitle, () => go('/my-duas')),
      (Ic.moonStar, context.l.qiyamWhy, () => go('/qiyam')),
      (Ic.gem, context.l.nawafilTitle, () => go('/nawafil')),
      (Ic.calendarDays, context.l.fastingTitle, () => go('/fasting')),
      (Ic.sunMedium, context.l.understandTitle, () => go('/prayer/understand')),
      (Ic.mapPinned, context.l.whereTitle, () => go('/prayer/where')),
      (Ic.hourglass, context.l.barakahTitle, () => go('/barakah')),
      (Ic.bookHeart, context.l.repentTitle, () => context.openWithIntro(ref, 'repent', '/repentance')),
      (Ic.moon, context.l.nightReviewTitle, () => go('/night-review')),
    ];
    return AppScreen(
      back: false,
      title: context.l.prayerTitle,
      children: [
        Center(
          child: Pressable(
            onTap: () => pickCity(context, ref),
            child: Pill(
              context.l.placeMethod(
                place?.city ?? context.l.yourLocation,
                methodName(context, place?.method ?? CalcMethod.egyptian),
              ),
              icon: Ic.mapPin,
            ),
          ),
        ),
        ArchCard(
          child: Column(
            children: [
              Text(
                prayerName(context, next.prayer),
                style: TextStyle(fontSize: 18.u, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              Text(
                context.l.inDuration(durationText(context, next.at.difference(now))),
                style: TextStyle(fontSize: 10.u, color: const Color(0xCCFFFFFF)),
              ),
            ],
          ),
        ),
        AppCard(
          child: Column(
            children: [
              for (final (label, time, prayer) in rows)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 3.u),
                  child: Row(
                    children: [
                      Icon(
                        prayer == next.prayer ? Ic.circleDot : Ic.circle,
                        size: 9.u,
                        color: prayer == next.prayer ? context.tone.pine : context.tone.outline,
                      ),
                      SizedBox(width: 7.u),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 11.u,
                            fontWeight: prayer == next.prayer ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                      Text(
                        clock(time),
                        style: TextStyle(
                          fontSize: 11.u,
                          fontWeight: prayer == next.prayer ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        AppButton(context.l.qiblaOpen, icon: Ic.compass, tone: ButtonTone.soft, onTap: () => context.push('/qibla')),
        SizedBox(height: 2.u),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 3.1,
          mainAxisSpacing: 5.u,
          crossAxisSpacing: 5.u,
          children: [
            for (final (icon, title, onTap) in links)
              AppCard(
                onTap: onTap,
                padding: EdgeInsets.symmetric(horizontal: 7.u),
                child: Row(
                  children: [
                    FeatureArt(icon, size: 12),
                    SizedBox(width: 5.u),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 9.6.u,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: context.tone.pine,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String methodName(BuildContext context, CalcMethod method) => switch (method) {
  CalcMethod.egyptian => context.l.methodEgyptian,
  CalcMethod.ummAlQura => context.l.methodUmmAlQura,
  CalcMethod.muslimWorldLeague => context.l.methodMwl,
  CalcMethod.karachi => context.l.methodKarachi,
  CalcMethod.northAmerica => context.l.methodIsna,
  CalcMethod.dubai => context.l.methodDubai,
  CalcMethod.kuwait => context.l.methodKuwait,
  CalcMethod.qatar => context.l.methodQatar,
};

/// The bearing is computed on the device; if the sensor
/// reports low accuracy we say so instead of pointing confidently the wrong way.
class QiblaScreen extends ConsumerStatefulWidget {
  const QiblaScreen({super.key});

  @override
  ConsumerState<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends ConsumerState<QiblaScreen> {
  bool _askedCompass = false;
  late final Stream<CompassReading>? _readings = ref.read(locationServiceProvider).compass();

  /// The heading the dial shows, unwrapped so that crossing north turns the
  /// dial a few degrees instead of spinning it all the way round.
  double? _dial;

  double _follow(double heading) {
    final last = _dial;
    if (last == null) return _dial = heading;
    final step = ((heading - last + 540) % 360) - 180;
    // Small steps are sensor noise; easing them keeps the needle steady.
    return _dial = last + (step.abs() < 3 ? step * 0.3 : step);
  }

  Future<void> _allowCompass() async {
    final allowed = await ref.read(locationServiceProvider).allowCompass();
    if (!mounted) return;
    setState(() => _askedCompass = true);
    if (!allowed) showNote(context, context.l.compassDenied);
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(locationServiceProvider);
    final schedule = ref.watch(scheduleProvider);
    final place = ref.watch(placeProvider).valueOrNull;
    final bearing = schedule.qiblaBearing();
    // Phone compasses point to magnetic north; the qibla bearing is from true
    // north, so every reading is turned by the local magnetic declination.
    final declination = magneticDeclination(schedule.location.latitude, schedule.location.longitude, DateTime.now());
    return AppScreen(
      title: context.l.qiblaTitle,
      trailing: BarIcon(
        Ic.slidersHorizontal,
        label: context.l.qiblaCalibrate,
        onTap: () => context.push('/qibla/calibrate'),
      ),
      children: [
        Center(child: Pill(context.l.qiblaOffline(place?.city ?? context.l.yourLocation), icon: Ic.mapPin)),
        StreamBuilder<CompassReading>(
          stream: _readings,
          builder: (context, snapshot) {
            final reading = snapshot.data;
            final heading = reading == null ? null : (reading.heading + declination + 360) % 360;
            final dial = heading == null ? null : _follow(heading);
            final weak = reading?.accuracy != null && reading!.accuracy! > 25;
            final delta = heading == null ? null : ((bearing - heading + 540) % 360) - 180;
            final aligned = delta != null && delta.abs() <= 4 && !weak;
            return Column(
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Padding(
                    padding: EdgeInsets.all(8.u),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: dial ?? 0),
                      duration: const Duration(milliseconds: 240),
                      builder: (context, value, _) => CustomPaint(
                        painter: _CompassPainter(
                          tone: context.tone,
                          rotation: -value,
                          bearing: bearing,
                          north: context.l.dirN,
                          east: context.l.dirE,
                          south: context.l.dirS,
                          west: context.l.dirW,
                        ),
                      ),
                    ),
                  ),
                ),
                if (heading != null) ...[
                  Text(
                    '${toArabicDigits(heading.round() % 360)}°',
                    style: TextStyle(fontSize: 26.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                  ),
                  Muted(context.l.qiblaHeadingNow, center: true),
                  SizedBox(height: 4.u),
                  Muted(context.l.qiblaBearingIs(toArabicDigits(bearing.round())), center: true),
                ] else ...[
                  Text(
                    '${toArabicDigits(bearing.round())}°',
                    style: TextStyle(fontSize: 22.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                  ),
                  Muted(context.l.qiblaFromNorth, center: true),
                ],
                SizedBox(height: 5.u),
                if (heading == null && location.compassNeedsPermission && !_askedCompass)
                  AppButton(context.l.compassAllow, icon: Ic.compass, onTap: _allowCompass)
                else if (heading == null)
                  Pill(context.l.qiblaNoSensor, icon: Ic.info)
                else if (weak)
                  Pressable(
                    onTap: () => context.push('/qibla/calibrate'),
                    child: Pill(context.l.qiblaWeak, icon: Ic.triangleAlert),
                  )
                else
                  Pill(
                    aligned
                        ? context.l.qiblaAligned
                        : delta! > 0
                        ? context.l.qiblaTurnRight(toArabicDigits(delta.abs().round()))
                        : context.l.qiblaTurnLeft(toArabicDigits(delta.abs().round())),
                    icon: aligned ? Ic.check : Ic.rotateCw,
                    selected: aligned,
                  ),
              ],
            );
          },
        ),
        const AyahCard(surah: 2, ayah: 144, from: 9, until: 14, size: 12),
      ],
    );
  }
}

class _CompassPainter extends CustomPainter {
  _CompassPainter({
    required this.tone,
    required this.rotation,
    required this.bearing,
    required this.north,
    required this.east,
    required this.south,
    required this.west,
  });

  final Tone tone;
  final double rotation;
  final double bearing;
  final String north, east, south, west;

  double _rad(double deg) => deg * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = tone.surface);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = tone.line,
    );
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(_rad(rotation));
    final tick = Paint()..strokeCap = StrokeCap.round;
    for (var d = 0; d < 360; d += 15) {
      final major = d % 90 == 0;
      tick
        ..color = major ? tone.ink : tone.line
        ..strokeWidth = major ? 2.4 : 1.2;
      canvas.save();
      canvas.rotate(_rad(d.toDouble()));
      canvas.drawLine(Offset(0, -r + 5), Offset(0, -r + (major ? 18 : 11)), tick);
      canvas.restore();
    }
    final labels = {0.0: north, 90.0: east, 180.0: south, 270.0: west};
    labels.forEach((deg, text) {
      final a = _rad(deg - 90);
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontFamily: AppFonts.sans, color: tone.muted, fontSize: r * 0.11),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      painter.paint(
        canvas,
        Offset(math.cos(a) * (r - 32) - painter.width / 2, math.sin(a) * (r - 32) - painter.height / 2),
      );
    });
    canvas.save();
    canvas.rotate(_rad(bearing));
    final needle = Path()
      ..moveTo(0, -r * 0.62)
      ..lineTo(r * 0.07, 0)
      ..lineTo(-r * 0.07, 0)
      ..close();
    canvas.drawPath(needle, Paint()..color = tone.pine);
    final tail = Path()
      ..moveTo(0, r * 0.24)
      ..lineTo(r * 0.07, 0)
      ..lineTo(-r * 0.07, 0)
      ..close();
    canvas.drawPath(tail, Paint()..color = tone.sand);
    final kaaba = Rect.fromCenter(center: Offset(0, -r * 0.74), width: r * 0.17, height: r * 0.17);
    canvas.drawRect(kaaba, Paint()..color = tone.ink);
    canvas.drawRect(
      Rect.fromLTWH(kaaba.left, kaaba.top + kaaba.height * 0.26, kaaba.width, kaaba.height * 0.13),
      Paint()..color = tone.amberLight,
    );
    canvas.restore();
    canvas.restore();
    canvas.drawCircle(c, r * 0.05, Paint()..color = tone.amber);
  }

  @override
  bool shouldRepaint(_CompassPainter old) => old.rotation != rotation || old.bearing != bearing || old.tone != tone;
}

class CalibrateScreen extends ConsumerStatefulWidget {
  const CalibrateScreen({super.key});

  @override
  ConsumerState<CalibrateScreen> createState() => _CalibrateScreenState();
}

class _CalibrateScreenState extends ConsumerState<CalibrateScreen> with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.qiblaCalibrate,
      children: [
        SizedBox(
          height: 90.u,
          child: AnimatedBuilder(
            animation: _spin,
            builder: (context, _) {
              final t = _spin.value * 2 * math.pi;
              return Transform.translate(
                offset: Offset(math.sin(t) * 42.u, math.sin(2 * t) * 16.u),
                child: Icon(Ic.smartphone, size: 30.u, color: context.tone.pine),
              );
            },
          ),
        ),
        Heading(context.l.calibrateStep, size: 13, center: true),
        Muted(context.l.calibrateBody, size: 10, center: true),
        StreamBuilder<CompassReading>(
          stream: ref.watch(locationServiceProvider).compass(),
          builder: (context, snap) {
            final accuracy = snap.data?.accuracy;
            final quality = accuracy == null ? 0.2 : (1 - accuracy / 45).clamp(0.05, 1.0);
            return AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Muted(context.l.compassAccuracy)),
                      SizedBox(width: 6.u),
                      Heading(quality > 0.6 ? context.l.accuracyGood : context.l.accuracyWeak, size: 10),
                    ],
                  ),
                  SizedBox(height: 4.u),
                  ProgressBar(quality),
                ],
              ),
            );
          },
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.calibrateStillOff), Muted(context.l.calibrateHonest)],
          ),
        ),
      ],
    );
  }
}

/// Screen 23.
class PrayerLogScreen extends ConsumerStatefulWidget {
  const PrayerLogScreen({super.key});

  @override
  ConsumerState<PrayerLogScreen> createState() => _PrayerLogScreenState();
}

final _logsProvider = FutureProvider.family<Map<String, PrayerState>, int>((ref, days) {
  ref.watch(revisionProvider);
  final store = ref.read(storeProvider);
  return store.prayerLogs(store.now.subtract(Duration(days: days - 1)), store.now);
});

class _PrayerLogScreenState extends ConsumerState<PrayerLogScreen> {
  int _range = 0;

  Future<void> _cycle(DateTime date, int prayer, PrayerState? current) async {
    final store = ref.read(storeProvider);
    final profile = await store.activeProfile();
    if (profile == null) return;
    switch (current) {
      case null:
        await store.logPrayer(profile.id, date, prayer, PrayerState.onTime);
        await ref.read(remindersProvider).prayerLogged(date, prayer);
      case PrayerState.onTime:
        await store.logPrayer(profile.id, date, prayer, PrayerState.late);
      default:
        await store.clearPrayer(profile.id, date, prayer);
    }
  }

  Future<void> _logCurrent() async {
    final store = ref.read(storeProvider);
    final profile = await store.activeProfile();
    if (profile == null) return;
    final schedule = ref.read(scheduleProvider);
    final now = store.now;
    final day = schedule.day(now);
    final current = Prayer.values.lastWhere((p) => !day.timeOf(p).isAfter(now), orElse: () => Prayer.isha);
    final fajr = schedule.day(now.add(const Duration(days: 1))).fajr;
    final state = now.isBefore(day.endOf(current, fajr)) ? PrayerState.onTime : PrayerState.late;
    await store.logPrayer(profile.id, now, current.index, state);
    await ref.read(remindersProvider).prayerLogged(now, current.index);
    if (!mounted) return;
    showNote(
      context,
      state == PrayerState.onTime
          ? context.l.prayerSavedOnTime(prayerName(context, current))
          : context.l.prayerSavedLate(prayerName(context, current)),
    );
    if (current == Prayer.fajr && (await store.fajrCount()) % 3 == 0 && mounted) context.push('/prayer/next-step');
  }

  /// Marks only the prayers of today that have nothing recorded, so an excuse
  /// never erases a prayer already logged as prayed.
  Future<void> _excuseDay() async {
    final store = ref.read(storeProvider);
    final profile = await store.activeProfile();
    if (profile == null) return;
    final today = await store.prayerLogs(store.now, store.now);
    var marked = 0;
    for (final p in Prayer.values) {
      if (today.containsKey('${dateKey(store.now)}:${p.index}')) continue;
      await store.logPrayer(profile.id, store.now, p.index, PrayerState.excused);
      await ref.read(remindersProvider).prayerLogged(store.now, p.index);
      marked++;
    }
    if (mounted) showNote(context, marked == 0 ? context.l.excuseNothingLeft : context.l.excuseSaved);
  }

  @override
  Widget build(BuildContext context) {
    final days = _range == 0 ? 7 : 30;
    final logs = ref.watch(_logsProvider(days)).valueOrNull ?? const <String, PrayerState>{};
    final now = DateTime.now();
    final dates = [for (var i = days - 1; i >= 0; i--) now.subtract(Duration(days: i))];
    final schedule = ref.watch(scheduleProvider);
    final day = schedule.day(now);
    final current = Prayer.values.lastWhere((p) => !day.timeOf(p).isAfter(now), orElse: () => Prayer.isha);
    var hardest = Prayer.fajr;
    var hardestDone = days + 1;
    for (final p in Prayer.values) {
      final done = logs.entries.where((e) => e.key.endsWith(':${p.index}') && e.value == PrayerState.onTime).length;
      if (done < hardestDone) {
        hardestDone = done;
        hardest = p;
      }
    }
    return AppScreen(
      title: context.l.prayerLogTitle,
      footer: Row(
        children: [
          Expanded(flex: 2, child: AppButton(context.l.prayedNamed(prayerName(context, current)), onTap: _logCurrent)),
          SizedBox(width: 5.u),
          Expanded(
            child: AppButton(
              context.l.excuseDay,
              tone: ButtonTone.outline,
              onTap: () async {
                final profile = await ref.read(storeProvider).activeProfile();
                if (profile?.gender == 'm') {
                  await _excuseDay();
                } else if (mounted) {
                  this.context.push('/excused');
                }
              },
            ),
          ),
        ],
      ),
      children: [
        Segmented(
          items: [context.l.rangeWeek, context.l.rangeMonth],
          selected: _range,
          onChanged: (v) => setState(() => _range = v),
        ),
        AppCard(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(width: 30.u),
                    for (final d in dates)
                      SizedBox(
                        width: 20.u,
                        child: Text(
                          _range == 0 ? weekdayName(context, d).replaceAll(RegExp('^\u0627\u0644'), '') : '${d.day}',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: 7.2.u,
                            color: dateKey(d) == dateKey(DateTime.now()) ? context.tone.pine : context.tone.muted,
                            fontWeight: dateKey(d) == dateKey(DateTime.now()) ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 3.u),
                for (final p in Prayer.values)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 2.u),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 30.u,
                          child: Text(prayerName(context, p), style: TextStyle(fontSize: 9.u)),
                        ),
                        for (final d in dates)
                          SizedBox(
                            width: 20.u,
                            child: Center(
                              child: _Cell(
                                state: logs['${dateKey(d)}:${p.index}'],
                                future: dateKey(d).compareTo(dateKey(DateTime.now())) > 0,
                                onTap: () => _cycle(d, p.index, logs['${dateKey(d)}:${p.index}']),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 8.u,
          runSpacing: 8.u,
          children: [
            _Legend(state: PrayerState.onTime, label: context.l.legendOnTime),
            _Legend(state: PrayerState.late, label: context.l.legendLate),
            _Legend(state: PrayerState.excused, label: context.l.legendExcused),
            _Legend(state: null, label: context.l.legendNone),
          ],
        ),
        if (logs.length >= 5)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.weNoticed),
                Muted(context.l.hardestNote(prayerName(context, hardest))),
                SizedBox(height: 4.u),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        context.l.tryIt,
                        tone: ButtonTone.soft,
                        onTap: () => context.push(hardest == Prayer.fajr ? '/alarm/setup' : '/settings/notifications'),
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

class _Cell extends StatelessWidget {
  const _Cell({required this.state, required this.onTap, this.future = false});

  final PrayerState? state;
  final VoidCallback onTap;

  /// A prayer whose day has not come: drawn faint and not tappable.
  final bool future;

  @override
  Widget build(BuildContext context) {
    final tone = context.tone;
    final (Color fill, Color? border, IconData? icon) = switch (state) {
      PrayerState.onTime => (tone.pine, null, Ic.check),
      PrayerState.late => (tone.amber, null, Ic.clock),
      PrayerState.excused => (tone.sand, null, Ic.moon),
      null => (const Color(0x00000000), future ? tone.line.withValues(alpha: 0.5) : tone.line, null),
    };
    return Pressable(
      onTap: future ? null : onTap,
      child: AnimatedContainer(
        duration: Motion.fast,
        width: 15.u,
        height: 15.u,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: fill,
          border: border == null ? null : Border.all(color: border, width: 1.6),
        ),
        child: icon == null ? null : Icon(icon, size: 9.u, color: const Color(0xFFFFFFFF)),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.state, required this.label});
  final PrayerState? state;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IgnorePointer(
        child: Transform.scale(
          scale: 0.8,
          child: _Cell(state: state, onTap: () {}),
        ),
      ),
      SizedBox(width: 3.u),
      Flexible(child: Muted(label)),
    ],
  );
}

final _progressProvider = FutureProvider.family<ProgressSummary, int>((ref, days) {
  ref.watch(revisionProvider);
  return ref.read(storeProvider).progress(days);
});

/// Every figure is an aggregate of what was actually logged.
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  int _range = 1;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(_progressProvider(const [7, 30, 365][_range])).valueOrNull;
    final stats = [
      (p?.fajr ?? 0, context.l.statFajr),
      (p?.onTime ?? 0, context.l.statOnTime),
      (p?.pages ?? 0, context.l.statPages),
      (p?.ayahs ?? 0, context.l.statAyahs),
      (p?.duas ?? 0, context.l.statDuas),
      (p?.qiyam ?? 0, context.l.statQiyam),
      (p?.opens ?? 0, context.l.statOpens),
    ];
    final weekly = p?.weekly ?? const [0, 0, 0, 0];
    final top = math.max(1, weekly.reduce(math.max));
    final fajr = p?.fajr ?? 0;
    return AppScreen(
      title: context.l.myProgress,
      trailing: BarIcon(Ic.listChecks, label: context.l.achievements, onTap: () => context.push('/achievements')),
      children: [
        Segmented(
          items: [context.l.rangeWeek, context.l.rangeMonth, context.l.rangeYear],
          selected: _range,
          onChanged: (v) => setState(() => _range = v),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.chartTitle),
              SizedBox(height: 6.u),
              for (var i = 3; i >= 0; i--)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 2.u),
                  child: Row(
                    children: [
                      SizedBox(width: 42.u, child: Muted(context.l.weekN(4 - i), size: 8.6)),
                      Expanded(child: ProgressBar(weekly[3 - i] / top, height: 7)),
                      SizedBox(
                        width: 18.u,
                        child: Text(
                          '${weekly[3 - i]}',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: 9.u),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        TileGrid(
          columns: 3,
          children: [
            for (final (value, label) in stats)
              AppCard(
                padding: EdgeInsets.symmetric(horizontal: 5.u, vertical: 9.u),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedValue(
                      value: value.toDouble(),
                      builder: (context, v) => Text(
                        '${v.round()}',
                        style: TextStyle(fontSize: 16.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                      ),
                    ),
                    Muted(label, size: 8.4, center: true),
                  ],
                ),
              ),
          ],
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.fajrStage(1 + fajr ~/ 15)),
              Muted(context.l.fajrStageBody(fajr % 15, 15)),
              SizedBox(height: 4.u),
              ProgressBar((fajr % 15) / 15),
            ],
          ),
        ),
      ],
    );
  }
}

/// Proposes one next step after three kept fajrs. Never automatic.
class NextStepScreen extends ConsumerWidget {
  const NextStepScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(activeProfileProvider).valueOrNull?.name;
    final count = ref.watch(_fajrCountProvider).valueOrNull ?? 3;
    return AppScreen(
      showBar: false,
      rafiq: false,
      scroll: false,
      children: [
        const Spacer(),
        Center(child: FeatureArt(Ic.sunrise, size: 34, breathe: true)),
        SizedBox(height: 8.u),
        Reveal(child: Heading(context.l.fajrTimes(count), size: 16, center: true)),
        Reveal(
          index: 1,
          child: Muted(name == null ? context.l.notChance : context.l.notChanceNamed(name), size: 11, center: true),
        ),
        SizedBox(height: 12.u),
        Reveal(
          index: 2,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.nextStepLabel),
                Muted(context.l.nextStepSunnah, size: 10),
                SizedBox(height: 4.u),
                const HadithCard('fajr', boxed: false),
              ],
            ),
          ),
        ),
        const Spacer(),
        AppButton(
          context.l.agree,
          onTap: () async {
            await ref.read(storeProvider).setSetting('plan_sunnah_fajr', '1');
            if (context.mounted) context.go('/progress');
          },
        ),
        AppButton(context.l.stayForNow, tone: ButtonTone.text, onTap: () => context.go('/progress')),
        SizedBox(height: 8.u),
      ],
    );
  }
}

final _fajrCountProvider = storeQuery((s, _) => s.fajrCount());

final _todayEventsProvider = storeQuery((s, _) => s.eventsOn(s.now));
final _learnedProvider = storeQuery((s, _) => s.hifzItems());

class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  String _describe(BuildContext context, WidgetRef ref, Map<String, Object?> e) {
    final quran = ref.read(contentProvider).quran;
    final raw = e['ref'] as String?;
    final parts = raw?.split(':');
    final ayah = parts != null && parts.length == 2 && int.tryParse(parts[0]) != null
        ? '${quran.surah(int.parse(parts[0])).name} ${parts[1]}'
        : (raw ?? '');
    final amount = e['amount']! as int;
    return switch (e['kind']) {
      'ayah_learned' => context.l.evtLearned(ayah),
      'ayah_listen' => context.l.evtListened(ayah),
      'ayah_repeat' => context.l.evtRepeated(ayah, amount),
      'ayah_tafsir' => context.l.evtTafsir(ayah),
      'page_read' => context.l.evtPages(amount),
      'dua_read' => context.l.evtDua,
      'dhikr' => context.l.evtDhikr(raw ?? ''),
      'tasbih' => context.l.evtTasbih(amount),
      'quiz' => context.l.evtQuiz,
      'fajr_awake' => context.l.evtAwake,
      _ => context.l.evtOther,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = (ref.watch(_todayEventsProvider).valueOrNull ?? const [])
        .where((e) => e['kind'] != 'app_open')
        .toList();
    final learned = ref.watch(_learnedProvider).valueOrNull ?? const <HifzItem>[];
    final quran = ref.watch(contentProvider).quran;
    final bySurah = <int, int>{};
    for (final item in learned) {
      bySurah[item.surah] = (bySurah[item.surah] ?? 0) + 1;
    }
    return AppScreen(
      title: context.l.achievements,
      children: [
        SectionLabel(context.l.todayLabel),
        if (events.isEmpty)
          EmptyNote(context.l.achievementsEmpty)
        else
          AppCard(
            child: Column(
              children: [
                for (final e in events.take(12))
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 3.u),
                    child: Row(
                      children: [
                        Expanded(child: Body(_describe(context, ref, e), size: 10)),
                        Muted(clock(DateTime.fromMillisecondsSinceEpoch(e['at']! as int))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        SectionLabel(context.l.surahsMemorized),
        if (bySurah.isEmpty)
          EmptyNote(context.l.memorizedEmpty, icon: Ic.bookOpen)
        else
          Wrap(
            spacing: 5.u,
            runSpacing: 5.u,
            children: [
              for (final e in bySurah.entries)
                Pill(
                  e.value >= quran.surah(e.key).count
                      ? quran.surah(e.key).name
                      : context.l.partOfSurah(quran.surah(e.key).name, e.value, quran.surah(e.key).count),
                  selected: e.value >= quran.surah(e.key).count,
                  icon: e.value >= quran.surah(e.key).count ? Ic.check : null,
                ),
            ],
          ),
      ],
    );
  }
}

class NawafilScreen extends ConsumerWidget {
  const NawafilScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(contentProvider).nawafil;
    return AppScreen(
      title: context.l.nawafilTitle,
      children: [
        Muted(context.l.nawafilIntro, size: 10),
        for (var i = 0; i < list.length; i++)
          Reveal(
            index: i,
            child: AppCard(
              onTap: () => context.push('/nawafil/${list[i]['key']}'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Heading(list[i]['title'] as String),
                        Muted(context.l.whyLine(list[i]['why'] as String)),
                      ],
                    ),
                  ),
                  Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class NafilaScreen extends ConsumerWidget {
  const NafilaScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(contentProvider).nawafil.firstWhere((e) => e['key'] == id);
    final until = n['until'] as String;
    return AppScreen(
      title: n['title'] as String,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              context.l.make40,
              onTap: () async {
                final store = ref.read(storeProvider);
                if (await store.activeHabit() != null) {
                  if (context.mounted) showNote(context, context.l.oneHabitOnly);
                  return;
                }
                await store.startHabit(
                  title: n['title'] as String,
                  smallVersion: n['small'] as String,
                  reminderMinutes: 9 * 60,
                );
                if (context.mounted) context.go('/habit');
              },
            ),
          ),
        ],
      ),
      children: [
        Row(
          children: [
            Expanded(child: _Fact(context.l.factWhen, n['when'] as String)),
            if (until.isNotEmpty) ...[SizedBox(width: 5.u), Expanded(child: _Fact(context.l.factUntil, until))],
            SizedBox(width: 5.u),
            Expanded(child: _Fact(context.l.factAmount, n['amount'] as String)),
          ],
        ),
        Heading(context.l.whyPray),
        Body(n['reason'] as String),
        HadithCard(n['hadith'] as String),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.startSmall), Muted(n['small'] as String, size: 10)],
          ),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => InfoCard(
    child: Column(
      children: [
        Muted(label, center: true),
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 9.8.u, fontWeight: FontWeight.w600, color: context.tone.pineText),
        ),
      ],
    ),
  );
}

class FastingScreen extends ConsumerWidget {
  const FastingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedule = ref.watch(scheduleProvider);
    final now = DateTime.now();
    final tomorrow = now.add(const Duration(days: 1));
    final isSunnah = tomorrow.weekday == DateTime.monday || tomorrow.weekday == DateTime.thursday;
    final day = schedule.day(tomorrow);
    final planned = ref.watch(_fastPlanProvider).valueOrNull == dateKey(tomorrow);
    return AppScreen(
      title: context.l.fastingTitle,
      footer: planned
          ? AppButton(
              context.l.fastCancel,
              tone: ButtonTone.outline,
              onTap: () => ref.read(storeProvider).setSetting('fast_plan', null),
            )
          : AppButton(
              context.l.fastTomorrow,
              onTap: () async {
                final store = ref.read(storeProvider);
                final l = context.l;
                await store.setSetting('fast_plan', dateKey(tomorrow));
                await ref
                    .read(alarmServiceProvider)
                    .schedule(
                      AlarmRequest(
                        id: 2200,
                        at: day.fajr.subtract(const Duration(minutes: 45)),
                        title: l.noticeSuhoorTitle,
                        body: l.noticeSuhoorBody,
                      ),
                    );
              },
            ),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(
                isSunnah
                    ? context.l.tomorrowDay(weekdayName(context, tomorrow))
                    : context.l.tomorrowPlain(weekdayName(context, tomorrow)),
              ),
              Muted(
                context.l.suhoorIftar(clock(day.fajr.subtract(const Duration(minutes: 45))), clock(day.maghrib)),
                size: 10,
              ),
              if (planned) ...[SizedBox(height: 4.u), Pill(context.l.fastPlanned, selected: true, icon: Ic.check)],
            ],
          ),
        ),
        Heading(context.l.whyMonThu),
        const HadithCard('monthu'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.whiteDays), Muted(context.l.whiteDaysBody)],
          ),
        ),
        AppCard(
          onTap: () => context.push('/seasons'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.arafaEtc), Muted(context.l.arafaEtcBody)],
          ),
        ),
      ],
    );
  }
}

final _fastPlanProvider = storeQuery((s, _) => s.setting('fast_plan'));

/// Understanding the prayer verse by verse. Al-Fatiha is read from
/// the mushaf and explained with the tafsir text unchanged.
class UnderstandPrayerScreen extends ConsumerStatefulWidget {
  const UnderstandPrayerScreen({super.key});

  @override
  ConsumerState<UnderstandPrayerScreen> createState() => _UnderstandPrayerScreenState();
}

final _understandProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/understand.json');
  return ((jsonDecode(raw) as Map<String, dynamic>)['sections'] as List).cast<Json>();
});

class _UnderstandPrayerScreenState extends ConsumerState<UnderstandPrayerScreen> {
  int _tab = 0;
  int _ayah = 1;
  Map<int, String>? _tafsir;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppContent.loadTafsir(DefaultAssetBundle.of(context), 1).then((t) {
      if (mounted) setState(() => _tafsir = t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final sections = ref.watch(_understandProvider).valueOrNull;
    if (sections == null) return AppScreen(title: l.understandTitle, children: const [VerseLoader()]);
    final fatiha = _tab == sections.length;
    return AppScreen(
      title: l.understandTitle,
      footer: fatiha
          ? AppButton(
              _ayah < 7 ? l.nextAyah : l.finish,
              onTap: () {
                if (_ayah < 7) {
                  setState(() => _ayah++);
                } else {
                  context.pop();
                }
              },
            )
          : null,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, s) in sections.indexed) ...[
                Pill(s['title'] as String, selected: _tab == i, onTap: () => setState(() => _tab = i)),
                SizedBox(width: 5.u),
              ],
              Pill(l.fatihaByAyah, selected: fatiha, onTap: () => setState(() => _tab = sections.length)),
            ],
          ),
        ),
        if (fatiha) ..._fatiha(context) else ..._section(context, sections[_tab], sections.length),
      ],
    );
  }

  List<Widget> _section(BuildContext context, Json section, int fatihaTab) {
    final ayah = (section['ayah'] as List?)?.cast<int>();
    return [
      Body(section['intro'] as String, size: 10.5),
      if (section['introSrc'] case final String src) Muted(src, size: 8.8),
      if (ayah != null) AyahCard(surah: ayah[0], ayah: ayah[1], to: ayah[2] == ayah[1] ? null : ayah[2], size: 12),
      for (final (i, item) in (section['items'] as List).cast<Json>().indexed)
        _UnderstandItem(
          number: i + 1,
          item: item,
          onOpenFatiha: item['open'] == 'fatiha' ? () => setState(() => _tab = fatihaTab) : null,
        ),
    ];
  }

  List<Widget> _fatiha(BuildContext context) {
    final meaning = _tafsir?[_ayah];
    return [
      Align(alignment: AlignmentDirectional.centerStart, child: Pill(context.l.fatihaStep(_ayah))),
      AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Motion.swapIn,
        switchOutCurve: Motion.swapOut,
        child: AyahCard(key: ValueKey(_ayah), surah: 1, ayah: _ayah, size: 15, mark: true),
      ),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Heading(context.l.itsMeaning),
            Body(meaning ?? context.l.tafsirPending, size: 10),
            if (meaning != null) Muted(context.l.tafsirMuyassar),
          ],
        ),
      ),
      Heading(context.l.rabbAnswers),
      const HadithCard('fatiha'),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Heading(context.l.inNextPrayer), Muted(context.l.inNextPrayerBody, size: 10)],
        ),
      ),
    ];
  }
}

/// One step of the prayer or the wudu: what is said, what it means, why it is
/// done, and where that comes from.
class _UnderstandItem extends StatelessWidget {
  const _UnderstandItem({required this.number, required this.item, this.onOpenFatiha});

  final int number;
  final Json item;
  final VoidCallback? onOpenFatiha;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final ayah = (item['ayah'] as List?)?.cast<int>();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 20.u,
                height: 20.u,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: context.tone.pine),
                child: Text(
                  toArabicDigits(number),
                  style: TextStyle(fontSize: 8.5.u, fontWeight: FontWeight.w700, color: const Color(0xFFFFFFFF)),
                ),
              ),
              SizedBox(width: 6.u),
              Expanded(child: Heading(item['t'] as String, size: 11)),
            ],
          ),
          if (item['say'] case final String say) ...[
            SizedBox(height: 7.u),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 7.u),
              decoration: BoxDecoration(
                color: context.tone.sand.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10.u),
              ),
              child: Text(
                say,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 12.5.u, height: 1.9, color: context.tone.ink),
              ),
            ),
          ],
          SizedBox(height: 6.u),
          Text(
            l.understandMeaning,
            style: TextStyle(fontSize: 9.u, fontWeight: FontWeight.w700, color: context.tone.pine),
          ),
          Body(item['meaning'] as String, size: 10.2),
          SizedBox(height: 4.u),
          Text(
            l.understandWhy,
            style: TextStyle(fontSize: 9.u, fontWeight: FontWeight.w700, color: context.tone.amber),
          ),
          Body(item['why'] as String, size: 10.2),
          if (ayah != null) ...[
            SizedBox(height: 5.u),
            AyahCard(surah: ayah[0], ayah: ayah[1], to: ayah[2] == ayah[1] ? null : ayah[2], size: 12),
          ],
          if (item['src'] case final String src) ...[SizedBox(height: 4.u), Muted(src, size: 8.6)],
          if (onOpenFatiha != null) ...[
            SizedBox(height: 6.u),
            AppButton(l.fatihaByAyah, tone: ButtonTone.soft, onTap: onOpenFatiha),
          ],
        ],
      ),
    );
  }
}

/// Only places that passed review on the server are listed.
class WhereToPrayScreen extends ConsumerStatefulWidget {
  const WhereToPrayScreen({super.key});

  @override
  ConsumerState<WhereToPrayScreen> createState() => _WhereToPrayScreenState();
}

class _WhereToPrayScreenState extends ConsumerState<WhereToPrayScreen> {
  int _filter = 0;
  GeoPoint? _point;
  bool _fromSavedPlace = false;
  bool _searching = true;
  List<NearbyMosque>? _mosques;
  late final Future<List<Map<String, dynamic>>> _community = ref
      .read(accountServiceProvider)
      .select('prayer_places', where: {'status': 'approved'}, limit: 60);

  @override
  void initState() {
    super.initState();
    unawaited(_locate());
  }

  /// Where the reader is now; the saved prayer-times place when the device
  /// will not say.
  Future<void> _locate() async {
    setState(() {
      _searching = true;
      _mosques = null;
    });
    GeoPoint? point;
    try {
      point = await ref.read(locationServiceProvider).current().timeout(const Duration(seconds: 15));
    } on Object {
      point = null;
    }
    var saved = false;
    if (point == null) {
      point = (await ref.read(placeProvider.future))?.point;
      saved = point != null;
    }
    if (!mounted) return;
    if (point == null) {
      setState(() => _searching = false);
      return;
    }
    final found = await nearbyMosques(point);
    if (!mounted) return;
    setState(() {
      _point = point;
      _fromSavedPlace = saved;
      _mosques = found;
      _searching = false;
    });
  }

  String _distance(BuildContext context, double meters) => meters < 1000
      ? context.l.distanceMeters(toArabicDigits((meters / 10).round() * 10))
      : context.l.distanceKm(toArabicDigits((meters / 100).round() / 10));

  void _directions(GeoPoint p) => ref
      .read(externalServiceProvider)
      .open('https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}&travelmode=walking');

  /// The map's own search for mosques around the reader. It works whatever
  /// the state of the lookup above, so the page always leads somewhere.
  void _openMap() {
    final p = _point;
    final search = Uri.encodeComponent(context.l.whereMapQuery);
    ref
        .read(externalServiceProvider)
        .open(
          p == null
              ? 'https://www.google.com/maps/search/?api=1&query=$search'
              : 'https://www.google.com/maps/search/$search/@${p.latitude},${p.longitude},15z',
        );
  }

  Future<void> _suggest() async {
    final controller = TextEditingController();
    final text = await showAppSheet<String>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.placeSuggest),
          SizedBox(height: 6.u),
          TextField(
            controller: controller,
            decoration: InputDecoration(hintText: context.l.placeHint),
          ),
          SizedBox(height: 6.u),
          AppButton(context.l.sendForReview, onTap: () => Navigator.pop(context, controller.text.trim())),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.isEmpty) return;
    await ref.read(accountServiceProvider).callFunction('submit-content', {'kind': 'place', 'body': text});
    if (mounted) showNote(context, context.l.sentForReview);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final women = _filter == 2;
    final mosques = [
      for (final m in _mosques ?? const <NearbyMosque>[])
        if (!women || m.women) m,
    ];
    return AppScreen(
      title: l.whereTitle,
      trailing: BarIcon(Ic.rotateCw, label: l.whereRefresh, onTap: _searching ? null : _locate),
      footer: AppButton(l.placeSuggest, tone: ButtonTone.soft, onTap: _suggest),
      children: [
        Segmented(
          items: [l.filterAll, l.filterMosques, l.filterWomen],
          selected: _filter,
          onChanged: (v) => setState(() => _filter = v),
        ),
        AppButton(l.whereOpenMap, icon: Ic.mapPinned, tone: ButtonTone.soft, onTap: _openMap),
        if (_searching)
          Column(children: [const VerseLoader(), Muted(l.whereSearching, size: 9.5, center: true)])
        else if (_point == null)
          EmptyNote(l.whereNoLocation, icon: Ic.mapPinned)
        else if (_mosques == null)
          EmptyNote(l.whereOffline, icon: Ic.mapPinned)
        else ...[
          if (_fromSavedPlace) Muted(l.whereFromSaved, size: 9),
          if (mosques.isEmpty)
            EmptyNote(women ? l.whereNoWomen : l.whereNoneNear, icon: Ic.mapPinned)
          else
            for (final m in mosques.take(25))
              AppCard(
                onTap: () => _directions(m.point),
                child: Row(
                  children: [
                    FeatureArt(Ic.mapPin, size: 9),
                    SizedBox(width: 7.u),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Heading(m.name ?? l.mosqueUnnamed, size: 10.5),
                          Muted(
                            '${_distance(context, m.meters)} · '
                            '${l.walkMinutes(toArabicDigits(math.max(1, (m.meters / 80).round())))}',
                            size: 9,
                          ),
                        ],
                      ),
                    ),
                    Icon(Ic.chevronLeft, size: 12.u, color: context.tone.muted),
                  ],
                ),
              ),
          Muted(l.whereOsmCredit, size: 8.5),
        ],
        FutureBuilder(
          future: _community,
          builder: (context, snap) {
            final kinds = const [null, 'mosque', 'women'];
            final rows = (snap.data ?? const [])
                .where((r) => kinds[_filter] == null || r['kind'] == kinds[_filter])
                .toList();
            if (rows.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(l.whereCommunity),
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.only(bottom: 5.u),
                    child: AppCard(
                      onTap: () => _directions(GeoPoint((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble())),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Heading(r['name'] as String),
                          if (_point != null)
                            Muted(
                              _distance(
                                context,
                                metersBetween(
                                  _point!,
                                  GeoPoint((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
                                ),
                              ),
                              size: 9,
                            ),
                          if ((r['note'] as String? ?? '').isNotEmpty) Muted(r['note'] as String),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
