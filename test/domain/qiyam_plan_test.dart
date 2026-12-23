import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/qiyam_plan.dart';

void main() {
  final surahs = (jsonDecode(File('assets/content/quran.json').readAsStringSync()) as Map)['surahs'] as List;
  final counts = [for (final s in surahs) ((s as Map)['ayahs'] as List).length];

  test('every target and rak\'ah count gives a plan that reaches the target', () {
    for (final verses in [10, 100, 500, 1000]) {
      for (final rakaat in [1, 2, 4, 8, 11]) {
        for (var night = 0; night < 30; night++) {
          final plan = planQiyam(counts: counts, rakaat: rakaat, verses: verses, night: night);
          expect(plan.rakaat.length, rakaat);
          final target = verses < rakaat ? rakaat : verses;
          expect(plan.verses >= target, isTrue);
          expect(plan.verses <= target * 1.3 + 4 || verses == 1000, isTrue, reason: '$target got ${plan.verses}');
          for (final r in plan.rakaat) {
            expect(r, isNotEmpty);
            for (final p in r) {
              expect(p.surah, inInclusiveRange(2, 114));
              expect(p.from, greaterThanOrEqualTo(1));
              expect(p.to, lessThanOrEqualTo(counts[p.surah - 1]));
            }
          }
        }
      }
    }
  });

  test('the reading changes from night to night', () {
    final plans = {
      for (var night = 0; night < 7; night++)
        planQiyam(counts: counts, rakaat: 2, verses: 100, night: night).first.surah,
    };
    expect(plans.length, greaterThan(3));
  });

  test('standing follows the nights marked and the visits', () {
    final now = DateTime(2027, 1, 10, 21);
    expect(QiyamStanding.of(now: now, prayed: const [], visits: const []).mood, QiyamMood.start);
    expect(
      QiyamStanding.of(now: now, prayed: const [], visits: [DateTime(2027, 1, 9, 22)]).mood,
      QiyamMood.meantToYesterday,
    );
    final streak = QiyamStanding.of(
      now: now,
      prayed: [(DateTime(2027, 1, 10, 3), 4), (DateTime(2027, 1, 9, 2), 2), (DateTime(2027, 1, 7, 23), 2)],
      visits: const [],
    );
    expect(streak.mood, QiyamMood.prayedLastNight);
    expect(streak.streak, 3);
    expect(streak.suggestedRakaat, 8);
    expect(
      QiyamStanding.of(now: now, prayed: [(DateTime(2027, 1, 6, 2), 2)], visits: const []).mood,
      QiyamMood.slipped,
    );
    expect(QiyamStanding.of(now: now, prayed: [(DateTime(2026, 12, 20, 2), 2)], visits: const []).mood, QiyamMood.away);
  });
}
