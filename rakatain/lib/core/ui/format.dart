import 'package:flutter/widgets.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/l10n/l10n.dart';

String prayerName(BuildContext context, Prayer p) => switch (p) {
  Prayer.fajr => context.l.prayerFajr,
  Prayer.dhuhr => context.l.prayerDhuhr,
  Prayer.asr => context.l.prayerAsr,
  Prayer.maghrib => context.l.prayerMaghrib,
  Prayer.isha => context.l.prayerIsha,
};

/// 12-hour clock, as the screens show it: 4:43.
String clock(DateTime t) {
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$hour:${t.minute.toString().padLeft(2, '0')}';
}

String clockPeriod(BuildContext context, DateTime t) => t.hour < 12 ? context.l.am : context.l.pm;

String durationText(BuildContext context, Duration d) {
  final minutes = d.inMinutes.clamp(0, 100000);
  if (minutes < 60) return context.l.nMinute(minutes);
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (m == 0) return context.l.nHour(h);
  return context.l.hourMinute(h, m);
}

String weekdayName(BuildContext context, DateTime d) => switch (d.weekday) {
  DateTime.saturday => context.l.daySaturday,
  DateTime.sunday => context.l.daySunday,
  DateTime.monday => context.l.dayMonday,
  DateTime.tuesday => context.l.dayTuesday,
  DateTime.wednesday => context.l.dayWednesday,
  DateTime.thursday => context.l.dayThursday,
  _ => context.l.dayFriday,
};

String hijriMonth(BuildContext context, int month) => [
  context.l.hm1,
  context.l.hm2,
  context.l.hm3,
  context.l.hm4,
  context.l.hm5,
  context.l.hm6,
  context.l.hm7,
  context.l.hm8,
  context.l.hm9,
  context.l.hm10,
  context.l.hm11,
  context.l.hm12,
][month - 1];

String gregorianMonth(BuildContext context, int month) => [
  context.l.gm1,
  context.l.gm2,
  context.l.gm3,
  context.l.gm4,
  context.l.gm5,
  context.l.gm6,
  context.l.gm7,
  context.l.gm8,
  context.l.gm9,
  context.l.gm10,
  context.l.gm11,
  context.l.gm12,
][month - 1];

String digits(Object v) => toArabicDigits(v);
