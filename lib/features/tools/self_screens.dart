import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/verse_screens.dart';
import 'package:rakatain/features/tools/tadabbur_screen.dart';

/// Missed prayers and fasts still owed, with a pace the user picks.
class QadaPlan {
  const QadaPlan({required this.initial, required this.left, required this.perDay});

  factory QadaPlan.decode(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return QadaPlan(
      initial: (j['initial'] as List).cast<int>(),
      left: (j['left'] as List).cast<int>(),
      perDay: j['perDay'] as int,
    );
  }

  /// Five prayers in order, then fasting days.
  final List<int> initial;
  final List<int> left;
  final int perDay;

  static const fastIndex = 5;

  int get totalLeft => left.fold(0, (a, b) => a + b);
  int get total => initial.fold(0, (a, b) => a + b);
  double get progress => total == 0 ? 1 : 1 - totalLeft / total;

  /// Days to finish the prayers at the chosen pace; fasts are counted apart.
  int get daysLeft {
    final prayers = left.take(5).fold(0, (a, b) => a + b);
    return perDay == 0 ? 0 : (prayers / perDay).ceil();
  }

  QadaPlan paid(int index, int by) {
    final next = List.of(left);
    next[index] = (next[index] - by).clamp(0, initial[index]);
    return QadaPlan(initial: initial, left: next, perDay: perDay);
  }

  String encode() => jsonEncode({'initial': initial, 'left': left, 'perDay': perDay});
}

final qadaProvider = storeQuery<QadaPlan?>((s, _) async {
  final raw = await s.setting('qada_plan');
  return raw == null ? null : QadaPlan.decode(raw);
});

class QadaScreen extends ConsumerWidget {
  const QadaScreen({super.key});

  Future<void> _save(WidgetRef ref, AppLocalizations l, QadaPlan? plan) async {
    await ref.read(storeProvider).setSetting('qada_plan', plan?.encode());
    ref.invalidate(qadaProvider);
    final reminders = ref.read(remindersProvider);
    await reminders.planQada(l);
    await reminders.planAdhan(ref.read(scheduleProvider), l);
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final l = context.l;
    final sure = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(sheet.l.qadaClearAsk, size: 13),
          SizedBox(height: 4.u),
          Muted(sheet.l.qadaClearBody),
          SizedBox(height: 8.u),
          AppButton(sheet.l.qadaClear, onTap: () => Navigator.pop(sheet, true)),
          AppButton(sheet.l.cancel, tone: ButtonTone.text, onTap: () => Navigator.pop(sheet, false)),
        ],
      ),
    );
    if (sure == true) await _save(ref, l, null);
  }

  Future<void> _setup(BuildContext context, WidgetRef ref, QadaPlan? current) async {
    final counts = List.generate(6, (i) => TextEditingController(text: current == null ? '' : '${current.left[i]}'));
    final years = TextEditingController();
    var perDay = current?.perDay ?? 5;
    final labels = [...prayerLabels(context), context.l.qadaFasts];
    final l = context.l;
    final plan = await showAppSheet<QadaPlan>(
      context,
      (context) => StatefulBuilder(
        builder: (context, setSheet) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.qadaHowMany),
              Muted(context.l.qadaPrivate, size: 9.4),
              SizedBox(height: 5.u),
              for (var i = 0; i < 6; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: 4.u),
                  child: Row(
                    children: [
                      Expanded(child: Body(labels[i], size: 10.4)),
                      SizedBox(
                        width: 80.u,
                        child: TextField(
                          controller: counts[i],
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(5),
                          ],
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              SectionLabel(context.l.qadaEstimate),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: years,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                      decoration: InputDecoration(hintText: context.l.qadaYearsHint),
                    ),
                  ),
                  SizedBox(width: 5.u),
                  AppButton(
                    context.l.qadaFill,
                    tone: ButtonTone.soft,
                    onTap: () {
                      final y = int.tryParse(years.text) ?? 0;
                      for (var i = 0; i < 5; i++) {
                        counts[i].text = '${y * 365}';
                      }
                    },
                  ),
                ],
              ),
              SectionLabel(context.l.qadaPace),
              Wrap(
                spacing: 4.u,
                runSpacing: 6.u,
                children: [
                  for (final (n, label) in [
                    (5, context.l.qadaWithEach),
                    (10, context.l.qadaTwiceEach),
                    (2, context.l.qadaTwoDaily),
                  ])
                    Pill(label, selected: perDay == n, onTap: () => setSheet(() => perDay = n)),
                ],
              ),
              SizedBox(height: 6.u),
              AppButton(
                context.l.save,
                onTap: () {
                  final values = [for (final c in counts) min(int.tryParse(c.text) ?? 0, 99999)];
                  Navigator.pop(context, QadaPlan(initial: values, left: values, perDay: perDay));
                },
              ),
            ],
          ),
        ),
      ),
    );
    for (final c in [...counts, years]) {
      c.dispose();
    }
    if (plan != null) await _save(ref, l, plan.total == 0 ? null : plan);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(qadaProvider).valueOrNull;
    final labels = [...prayerLabels(context), context.l.qadaFasts];
    return AppScreen(
      title: context.l.qadaTitle,
      children: [
        Muted(context.l.qadaIntro, size: 10),
        if (plan == null) ...[
          EmptyNote(context.l.qadaEmpty, icon: Ic.calendarCheck),
          AppButton(context.l.qadaStart, onTap: () => _setup(context, ref, null)),
        ] else ...[
          ArchCard(
            child: Column(
              children: [
                Text(
                  context.l.qadaLeft(toArabicDigits(plan.totalLeft)),
                  style: TextStyle(fontSize: 17.u, fontWeight: FontWeight.w700, color: Colors.white),
                ),
                SizedBox(height: 4.u),
                ProgressBar(plan.progress, height: 5),
                SizedBox(height: 4.u),
                Text(
                  plan.totalLeft == 0 ? context.l.qadaDone : context.l.qadaDays(toArabicDigits(plan.daysLeft)),
                  style: TextStyle(fontSize: 9.5.u, color: const Color(0xCCFFFFFF)),
                ),
              ],
            ),
          ),
          for (var i = 0; i < 6; i++)
            if (plan.initial[i] > 0)
              AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Heading(labels[i], size: 10.5),
                          Muted(
                            context.l.qadaOf(toArabicDigits(plan.left[i]), toArabicDigits(plan.initial[i])),
                            size: 9,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.l.qadaUndo,
                      icon: Icon(Ic.rotateCw, size: 13.u, color: context.tone.muted),
                      onPressed: plan.left[i] < plan.initial[i] ? () => _save(ref, context.l, plan.paid(i, -1)) : null,
                    ),
                    SizedBox(
                      width: 70.u,
                      child: AppButton(
                        context.l.qadaPaid,
                        tone: ButtonTone.soft,
                        onTap: plan.left[i] > 0 ? () => _save(ref, context.l, plan.paid(i, 1)) : null,
                      ),
                    ),
                  ],
                ),
              ),
          AppButton(context.l.qadaEdit, tone: ButtonTone.outline, onTap: () => _setup(context, ref, plan)),
          AppButton(context.l.qadaClear, tone: ButtonTone.text, onTap: () => _clear(context, ref)),
        ],
        InfoCard(color: context.tone.amberLight, child: Body(context.l.qadaNote, size: 9.6)),
      ],
    );
  }
}

