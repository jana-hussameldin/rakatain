import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/home_widget.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';

String? _lastPushed;

/// The fourteen days are recomputed only when the day, the place or the
/// calculation method changes: this runs on every home screen rebuild, and the
/// prayer times are astronomical calculations.
String? _prayersKey;
List<WidgetPrayer> _prayers = const [];

List<WidgetPrayer> _prayersFor(BuildContext context, PrayerSchedule schedule, DateTime now) {
  final key = '${_day(now)}|${schedule.location.latitude}|${schedule.location.longitude}|'
      '${schedule.method.name}|${schedule.minuteOffsets}';
  if (key == _prayersKey) return _prayers;
  _prayersKey = key;
  _prayers = [
    for (var d = 0; d < _widgetDays; d++)
      for (final p in Prayer.values)
        WidgetPrayer(prayerName(context, p), schedule.day(now.add(Duration(days: d))).timeOf(p)),
  ];
  return _prayers;
}

/// How many days of prayer times the widget keeps. The widget picks the next
/// prayer from this list on its own, so the app can stay closed for two weeks
/// without the widget running out of data and going blank.
const _widgetDays = 14;

/// Sends two weeks of prayer times, the place and the verse of the day to the
/// home screen widget, only when something it shows has changed. Times go over
/// as instants, not as formatted text: the widget formats them when it draws,
/// so a timezone or daylight-saving change cannot leave a wrong clock time on
/// the home screen.
Future<void> syncHomeWidget(BuildContext context, WidgetRef ref, {bool force = false}) async {
  final library = await ref.read(libraryProvider.future);
  if (!context.mounted) return;
  final store = ref.read(storeProvider);
  final schedule = ref.read(scheduleProvider);
  final place = await ref.read(placeProvider.future);
  if (!context.mounted) return;
  final quran = ref.read(contentProvider).quran;
  final now = store.now;
  final prayers = _prayersFor(context, schedule, now);
  final (_, verse) = library.verseOfDay(now);
  final words = quran.ayah(verse.surah, verse.ayah).split(' ');
  final text = verse.hasSlice ? words.sublist(verse.from!, verse.until).join(' ') : words.take(14).join(' ');
  final label = place?.city ?? _coordinateLabel(schedule.location);
  final signature = '${HomeWidgetBridge.payloadVersion}|${_day(now)}|${prayers.first.at}|'
      '${verse.id}|$label|${schedule.method.name}';
  if (!force && signature == _lastPushed) return;
  _lastPushed = signature;
  await const HomeWidgetBridge().update(
    locationLabel: label,
    calcMethod: schedule.method.name,
    prayers: prayers,
    verse: text,
    reference: context.ayahLabel(verse.surah, verse.ayah),
  );
}

String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';

/// A place chosen from the city list carries its name; a located place has
/// only coordinates, so the widget shows them to two decimals.
String _coordinateLabel(GeoPoint point) =>
    '${point.latitude.toStringAsFixed(2)}°, ${point.longitude.toStringAsFixed(2)}°';

class WidgetsScreen extends ConsumerWidget {
  const WidgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(minuteProvider).valueOrNull ?? ref.read(storeProvider).now;
    final next = ref.watch(scheduleProvider).next(now);
    final library = ref.watch(libraryProvider).valueOrNull;
    final quran = ref.watch(contentProvider).quran;
    final verse = library?.verseOfDay(now).$2;
    final place = ref.watch(placeProvider).valueOrNull;
    return AppScreen(
      title: context.l.widgetsTitle,
      children: [
        Muted(context.l.widgetsIntro, size: 10),
        Container(
          padding: EdgeInsets.all(12.u),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18.u),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.pine, AppColors.night],
            ),
          ),
          child: Column(
            children: [
              Text(
                place?.city ?? context.l.nextPrayer,
                style: TextStyle(fontSize: 9.u, color: const Color(0xCCFFFFFF)),
              ),
              Text(
                '${prayerName(context, next.prayer)}  ${clock(next.at)} ${clockPeriod(context, next.at)}',
                style: TextStyle(fontSize: 16.u, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              SizedBox(height: 2.u),
              Text(
                context.l.inDuration(durationText(context, next.at.difference(now))),
                style: TextStyle(fontSize: 11.u, color: const Color(0xEEF6E7CC)),
              ),
              if (verse != null) ...[
                SizedBox(height: 6.u),
                QuranText(
                  verse.hasSlice
                      ? quran.ayah(verse.surah, verse.ayah).split(' ').sublist(verse.from!, verse.until).join(' ')
                      : quran.slice(verse.surah, verse.ayah, 0, null),
                  size: 11,
                  color: AppColors.nightInk,
                ),
              ],
            ],
          ),
        ),
        SectionLabel(context.l.widgetsHow),
        Body(
          kIsWeb
              ? context.l.widgetsWeb
              : Platform.isIOS
              ? context.l.widgetsIos
              : context.l.widgetsAndroid,
          size: 10.2,
        ),
        AppButton(
          context.l.widgetsRefresh,
          tone: ButtonTone.soft,
          onTap: () async {
            await syncHomeWidget(context, ref, force: true);
            if (context.mounted) showNote(context, context.l.widgetsUpdated);
          },
        ),
      ],
    );
  }
}
