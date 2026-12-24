enum PlanFocus { fajr, onePrayer }

/// Rule based first plan: identical answers always give the identical plan, and
/// no answer ever needs to leave the device.
class FirstPlan {
  const FirstPlan({required this.focus, required this.dailyPages, this.slot});

  /// Indexes refer to the option order in `intake.json`.
  factory FirstPlan.fromAnswers({int? prayerIndex, int? goalIndex, int? minutes, String? slot}) {
    final beginner = prayerIndex != null && prayerIndex >= 3;
    final m = minutes ?? 5;
    final pages = m >= 30 ? 5 : (m >= 15 ? 2 : 1);
    return FirstPlan(
      focus: beginner ? PlanFocus.onePrayer : PlanFocus.fajr,
      dailyPages: goalIndex == _memorizeGoal ? 1 : pages,
      slot: slot,
    );
  }

  static const _memorizeGoal = 2;

  final PlanFocus focus;
  final int dailyPages;
  final String? slot;
}
