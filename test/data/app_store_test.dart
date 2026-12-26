import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/planning.dart';

import '../support/memory_db.dart';

void main() {
  late MemoryDb db;
  late AppStore store;
  var today = DateTime(2026, 12, 6, 9);

  setUp(() {
    db = MemoryDb();
    today = DateTime(2026, 12, 6, 9);
    store = AppStore(db, clock: () => today);
  });

  group('settings', () {
    test('flags round-trip and fall back when unset', () async {
      expect(await store.flag('onboarded'), isFalse);
      expect(await store.flag('missing', fallback: true), isTrue);
      await store.setFlag('onboarded', true);
      expect(await store.flag('onboarded'), isTrue);
    });
  });

  group('habits', () {
    test('a day holds one state: excusing a done day replaces it', () async {
      final run = await store.startHabit(title: 'Mulk');
      await store.markHabit(run, today, 'done');
      await store.markHabit(run, today, 'excused');
      final p = await store.habitProgress(run);
      expect(p.isDone(today), isFalse);
      expect(p.isExcused(today), isTrue);
      expect(db.count('habit_days'), 1);
    });

    test('counted habits keep the amount per day', () async {
      final run = await store.startHabit(title: 'Salawat', unit: 'count', target: 1000, days: 7);
      await store.markHabit(run, today, 'progress', count: 330);
      final p = await store.habitProgress(run);
      expect(p.countOn(today), 330);
      expect(p.day, 0);
      expect(p.target, 7);
    });

    test('starting a habit stops the previous active one', () async {
      final first = await store.startHabit(title: 'One');
      final second = await store.startHabit(title: 'Two');
      expect((await store.activeHabit())?.id, second);
      expect(first == second, isFalse);
    });

    test('clearing a day removes it', () async {
      final run = await store.startHabit(title: 'Mulk');
      await store.markHabit(run, today, 'done');
      await store.clearHabitDay(run, today);
      expect((await store.habitProgress(run)).isDone(today), isFalse);
    });
  });

  group('prayers', () {
    test('one record per prayer per day; the latest state wins', () async {
      await store.logPrayer('p1', today, 0, PrayerState.late);
      await store.logPrayer('p1', today, 0, PrayerState.onTime);
      final logs = await store.prayerLogs(today, today);
      expect(logs, {'2026-12-06:0': PrayerState.onTime});
      expect(await store.fajrCount(), 1);
    });

    test('the range query includes both ends', () async {
      await store.logPrayer('p1', DateTime(2026, 12, 1), 1, PrayerState.onTime);
      await store.logPrayer('p1', DateTime(2026, 12, 7), 1, PrayerState.onTime);
      await store.logPrayer('p1', DateTime(2026, 12, 8), 1, PrayerState.onTime);
      expect((await store.prayerLogs(DateTime(2026, 12, 1), DateTime(2026, 12, 7))).length, 2);
    });
  });

  group('khatma', () {
    test('it advances only forward and never past the last page', () async {
      await store.startKhatma(30);
      await store.markKhatmaUpTo(12);
      await store.markKhatmaUpTo(5);
      expect((await store.khatma())!.pagesRead, 12);
      await store.markKhatmaUpTo(900);
      expect((await store.khatma())!.pagesRead, 604);
    });

    test('marking without a khatma does nothing', () async {
      await store.markKhatmaUpTo(10);
      expect(await store.khatma(), isNull);
    });

    test('reading elsewhere is logged for progress but leaves the khatma alone', () async {
      await store.startKhatma(30);
      await store.logPagesRead(8);
      expect((await store.khatma())!.pagesRead, 0);
      expect(await store.eventTotal('page_read', DateTime(2026, 12, 1)), 8);
    });

    test("today's share follows the plan", () async {
      await store.startKhatma(30);
      final plan = (await store.khatma())!;
      expect(plan.pagesToday(today), KhatmaPlan(startedOn: today, totalDays: 30, pagesRead: 0).pagesToday(today));
    });
  });

  group('reading place', () {
    test('saving overwrites the single current position', () async {
      await store.saveReadPosition(1, 1, 1);
      await store.saveReadPosition(67, 1, 562);
      final pos = await store.readPosition();
      expect([pos!['surah'], pos['ayah'], pos['page']], [67, 1, 562]);
      expect(db.count('read_positions'), 1);
    });
  });

  group('bookmarks', () {
    test('toggle adds then removes', () async {
      await store.toggleBookmark(2, 255);
      expect(await store.isBookmarked(2, 255), isTrue);
      await store.toggleBookmark(2, 255);
      expect(await store.isBookmarked(2, 255), isFalse);
    });
  });

  group('private duas', () {
    test('answering moves a dua from waiting to answered', () async {
      await store.addPrivateDua('Guidance for my family');
      final open = await store.privateDuas('open');
      expect(open, hasLength(1));
      await store.answerPrivateDua(open.single);
      expect(await store.privateDuas('open'), isEmpty);
      expect(await store.privateDuas('answered'), hasLength(1));
    });
  });

  group('signing in after using the app without an account', () {
    test("the device's profile is folded into the account's own", () async {
      final guest = await store.saveAdult(name: 'Guest');
      await store.logPrayer(guest.id, today, 0, PrayerState.onTime);
      await store.logPrayer(guest.id, today, 1, PrayerState.late);
      await store.applyRemote('profiles', {'id': 'acct', 'kind': 'adult', 'name': 'Jana', 'updated_at': 1});
      await store.applyRemote('prayer_logs', {
        'id': 'acct:${dateKey(today)}:0',
        'profile_id': 'acct',
        'date': dateKey(today),
        'prayer': 0,
        'state': PrayerState.excused.name,
        'updated_at': 1,
      });

      await store.foldAdultInto(guest.id);

      final adults = (await store.profiles()).where((p) => !p.isChild).toList();
      expect(adults.map((p) => p.name).toList(), ['Jana']);
      final logs = await store.prayerLogs(today, today);
      expect(logs['${dateKey(today)}:0'], PrayerState.excused);
      expect(logs['${dateKey(today)}:1'], PrayerState.late);
      expect(db.count('prayer_logs'), 2);
    });

    test('with no profile on the account, the device profile is kept as it is', () async {
      final guest = await store.saveAdult(name: 'Guest');
      await store.foldAdultInto(guest.id);
      expect((await store.profiles()).single.name, 'Guest');
    });
  });
}
