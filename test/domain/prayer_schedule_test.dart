import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

void main() {
  const cairo = PrayerSchedule(GeoPoint(30.0444, 31.2357));

  test('the five prayers come in order every day of the year', () {
    var date = DateTime(2026, 1, 1);
    for (var i = 0; i < 365; i++) {
      final d = cairo.day(date);
      final times = [d.fajr, d.sunrise, d.dhuhr, d.asr, d.maghrib, d.isha];
      for (var k = 1; k < times.length; k++) {
        expect(times[k].isAfter(times[k - 1]), isTrue, reason: '$date #$k');
      }
      date = date.add(const Duration(days: 1));
    }
  });

  test('the next prayer is always ahead of now', () {
    for (final hour in [0, 4, 6, 12, 15, 18, 21, 23]) {
      final now = DateTime(2026, 6, 15, hour, 30);
      expect(cairo.next(now).at.isAfter(now), isTrue, reason: 'at $hour');
    }
  });

  test('the last third of the night falls between maghrib and the next fajr', () {
    final date = DateTime(2026, 3, 10);
    final start = cairo.lastThirdStart(date);
    expect(start.isAfter(cairo.day(date).maghrib), isTrue);
    expect(start.isBefore(cairo.day(date.add(const Duration(days: 1))).fajr), isTrue);
  });

  test('the qibla from Cairo points south east', () {
    expect(cairo.qiblaBearing(), closeTo(136, 2));
  });

  test('minute offsets move only the prayer they belong to', () {
    final shifted = PrayerSchedule(cairo.location, minuteOffsets: const {Prayer.isha: 5});
    final date = DateTime(2026, 5, 1);
    expect(shifted.day(date).isha.difference(cairo.day(date).isha).inMinutes, 5);
    expect(shifted.day(date).fajr, cairo.day(date).fajr);
  });
}
