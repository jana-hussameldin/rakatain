/// Tabular Hijri conversion with a user adjustable day offset. Official month
/// starts depend on moon sighting, so dates are always presented as estimates
/// that the user or the seasons manifest can correct.
class HijriDate {
  const HijriDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  factory HijriDate.fromGregorian(DateTime date, {int offsetDays = 0}) {
    final d = DateTime.utc(date.year, date.month, date.day).add(Duration(days: offsetDays));
    final jd = _julianDay(d.year, d.month, d.day);
    final l = jd - 1948440 + 10632;
    final n = (l - 1) ~/ 10631;
    final l2 = l - 10631 * n + 354;
    final j = ((10985 - l2) ~/ 5316) * ((50 * l2) ~/ 17719) + (l2 ~/ 5670) * ((43 * l2) ~/ 15238);
    final l3 = l2 - ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) - (j ~/ 16) * ((15238 * j) ~/ 43) + 29;
    final month = (24 * l3) ~/ 709;
    final day = l3 - (709 * month) ~/ 24;
    final year = 30 * n + j - 30;
    return HijriDate(year, month, day);
  }

  /// Gregorian date of a Hijri day, found by walking forward from a nearby day.
  static DateTime toGregorian(int year, int month, int day, {int offsetDays = 0}) {
    final approx = DateTime.utc(
      622,
      7,
      16,
    ).add(Duration(days: ((year - 1) * 354.36707 + (month - 1) * 29.53 + day - 1).round()));
    for (var delta = -40; delta <= 40; delta++) {
      final candidate = approx.add(Duration(days: delta));
      final h = HijriDate.fromGregorian(candidate, offsetDays: offsetDays);
      if (h.year == year && h.month == month && h.day == day) return candidate;
    }
    return approx;
  }

  static int _julianDay(int y, int m, int d) {
    final a = (14 - m) ~/ 12;
    final yy = y + 4800 - a;
    final mm = m + 12 * a - 3;
    return d + (153 * mm + 2) ~/ 5 + 365 * yy + yy ~/ 4 - yy ~/ 100 + yy ~/ 400 - 32045;
  }

  /// Next Gregorian date on which this Hijri month and day falls.
  static DateTime nextOccurrence(int month, int day, DateTime from, {int offsetDays = 0}) {
    final today = DateTime.utc(from.year, from.month, from.day);
    final current = HijriDate.fromGregorian(today, offsetDays: offsetDays);
    for (var y = current.year; y <= current.year + 1; y++) {
      final date = toGregorian(y, month, day, offsetDays: offsetDays);
      if (!date.isBefore(today)) return date;
    }
    return toGregorian(current.year + 2, month, day, offsetDays: offsetDays);
  }
}
