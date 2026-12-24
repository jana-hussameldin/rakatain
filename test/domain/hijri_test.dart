import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/hijri.dart';

void main() {
  test('Gregorian to Hijri and back returns the same day for six years', () {
    var day = DateTime.utc(2024, 1, 1);
    for (var i = 0; i < 2200; i++) {
      final h = HijriDate.fromGregorian(day);
      final back = HijriDate.toGregorian(h.year, h.month, h.day);
      expect(back.year == day.year && back.month == day.month && back.day == day.day, isTrue, reason: '$day');
      day = day.add(const Duration(days: 1));
    }
  });

  test('months and days stay in range', () {
    var day = DateTime.utc(2025, 1, 1);
    for (var i = 0; i < 800; i++) {
      final h = HijriDate.fromGregorian(day);
      expect(h.month, inInclusiveRange(1, 12));
      expect(h.day, inInclusiveRange(1, 30));
      day = day.add(const Duration(days: 1));
    }
  });

  test('the user offset shifts by whole days', () {
    final d = DateTime.utc(2026, 12, 6);
    final base = HijriDate.fromGregorian(d);
    final shifted = HijriDate.fromGregorian(d, offsetDays: 1);
    final next = HijriDate.fromGregorian(d.add(const Duration(days: 1)));
    expect([shifted.year, shifted.month, shifted.day], [next.year, next.month, next.day]);
    expect([base.year, base.month, base.day] == [next.year, next.month, next.day], isFalse);
  });
}
