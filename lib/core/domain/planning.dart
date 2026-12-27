import 'dart:math' as math;

/// Reading plan that divides what is left over the days that are left, so a
/// missed day quietly lowers nothing and never produces a backlog message.
class KhatmaPlan {
  const KhatmaPlan({required this.startedOn, required this.totalDays, required this.pagesRead, this.totalPages = 604});

  final DateTime startedOn;
  final int totalDays;
  final int pagesRead;
  final int totalPages;

  int daysLeft(DateTime today) {
    final elapsed = _date(today).difference(_date(startedOn)).inDays;
    return math.max(1, totalDays - elapsed);
  }

  int pagesToday(DateTime today) {
    final left = math.max(0, totalPages - pagesRead);
    return left == 0 ? 0 : (left / daysLeft(today)).ceil();
  }

  double get progress => (pagesRead / totalPages).clamp(0.0, 1.0);
}

/// Spaced review schedule used by the memorization track.
abstract final class SpacedReview {
  static const steps = [1, 3, 7, 14, 30, 60];

  static DateTime nextDue(DateTime from, int stage) {
    final i = stage.clamp(0, steps.length - 1);
    return _date(from).add(Duration(days: steps[i]));
  }

  /// A correct review advances a stage; a miss steps back one, not to zero.
  static int stageAfter(int stage, {required bool correct}) =>
      correct ? math.min(stage + 1, steps.length - 1) : math.max(stage - 1, 0);
}

/// Forty day habit counter. Excused days keep the streak and are not counted.
class HabitProgress {
  const HabitProgress({required this.doneDates, required this.excusedDates, this.counts = const {}, this.target = 40});

  final Set<String> doneDates;
  final Set<String> excusedDates;

  /// Amount recorded per day for counted habits, keyed by date.
  final Map<String, int> counts;
  final int target;

  int countOn(DateTime date) => counts[dateKey(date)] ?? 0;

  int get day => doneDates.length;
  double get ratio => (day / target).clamp(0.0, 1.0);
  bool get finished => day >= target;
  bool isDone(DateTime date) => doneDates.contains(dateKey(date));
  bool isExcused(DateTime date) => excusedDates.contains(dateKey(date));
}

class ZakatResult {
  const ZakatResult({
    required this.pureGrams,
    required this.dueGrams,
    required this.dueValue,
    required this.reachesNisab,
  });
  final double pureGrams;
  final double dueGrams;
  final double? dueValue;
  final bool reachesNisab;
}

/// Gold zakat estimate, following Dar al-Ifta al-Misriyya: the nisab is 85
/// grams of gold whatever the karat (fatwa 8426), and a quarter of a tenth is
/// due on the whole weight. Special cases such as worn jewellery are not
/// decided here; the screen refers them to the scholars.
ZakatResult goldZakat({required double grams, required int karat, double? pricePerGram, double nisabGrams = 85}) {
  final reaches = grams >= nisabGrams;
  final due = reaches ? grams * 0.025 : 0.0;
  return ZakatResult(
    pureGrams: grams * karat / 24,
    dueGrams: due,
    dueValue: pricePerGram == null ? null : due * pricePerGram,
    reachesNisab: reaches,
  );
}

/// Zakat on saved money: a quarter of a tenth once the savings reach the value
/// of 85 grams of 21-karat gold, as Dar al-Ifta al-Misriyya rules, and a lunar
/// year has passed.
({bool reachesNisab, double nisabValue, double due}) cashZakat({
  required double savings,
  required double pricePerGram21k,
  double nisabGrams = 85,
}) {
  final nisab = nisabGrams * pricePerGram21k;
  final reaches = pricePerGram21k > 0 && savings >= nisab;
  return (reachesNisab: reaches, nisabValue: nisab, due: reaches ? savings * 0.025 : 0);
}

/// Returns an index that was not used recently, keeping the order stable for a
/// given seed so that tests can pin it.
int pickWithoutRepeat(int length, List<int> recent, {required int seed, int memory = 7}) {
  assert(length > 0);
  final blocked = recent.reversed.take(math.min(memory, length - 1)).toSet();
  for (var i = 0; i < length; i++) {
    final candidate = (seed + i) % length;
    if (!blocked.contains(candidate)) return candidate;
  }
  return seed % length;
}

enum Daypart { dawn, morning, noon, afternoon, evening, night }

Daypart daypartOf(DateTime t) {
  final h = t.hour;
  if (h < 5) return Daypart.night;
  if (h < 8) return Daypart.dawn;
  if (h < 12) return Daypart.morning;
  if (h < 15) return Daypart.noon;
  if (h < 18) return Daypart.afternoon;
  if (h < 22) return Daypart.evening;
  return Daypart.night;
}

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);