List<String> prayerLabels(BuildContext context) => [
  context.l.prayerFajr,
  context.l.prayerDhuhr,
  context.l.prayerAsr,
  context.l.prayerMaghrib,
  context.l.prayerIsha,
];

/// Days when prayer is not due. Tracking pauses without breaking the user's
/// record, and the screen offers the worship that remains open.
final excusedSinceProvider = storeQuery<DateTime?>((s, _) async {
  final raw = await s.setting('excused_since');
  return raw == null ? null : DateTime.tryParse(raw);
});

Future<void> fillExcusedDays(AppStore store, DateTime from, DateTime to) async {
  final profile = await store.activeProfile();
  if (profile == null) return;
  final existing = await store.prayerLogs(from, to);
  for (var d = DateTime(from.year, from.month, from.day); !d.isAfter(to); d = d.add(const Duration(days: 1))) {
    for (final p in Prayer.values) {
      if (!existing.containsKey('${dateKey(d)}:${p.index}')) {
        await store.logPrayer(profile.id, d, p.index, PrayerState.excused);
      }
    }
  }
}

class ExcusedScreen extends ConsumerWidget {
  const ExcusedScreen({super.key});

  Future<void> _toggle(WidgetRef ref, AppLocalizations l, DateTime? since) async {
    final store = ref.read(storeProvider);
    if (since == null) {
      await store.setSetting('excused_since', store.now.toIso8601String());
      await fillExcusedDays(store, store.now, store.now);
    } else {
      await fillExcusedDays(store, since, store.now);
      await store.setSetting('excused_since', null);
    }
    ref.invalidate(excusedSinceProvider);
    await ref.read(remindersProvider).planAdhan(ref.read(scheduleProvider), l);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final since = ref.watch(excusedSinceProvider).valueOrNull;
    final quiet = ref.watch(_quietProvider).valueOrNull ?? false;
    final store = ref.read(storeProvider);
    final ideas = [
      (Ic.sunrise, context.l.adhkarTitle, '/adhkar'),
      (Ic.heartHandshake, context.l.homeDua, '/duas'),
      (Ic.headphones, context.l.recitationsTitle, '/recitations'),
      (Ic.stickyNote, context.l.journalTitle, '/journal'),
      (Ic.sparkles, context.l.namesTitle, '/names'),
      (Ic.handHeart, context.l.charitiesTitle, '/charities'),
    ];
    return AppScreen(
      title: context.l.excusedTitle,
      children: [
        Muted(context.l.excusedIntro, size: 10),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(
                since == null
                    ? context.l.excusedOff
                    : context.l.excusedOn(toArabicDigits(store.now.difference(since).inDays + 1)),
              ),
              SizedBox(height: 5.u),
              AppButton(
                since == null ? context.l.excusedStart : context.l.excusedEnd,
                onTap: () => _toggle(ref, context.l, since),
              ),
            ],
          ),
        ),
        OptionTile(
          context.l.excusedQuiet,
          multi: true,
          selected: quiet,
          onTap: () async {
            final l = context.l;
            await store.setFlag('excused_quiet', !quiet);
            ref.invalidate(_quietProvider);
            await ref.read(remindersProvider).planAdhan(ref.read(scheduleProvider), l);
          },
        ),
        SectionLabel(context.l.excusedIdeas),
        TileGrid(
          children: [
            for (final (icon, label, route) in ideas)
              AppCard(
                onTap: () => context.push(route),
                child: Row(
                  children: [
                    FeatureArt(icon, size: 12),
                    SizedBox(width: 5.u),
                    Expanded(child: Heading(label, size: 10)),
                  ],
                ),
              ),
          ],
        ),
        Muted(context.l.excusedPrivacy, size: 9, center: true),
      ],
    );
  }
}

