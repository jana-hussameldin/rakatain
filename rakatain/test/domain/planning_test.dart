import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/planning.dart';

void main() {
  group('KhatmaPlan', () {
    final start = DateTime(2026, 12, 1);

    test('spreads what is left over the days that are left', () {
      final plan = KhatmaPlan(startedOn: start, totalDays: 30, pagesRead: 0);
      expect(plan.pagesToday(start), 21);
      expect(plan.daysLeft(start), 30);
    });

    test('a missed day raises the daily share without a backlog', () {
      final plan = KhatmaPlan(startedOn: start, totalDays: 30, pagesRead: 20);
      expect(plan.pagesToday(DateTime(2026, 12, 3)), 21);
    });

    test('past the end it still asks for the rest in one day, never zero days', () {
      final plan = KhatmaPlan(startedOn: start, totalDays: 30, pagesRead: 600);
      expect(plan.daysLeft(DateTime(2027, 2, 1)), 1);
      expect(plan.pagesToday(DateTime(2027, 2, 1)), 4);
    });

    test('a finished khatma asks for nothing and caps progress at one', () {
      final plan = KhatmaPlan(startedOn: start, totalDays: 30, pagesRead: 700);
      expect(plan.pagesToday(start), 0);
      expect(plan.progress, 1.0);
    });
  });

  group('SpacedReview', () {
    test('a miss steps back one stage, never below zero', () {
      expect(SpacedReview.stageAfter(3, correct: false), 2);
      expect(SpacedReview.stageAfter(0, correct: false), 0);
    });

    test('a correct review advances and stops at the last step', () {
      expect(SpacedReview.stageAfter(0, correct: true), 1);
      expect(SpacedReview.stageAfter(SpacedReview.steps.length - 1, correct: true), SpacedReview.steps.length - 1);
    });

    test('due dates are whole days from the review day', () {
      expect(SpacedReview.nextDue(DateTime(2026, 1, 1, 23, 59), 2), DateTime(2026, 1, 8));
    });
  });

  group('goldZakat', () {
    test('below the nisab nothing is due', () {
      final r = goldZakat(grams: 80, karat: 24, pricePerGram: 4000);
      expect(r.reachesNisab, isFalse);
      expect(r.dueGrams, 0.0);
    });

    test('purity is weighed against the nisab', () {
      final r = goldZakat(grams: 100, karat: 21);
      expect(r.pureGrams, 87.5);
      expect(r.reachesNisab, isTrue);
      expect(r.dueGrams, closeTo(2.5, 1e-9));
      expect(r.dueValue, isNull);
    });
  });

  test('pickWithoutRepeat avoids the recent picks', () {
    final recent = [0, 1, 2];
    final picked = pickWithoutRepeat(10, recent, seed: 0);
    expect(recent.contains(picked), isFalse);
  });

  test('daypartOf follows the clock boundaries', () {
    expect(daypartOf(DateTime(2026, 1, 1, 4, 59)), Daypart.night);
    expect(daypartOf(DateTime(2026, 1, 1, 5)), Daypart.dawn);
    expect(daypartOf(DateTime(2026, 1, 1, 8)), Daypart.morning);
    expect(daypartOf(DateTime(2026, 1, 1, 12)), Daypart.noon);
    expect(daypartOf(DateTime(2026, 1, 1, 15)), Daypart.afternoon);
    expect(daypartOf(DateTime(2026, 1, 1, 18)), Daypart.evening);
    expect(daypartOf(DateTime(2026, 1, 1, 22)), Daypart.night);
  });

  test('dateKey pads to a sortable key', () {
    expect(dateKey(DateTime(2026, 3, 7)), '2026-03-07');
  });

  test('cash zakat follows the gold nisab', () {
    final below = cashZakat(savings: 100000, pricePerGram24k: 4000);
    expect(below.reachesNisab, isFalse);
    expect(below.due, 0);
    final above = cashZakat(savings: 400000, pricePerGram24k: 4000);
    expect(above.reachesNisab, isTrue);
    expect(above.due, 10000);
    expect(cashZakat(savings: 1000, pricePerGram24k: 0).reachesNisab, isFalse);
  });
}
