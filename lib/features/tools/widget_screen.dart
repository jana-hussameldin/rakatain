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

/// Sends the next two days of prayer times and the verse of the day to the
/// home screen widget, only when something it shows has changed.
Future<void> syncHomeWidget(BuildContext context, WidgetRef ref, {bool force = false}) async {
  final library = await ref.read(libraryProvider.future);
  if (!context.mounted) return;
  final store = ref.read(storeProvider);
  final schedule = ref.read(scheduleProvider);
  final quran = ref.read(contentProvider).quran;
  final now = store.now;
  final prayers = [
    for (var d = 0; d < 2; d++)
      for (final p in Prayer.values)
        () {
          final at = schedule.day(now.add(Duration(days: d))).timeOf(p);
          return WidgetPrayer(prayerName(context, p), '${clock(at)} ${clockPeriod(context, at)}', at);
        }(),
  ];
  final (_, verse) = library.verseOfDay(now);
  final words = quran.ayah(verse.surah, verse.ayah).split(' ');
  final text = verse.hasSlice ? words.sublist(verse.from!, verse.until).join(' ') : words.take(14).join(' ');
  final signature = '${_day(now)}|${prayers.first.at}|${verse.id}';
  if (!force && signature == _lastPushed) return;
  _lastPushed = signature;
  await const HomeWidgetBridge().update(
    label: context.l.nextPrayer,
    prayers: prayers,
    verse: text,
    reference: context.ayahLabel(verse.surah, verse.ayah),
  );
}

String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';

class WidgetsScreen extends ConsumerWidget {
  const WidgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref.watch(scheduleProvider).next(ref.read(storeProvider).now);
    final library = ref.watch(libraryProvider).valueOrNull;
    final quran = ref.watch(contentProvider).quran;
    final verse = library?.verseOfDay(ref.read(storeProvider).now).$2;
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
                context.l.nextPrayer,
                style: TextStyle(fontSize: 9.u, color: const Color(0xCCFFFFFF)),
              ),
              Text(
                '${prayerName(context, next.prayer)}  ${clock(next.at)}',
                style: TextStyle(fontSize: 16.u, fontWeight: FontWeight.w700, color: Colors.white),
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