final _quietProvider = storeQuery<bool>((s, _) => s.flag('excused_quiet'));

/// Every reflection the user wrote on a verse, grouped by surah.
class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notesProvider).valueOrNull ?? const [];
    final quran = ref.watch(contentProvider).quran;
    final bySurah = <int, List<Map<String, Object?>>>{};
    for (final n in notes) {
      if ((n['body'] as String? ?? '').trim().isEmpty) continue;
      (bySurah[n['surah']! as int] ??= []).add(n);
    }
    final surahs = bySurah.keys.toList()..sort();
    return AppScreen(
      title: context.l.journalTitle,
      children: [
        const _TadabburCard(),
        Muted(context.l.journalIntro, size: 10),
        if (surahs.isEmpty) EmptyNote(context.l.journalEmpty, icon: Ic.stickyNote),
        for (final s in surahs) ...[
          SectionLabel(context.l.surahNamed(quran.surah(s).name)),
          for (final n in bySurah[s]!..sort((a, b) => (a['ayah']! as int).compareTo(b['ayah']! as int)))
            AppCard(
              onTap: () => context.push('/journal/${n['surah']}/${n['ayah']}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  QuranText(
                    quran.slice(s, n['ayah']! as int, 0, min(8, quran.ayah(s, n['ayah']! as int).split(' ').length)),
                    size: 10.5,
                  ),
                  RefLine(context.ayahLabel(s, n['ayah']! as int)),
                  SizedBox(height: 3.u),
                  Body(n['body']! as String, size: 10.2),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _TadabburCard extends ConsumerWidget {
  const _TadabburCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(tadabburStateProvider).valueOrNull;
    final page = (state?.next ?? 1).clamp(1, tadabburPages);
    return AppCard(
      onTap: () => context.push('/tadabbur'),
      child: Row(
        children: [
          FeatureArt(state?.doneToday ?? false ? Ic.check : Ic.bookOpen, size: 12),
          SizedBox(width: 7.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(context.l.tadabburOpen),
                Muted(context.l.tadabburOpenSub(toArabicDigits(page), toArabicDigits(tadabburPages))),
              ],
            ),
          ),
          Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
        ],
      ),
    );
  }
}

class JournalEntryScreen extends ConsumerStatefulWidget {
  const JournalEntryScreen({required this.surah, required this.ayah, super.key});

  final int surah;
  final int ayah;

  @override
  ConsumerState<JournalEntryScreen> createState() => _JournalEntryScreenState();
}

class _JournalEntryScreenState extends ConsumerState<JournalEntryScreen> {
  final _card = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final external = ref.read(externalServiceProvider);
      final path = await external.supportPath('reflection.png');
      await external.writeBytes(path, bytes.buffer.asUint8List());
      await external.shareFile(path);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final note = ref
        .watch(notesProvider)
        .value
        ?.where((n) => n['surah'] == widget.surah && n['ayah'] == widget.ayah)
        .firstOrNull;
    final body = note?['body'] as String? ?? '';
    return AppScreen(
      title: context.l.journalTitle,
      children: [
        RepaintBoundary(
          key: _card,
          child: StoryCard(
            text: quran.ayah(widget.surah, widget.ayah),
            reference: context.ayahLabel(widget.surah, widget.ayah),
            caption: body,
          ),
        ),
        AppButton(context.l.shareAsStory, icon: Ic.share2, busy: _busy, onTap: _busy ? null : _share),
        AppButton(
          context.l.openInMushaf,
          tone: ButtonTone.text,
          onTap: () => context.push('/mushaf?surah=${widget.surah}&ayah=${widget.ayah}&visit=1'),
        ),
      ],
    );
  }
}

