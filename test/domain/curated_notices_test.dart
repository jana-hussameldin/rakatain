import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/domain/curated_notices.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

void main() {
  PrayerDay day(DateTime d) => PrayerDay(
    date: d,
    fajr: DateTime(d.year, d.month, d.day, 5, 10),
    sunrise: DateTime(d.year, d.month, d.day, 6, 40),
    dhuhr: DateTime(d.year, d.month, d.day, 11, 55),
    asr: DateTime(d.year, d.month, d.day, 14, 45),
    maghrib: DateTime(d.year, d.month, d.day, 17, 0),
    isha: DateTime(d.year, d.month, d.day, 18, 20),
  );

  List<CompanionNotice> usual(DateTime d) => [
    CompanionNotice(
      at: DateTime(d.year, d.month, d.day, 7, 5),
      slot: 'morning',
      title: 'm',
      body: 'morning',
      route: '/a',
    ),
    CompanionNotice(
      at: DateTime(d.year, d.month, d.day, 10),
      slot: 'dhikr',
      title: 'd',
      body: 'subhan',
      route: '/tasbih',
    ),
    CompanionNotice(
      at: DateTime(d.year, d.month, d.day, 20, 30),
      slot: 'sleep',
      title: 's',
      body: 'sleep',
      route: '/b',
    ),
  ];

  List<CompanionNotice> apply(DateTime d, List<CuratedNotice> c) =>
      applyCurated(usual(d), c, times: day(d), nightThird: DateTime(d.year, d.month, d.day + 1, 2), defaultTitle: 't');

  CuratedNotice notice(
    String id, {
    CuratedSlot slot = CuratedSlot.midday,
    CuratedMode mode = CuratedMode.replace,
    int every = 1,
    int? hijri,
    DateTime? from,
    DateTime? until,
    bool active = true,
  }) => CuratedNotice(
    id: id,
    slot: slot,
    mode: mode,
    body: 'body $id',
    everyDays: every,
    hijriMonth: hijri,
    startsOn: from,
    endsOn: until,
    active: active,
  );

  final d0 = DateTime(2027, 1, 10);

  test('a replacement takes the usual notice place and time', () {
    final out = apply(d0, [notice('a')]);
    expect(out.length, 3);
    final mid = out.firstWhere((n) => n.at.hour == 10);
    expect(mid.body, 'body a');
    expect(mid.slot, 'curated');
    expect(mid.route, '/tasbih');
  });

  test('two replacements at one moment take turns day by day', () {
    final list = [notice('a'), notice('b')];
    final bodies = [
      for (var i = 0; i < 4; i++) apply(d0.add(Duration(days: i)), list).firstWhere((n) => n.at.hour == 10).body,
    ];
    expect(bodies.toSet(), {'body a', 'body b'});
    for (var i = 1; i < 4; i++) {
      expect(bodies[i] == bodies[i - 1], isFalse);
    }
  });

  test('an added notice comes beside the usual one', () {
    final out = apply(d0, [notice('a', mode: CuratedMode.add)]);
    expect(out.length, 4);
    expect(out.where((n) => n.body == 'subhan'), hasLength(1));
    expect(out.where((n) => n.body == 'body a'), hasLength(1));
  });

  test('at most one replacement and one addition per moment', () {
    final list = [
      for (var i = 0; i < 5; i++) notice('r$i'),
      for (var i = 0; i < 5; i++) notice('x$i', mode: CuratedMode.add),
    ];
    expect(apply(d0, list).length, 4);
  });

  test('skip holds the usual notice back', () {
    final out = apply(d0, [
      CuratedNotice(id: 's', slot: CuratedSlot.night, mode: CuratedMode.skip, body: '', everyDays: 1),
    ]);
    expect(out.where((n) => n.body == 'sleep'), isEmpty);
    expect(out.length, 2);
  });

  test('a moment with no usual notice gets its default time', () {
    final out = apply(d0, [notice('a', slot: CuratedSlot.lastThird)]);
    expect(out.last.at, DateTime(2027, 1, 11, 2));
  });

  test('every 14 days lands once in each two weeks', () {
    final c = notice('a', every: 14);
    final hits = [
      for (var i = 0; i < 28; i++)
        if (c.dueOn(d0.add(Duration(days: i)))) i,
    ];
    expect(hits.length, 2);
    expect(hits[1] - hits[0], 14);
  });

  test('a hijri month window holds only inside that month', () {
    final c = notice('a', hijri: 7);
    for (var i = 0; i < 400; i += 3) {
      final date = d0.add(Duration(days: i));
      expect(c.coversDate(date), HijriDate.fromGregorian(date).month == 7);
    }
  });

  test('a date window is inclusive and inactive notices never go out', () {
    final c = notice('a', from: DateTime(2027, 1, 10), until: DateTime(2027, 1, 12));
    expect(c.coversDate(DateTime(2027, 1, 9, 23)), isFalse);
    expect(c.coversDate(DateTime(2027, 1, 10, 0, 1)), isTrue);
    expect(c.coversDate(DateTime(2027, 1, 12, 23)), isTrue);
    expect(c.coversDate(DateTime(2027, 1, 13)), isFalse);
    expect(notice('b', active: false).coversDate(d0), isFalse);
  });

  test('rows round-trip and unreadable rows are dropped', () {
    final c = notice('a', mode: CuratedMode.add, hijri: 9, every: 7);
    final back = CuratedNotice.fromJson(c.toJson().cast<String, dynamic>())!;
    expect(back.toJson(), c.toJson());
    expect(CuratedNotice.fromJson({'id': 'x', 'slot': 'nowhere', 'body': 'b'}), isNull);
    expect(CuratedNotice.fromJson({'id': 'x', 'slot': 'night', 'mode': 'add', 'body': '  '}), isNull);
  });
}
