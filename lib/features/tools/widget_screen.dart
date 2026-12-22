import 'dart:async';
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

final _canPinProvider = FutureProvider<bool>((ref) => HomeWidgetBridge.canPin());

/// The widget's placement status for the home card: whether the launcher can
/// place it, and whether one is already on the home screen.
final widgetOfferProvider = FutureProvider<bool>((ref) async {
  ref.watch(revisionProvider);
  if (!await HomeWidgetBridge.canPin()) return false;
  if (await HomeWidgetBridge.placed() > 0) return false;
  final until = DateTime.tryParse(await ref.read(storeProvider).setting(_widgetHiddenKey) ?? '');
  return until == null || ref.read(storeProvider).now.isAfter(until);
});

const _widgetHiddenKey = 'widget_offer_hidden_until';

/// Asks the launcher to place the widget, as the app itself is installed: the
/// phone shows its own preview and the reader confirms there. Where the
/// launcher cannot, the manual steps are shown instead.
Future<void> pinPrayerWidget(BuildContext context, WidgetRef ref, {bool small = false}) async {
  await syncHomeWidget(context, ref, force: true);
  final asked = await HomeWidgetBridge.pin(small: small);
  // The launcher answers in its own dialog; the home card checks again once
  // the reader has had time to confirm it.
  if (asked) unawaited(Future<void>.delayed(const Duration(seconds: 8), () => ref.invalidate(widgetOfferProvider)));
  if (!context.mounted) return;
  showNote(context, asked ? context.l.widgetPinAsked : context.l.widgetsAndroid);
}

/// Home card on Android until the widget is placed or put off for a week.
class WidgetOfferCard extends ConsumerWidget {
  const WidgetOfferCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(widgetOfferProvider).valueOrNull ?? false)) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(Ic.smartphone, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.widgetPinTitle, size: 11), Muted(context.l.widgetPinBody, size: 9.5)],
                ),
              ),
            ],
          ),
          SizedBox(height: 6.u),
          AppButton(context.l.widgetPinAction, onTap: () => pinPrayerWidget(context, ref)),
          AppButton(
            context.l.installLater,
            tone: ButtonTone.text,
            onTap: () {
              final store = ref.read(storeProvider);
              store.setSetting(_widgetHiddenKey, store.now.add(const Duration(days: 7)).toIso8601String());
            },
          ),
        ],
      ),
    );
  }
}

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
              SizedBox(height: 6.u),
              PrayerCountdown(
                schedule: ref.watch(scheduleProvider),
                nameOf: (p) => prayerName(context, p),
                size: 150,
              ),
              SizedBox(height: 4.u),
              Text(
                '${prayerName(context, next.prayer)}  ${clock(next.at)} ${clockPeriod(context, next.at)}',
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
        if (ref.watch(_canPinProvider).valueOrNull ?? false) ...[
          AppButton(context.l.widgetPinLarge, icon: Ic.plus, onTap: () => pinPrayerWidget(context, ref)),
          AppButton(
            context.l.widgetPinSmall,
            tone: ButtonTone.soft,
            onTap: () => pinPrayerWidget(context, ref, small: true),
          ),
        ],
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