/// Shown on the home screen once the saved place is far from home.
final travelProvider = FutureProvider<bool>((ref) async {
  ref.watch(revisionProvider);
  final store = ref.read(storeProvider);
  final place = await ref.watch(placeProvider.future);
  if (place == null) return false;
  final home = await store.setting('home_place');
  final here = {'lat': place.point.latitude, 'lng': place.point.longitude};
  if (home == null) {
    await store.setSetting('home_place', jsonEncode(here));
    return false;
  }
  final h = jsonDecode(home) as Map<String, dynamic>;
  return distanceKm(GeoPoint(h['lat'] as double, h['lng'] as double), place.point) > travelKm;
});

/// The travel distance for shortening prayers in Dar al-Ifta's current
/// reckoning: forty-eight miles, about 80.64 km (fatwa 8831, December 2025).
const travelKm = 80.64;

double distanceKm(GeoPoint a, GeoPoint b) {
  const r = 6371.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h = pow(sin(dLat / 2), 2) + cos(rad(a.latitude)) * cos(rad(b.latitude)) * pow(sin(dLng / 2), 2);
  return 2 * r * asin(sqrt(h));
}

class TravelScreen extends ConsumerWidget {
  const TravelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final away = ref.watch(travelProvider).valueOrNull ?? false;
    return AppScreen(
      title: context.l.travelTitle,
      children: [
        Muted(context.l.travelIntro, size: 10),
        SectionLabel(context.l.travelDua),
        const AyahCard(surah: 43, ayah: 13, to: 14, size: 12.5),
        const HadithCard('safar', size: 11),
        SectionLabel(context.l.travelBack),
        const HadithCard('ayibun', size: 11),
        const _QasrCheck(),
        AppCard(
          onTap: () {
            final lessons = ref.read(contentProvider).fiqh;
            final i = lessons.indexWhere((l) => l['key'] == 'qasr');
            context.push(i < 0 ? '/fiqh' : '/fiqh/$i');
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.travelQasr), Muted(context.l.travelQasrSub, size: 9.4)],
          ),
        ),
        if (away)
          AppButton(
            context.l.travelNewHome,
            tone: ButtonTone.text,
            onTap: () async {
              final place = await ref.read(placeProvider.future);
              if (place == null) return;
              await ref
                  .read(storeProvider)
                  .setSetting('home_place', jsonEncode({'lat': place.point.latitude, 'lng': place.point.longitude}));
              ref.invalidate(travelProvider);
            },
          ),
      ],
    );
  }
}

/// Tells a traveller from the distance and the planned stay whether to
/// shorten the four-unit prayers, by the reckoning [travelKm] follows.
class _QasrCheck extends StatefulWidget {
  const _QasrCheck();

  @override
  State<_QasrCheck> createState() => _QasrCheckState();
}

class _QasrCheckState extends State<_QasrCheck> {
  final _km = TextEditingController();
  final _days = TextEditingController();

  @override
  void dispose() {
    _km.dispose();
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final km = double.tryParse(westernDigits(_km.text.trim()));
    final days = int.tryParse(westernDigits(_days.text.trim()));
    final far = km != null && km >= travelKm;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(l.qasrCheckTitle),
          SizedBox(height: 4.u),
          TextField(
            controller: _km,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: l.qasrCheckKm),
          ),
          SizedBox(height: 5.u),
          TextField(
            controller: _days,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: l.qasrCheckDays),
          ),
          if (km != null) ...[
            SizedBox(height: 6.u),
            InfoCard(
              color: far ? context.tone.sage : context.tone.amberLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(far ? l.qasrYes : l.qasrNo, size: 11),
                  SizedBox(height: 2.u),
                  Body(far ? l.qasrYesSub : l.qasrNoSub, size: 9.8),
                  if (far && days != null && days > 3) ...[SizedBox(height: 4.u), Body(l.qasrLongStay, size: 9.8)],
                ],
              ),
            ),
          ],
          SizedBox(height: 4.u),
          Muted(l.qasrCheckNote, size: 8.6),
        ],
      ),
    );
  }
}
