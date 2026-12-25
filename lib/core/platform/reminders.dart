import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/content/library_content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/curated_notices_store.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/domain/curated_notices.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/l10n/gen/app_localizations.dart';

/// Notification ids are grouped in ranges so each group can be re-planned alone.
abstract final class NoticeIds {
  static const adhan = 1000;
  static const afterPrayer = 1100;
  static const wudu = 1200;
  static const pending = 1300;
  static const fajrAlarm = 2000;
  static const qiyamAlarm = 2100;
  static const suhoorAlarm = 2200;
  static const name = 3000;
  static const hifz = 3100;
  static const wird = 3200;
  static const custom = 3300;
  static const habit = 3400;
  static const followUp = 3500;
  static const dua = 3600;
  static const verse = 3700;
  static const broadcast = 3950;
  static const missed = 3960;
  static const comeback = 3970;
  static const qada = 3800;
  static const companion = 4000;
  static const countdown = 4500;
  static const focus = 4600;
  static const duaIqama = 4700;
  static const dhikr = 4800;
  static const shortRead = 4850;
  static const shortHifz = 4870;
}

/// Which reminders run, and their defaults. Only the essentials start on;
/// everything else stays off until the reader turns it on.
abstract final class NoticePrefs {
  static const defaults = {
    'notice_before': true,
    'notice_dua_iqama': true,
    'dhikr_2h': true,
    'notice_adhan': false,
    'notice_after': false,
    'notice_pending': false,
    'prayer_countdown': false,
    'daily_name': false,
    'daily_verse': false,
    'wird_hourly': false,
    'companion': false,
    'missed_nudge': false,
    'habit_notice': false,
    'short_read': false,
    'short_hifz': false,
  };

  /// Raised when the defaults change in a way every install must take once.
  static const version = '2';
}

/// Plans every local reminder from the settings. Everything here runs on the
/// device; iOS keeps only 64 pending notifications, so prayers plan three days.
class Reminders {
  Reminders({
    required this.store,
    required this.content,
    required this.notifications,
    required this.alarms,
    Future<LibraryContent> Function()? library,
    Future<String> Function()? companion,
  }) : _library = library ?? (() => LibraryContent.load(rootBundle)),
       _companionSource = companion ?? (() => rootBundle.loadString('assets/content/companion.json'));

  final AppStore store;
  final AppContent content;
  final NotificationService notifications;
  final AlarmService alarms;
  final Future<LibraryContent> Function() _library;
  final Future<String> Function() _companionSource;
  CompanionPlanner? _planner;

  static const _adhanDays = 3;
  static const _afterPrayerDays = 2;
  static const afterPrayerDelay = Duration(minutes: 25);
  static const wuduLead = Duration(minutes: 5);
  static const pendingLead = Duration(minutes: 30);

  /// Prayer nudges plan only this far ahead: iOS keeps 64 pending notices,
  /// and every launch plans the next stretch.
  static const _nudgeWindow = Duration(hours: 30);

  /// How long the app may stay closed before a nudge to come back and read,
  /// and the waking hours such a nudge may land in.
  static const comebackAfter = Duration(hours: 2);
  static const _comebackFrom = 8;
  static const _comebackUntil = 22;

  /// A habit with no reminder time of its own is recalled at midday.
  static const _habitDefaultMinutes = 13 * 60 + 30;

  /// iOS keeps 64 pending notifications. Prayers take 15 and the companion
  /// about 20 over two days, so daily lines plan four days and weekly ones three.
  static const _companionDays = 2;
  static const _dailyDays = 4;
  static const _shortDays = 3;
  static const _hadithLength = 220;
  static const fajrAttempts = [0, 5, 12, 22, 57];

  /// Rebuilds every scheduled reminder.
  ///
  /// Each group is planned on its own: a refusal or a plugin error in one
  /// group must not stop the ones after it. Before, a single throw - an
  /// ungranted exact-alarm permission was the common one - aborted the rest of
  /// the plan, so the adhan might be planned and everything after it silently
  /// left unscheduled.
  Future<bool> _on(String key) => store.flag(key, fallback: NoticePrefs.defaults[key] ?? false);

  /// Puts every install on the essentials once, after readers found the old
  /// defaults sent far too much. Choices made after this are kept.
  Future<void> _adoptDefaults() async {
    if (await store.setting('notice_prefs') == NoticePrefs.version) return;
    for (final entry in NoticePrefs.defaults.entries) {
      await store.setFlag(entry.key, entry.value);
    }
    await store.setSetting('notice_prefs', NoticePrefs.version);
  }

  Future<void> replanAll(PrayerSchedule schedule, AppLocalizations l) async {
    await _adoptDefaults();
    final steps = <Future<void> Function()>[
      () => planAdhan(schedule, l),
      () => planCountdown(schedule, l),
      () => planAfterPrayer(schedule, l),
      () => planPrayerNudges(schedule, l),
      () => planDuaIqama(schedule, l),
      planDhikr,
      () => planShortSurahs(l),
      () => planFajrAlarm(schedule, l),
      () => planQiyam(schedule, l),
      () => planDailyName(l),
      () => planDailyVerse(l),
      () => planQada(l),
      () => planHabit(l),
      () => planMissedDay(l),
      cancelComeback,
      () => planCompanion(schedule),
      planWird,
      () => planCustom(l),
    ];
    for (final step in steps) {
      try {
        await step();
      } on Exception catch (e) {
        debugPrint('Reminder planning step failed: ${e.runtimeType}');
      }
    }
  }

  static const _wirdFrom = 9;
  static const _wirdUntil = 22;

  /// With a khatma under way, each hour of the day carries the next pages of
  /// today's portion until it is read; at ten at night, a word on how the
  /// day went. Only pages actually read in the khatma session count, so the
  /// plan is redrawn whenever a reading session ends.
  Future<void> planWird() async {
    await notifications.cancelRange(NoticeIds.wird, NoticeIds.wird + 19);
    if (!await _on('wird_hourly')) return;
    final plan = await store.khatma();
    if (plan == null || plan.pagesRead >= plan.totalPages) return;
    final now = store.now;
    final today = dateKey(now);

    // Today's target is fixed at the day's first look, so reading during the
    // day shrinks what is left rather than the target itself.
    final saved = (await store.setting('wird_today'))?.split(':');
    late final int startPage;
    late final int target;
    if (saved != null && saved.length == 3 && saved[0] == today) {
      startPage = int.parse(saved[1]);
      target = int.parse(saved[2]);
    } else {
      startPage = plan.pagesRead;
      target = math.min(plan.totalPages, plan.pagesRead + plan.pagesToday(now));
      await store.setSetting('wird_today', '$today:$startPage:$target');
    }

    final planner = await _companion();
    final quran = content.quran;
    final night = DateTime(now.year, now.month, now.day, _wirdUntil);
    final left = target - plan.pagesRead;
    if (left <= 0) {
      final read = plan.pagesRead - startPage;
      if (read > 0 && night.isAfter(now)) {
        await _schedule(
          LocalNotice(
            id: NoticeIds.wird + 19,
            at: night,
            title: planner.wird('doneTitle', const {}),
            body: planner.wird('doneBody', {'pages': toArabicDigits(read)}),
            channel: 'daily',
            payload: '/khatma',
          ),
        );
      }
      return;
    }

    final hours = [
      for (var h = math.max(_wirdFrom, now.hour + 1); h < _wirdUntil; h++) DateTime(now.year, now.month, now.day, h),
    ];
    final perHour = hours.isEmpty ? left : (left / hours.length).ceil();
    var page = plan.pagesRead + 1;
    for (final (i, at) in hours.indexed) {
      if (page > target) break;
      final last = math.min(target, page + perHour - 1);
      final from = quran.pageStart(page);
      final to = quran.ayahsOnPage(last).last;
      final opening = forSystemFont(quran.ayah(from.surah, from.ayah)).split(' ').take(8).join(' ');
      await _schedule(
        LocalNotice(
          id: NoticeIds.wird + i,
          at: at,
          title: planner.wird('hourTitle', {'page': toArabicDigits(page)}),
          body: planner.wird('hourBody', {
            'from': '${quran.surah(from.surah).name} ${toArabicDigits(from.ayah)}',
            'to': '${quran.surah(to.surah).name} ${toArabicDigits(to.ayah)}',
            'left': toArabicDigits(target - page + 1),
            'start': opening,
          }),
          channel: 'daily',
          payload: '/mushaf?page=$page&khatma=1',
        ),
      );
      page = last + 1;
    }
    if (night.isAfter(now)) {
      await _schedule(
        LocalNotice(
          id: NoticeIds.wird + 19,
          at: night,
          title: planner.wird('leftTitle', {'left': toArabicDigits(left)}),
          body: planner.wird('leftBody', {'page': toArabicDigits(plan.pagesRead + 1)}),
          channel: 'daily',
          payload: '/mushaf?page=${plan.pagesRead + 1}&khatma=1',
        ),
      );
    }
  }

  /// Every reminder opens with the reader's first name, so it reads as a
  /// message to them rather than a broadcast.
  Future<void> _schedule(LocalNotice notice) async {
    final name = (await store.adultProfile())?.name?.trim().split(RegExp(r'\s+')).first ?? '';
    if (name.isEmpty || notice.title.startsWith(name)) return notifications.schedule(notice);
    return notifications.schedule(
      LocalNotice(
        id: notice.id,
        at: notice.at,
        title: '$name، ${notice.title}',
        body: notice.body,
        channel: notice.channel,
        payload: notice.payload,
        actions: notice.actions,
        fullSound: notice.fullSound,
      ),
    );
  }

  Future<CompanionPlanner> _companion() async {
    final cached = _planner;
    if (cached != null) return cached;
    final sound = [
      for (final h in content.hadith.values)
        if (!(h.grade ?? '').contains('\u0636\u0639\u064A\u0641') && h.text.length <= _hadithLength) h,
    ];
    CompanionHadith? lookup(String id) {
      final h = content.hadith[id];
      if (h == null || (h.grade ?? '').contains('\u0636\u0639\u064A\u0641')) return null;
      return CompanionHadith(h.text, h.sources.first);
    }

    final facts = <int, Map<String, dynamic>>{};
    try {
      for (final f in jsonDecode(await rootBundle.loadString('assets/content/surah_facts.json')) as List) {
        facts[(f as Map<String, dynamic>)['n'] as int] = f;
      }
    } on Object {
      // Without the facts the surah reminder still names the surah and its length.
    }

    return _planner = CompanionPlanner(
      content: jsonDecode(await _companionSource()) as Map<String, dynamic>,
      hadith: lookup,
      hadithOfDay: (n) {
        final h = sound[n % sound.length];
        return CompanionHadith(h.text, h.sources.first);
      },
      surahName: (n) => content.quran.surah(n).name,
      surahWords: (n) => content.quran.surah(n).ayahs.join(' ').split(' ').length,
      ayahText: (s, a) => forSystemFont(content.quran.ayah(s, a)),
      surahFacts: (n) {
        final f = facts[n];
        final virtues = (f?['virtues'] as List?)?.cast<String>() ?? const <String>[];
        return SurahFacts(
          letters: _letters(content.quran.surah(n).ayahs),
          theme: f?['theme'] as String?,
          virtue: virtues.isEmpty ? null : virtues.first,
        );
      },
    );
  }

  static final _letter = RegExp('[\u0621-\u063A\u0641-\u064A\u0671]');

  /// Letters as written in the mushaf, without vowel marks or signs.
  static int _letters(List<String> ayahs) => ayahs.fold(0, (sum, a) => sum + _letter.allMatches(a).length);

  /// The reader's open duas, quoted at the moments a dua is most hoped to be
  /// answered, unless they asked to keep them off the lock screen.
  Future<List<String>> _duasForNotices() async {
    if (!await store.flag('dua_in_notice', fallback: true)) return const [];
    return [for (final row in await store.privateDuas('open')) row['body']! as String];
  }

  /// The day-long companion: adhkar, a dhikr to repeat, a surah, a hadith,
  /// Friday's hours and the last third of the night, about three hours apart.
  Future<void> planCompanion(PrayerSchedule schedule) async {
    await notifications.cancelRange(NoticeIds.companion, NoticeIds.companion + 39);
    if (!await _on('companion')) return;
    final now = store.now;
    for (var d = 0; d < _companionDays; d++) {
      final notices = await companionDay(schedule, now.add(Duration(days: d)));
      for (final (i, notice) in notices.take(_companionPerDay).indexed) {
        if (notice.at.isBefore(now)) continue;
        await _schedule(
          LocalNotice(
            id: NoticeIds.companion + d * 20 + i,
            at: notice.at,
            title: notice.title,
            body: notice.body,
            channel: 'daily',
            payload: notice.route,
          ),
        );
      }
    }
  }

  /// Ids are set aside for this many companion notices a day.
  static const _companionPerDay = 20;

  /// The companion notices of [date], with the ones the admin added laid over
  /// them, as [planCompanion] schedules them.
  Future<List<CompanionNotice>> companionDay(PrayerSchedule schedule, DateTime date) async {
    final planner = await _companion();
    final duas = await _duasForNotices();
    final night = await store.flag('night_third', fallback: true);
    final times = schedule.day(date);
    final nightThird = schedule.lastThirdStart(date);
    final plan = await _applyMix(planner.day(times, nightThird: nightThird, duas: duas, night: night), date, planner);
    return applyCurated(
      plan,
      await curatedNotices(store),
      times: times,
      nightThird: nightThird,
      defaultTitle: planner.curatedTitle(CompanionPlanner.dayNumber(date)),
    );
  }

  /// The kinds a reader can choose for the day's reminders instead of the
  /// app's own mix: 'default' keeps the app's notice at that moment.
  static const mixKinds = ['default', 'hadith', 'dhikr', 'ordered', 'wird', 'surah'];

  /// The reader's choice of what the day's reminders carry. The moments stay
  /// the app's; what each one says comes from the chosen kinds in turn. Verses
  /// in order continue from where the previous day stopped, so none is skipped
  /// however many reminders a day holds.
  Future<List<CompanionNotice>> _applyMix(List<CompanionNotice> plan, DateTime date, CompanionPlanner planner) async {
    final mix = await store.jsonSetting('notice_mix');
    final kinds = [
      for (final k in (mix['kinds'] as List? ?? const []).cast<String>())
        if (mixKinds.contains(k)) k,
    ];
    if (kinds.isEmpty || plan.isEmpty || (kinds.length == 1 && kinds.first == 'default')) return plan;
    final quran = content.quran;
    final n = CompanionPlanner.dayNumber(date);
    final dayKey = dateKey(date);
    final surah = ((mix['surah'] as int?) ?? 67).clamp(1, 114);

    // Where each running sequence starts today: kept per day, so planning the
    // same day again gives the same verses and tomorrow carries on after them.
    // Kept apart from the reader's choice, so planning (which runs while the
    // choice is being changed) never writes an older choice back over it.
    final seqSaved = await store.jsonSetting('notice_mix_seq');
    final seq = seqSaved['reset'] == mix['reset']
        ? Map<String, dynamic>.of(seqSaved.cast<String, dynamic>())
        : <String, dynamic>{};
    seq.remove('reset');
    Map<String, dynamic> startOf() {
      if (seq[dayKey] case final Map<String, dynamic> today) return today;
      final before = seq.keys.where((k) => k.compareTo(dayKey) < 0).toList()..sort();
      if (before.isEmpty) return {'ordered': (mix['orderedFrom'] as int?) ?? 1, 'surah': 1};
      final prev = seq[before.last] as Map<String, dynamic>;
      return {
        'ordered': (prev['ordered'] as int) + (prev['orderedUsed'] as int? ?? 0),
        'surah': (prev['surah'] as int) + (prev['surahUsed'] as int? ?? 0),
      };
    }

    final start = startOf();
    final position = await store.readPosition();
    final wirdFrom = position == null
        ? 1
        : quran.absolute(position['surah'] as int? ?? 1, position['ayah'] as int? ?? 1) +
              (dayKey == dateKey(store.now) ? 0 : (plan.length / kinds.length).ceil());
    final used = <String, int>{};
    const total = QuranData.totalAyahs;

    String clip(String text) => text.length <= 320 ? text : '${text.substring(0, 320)}…';
    CompanionNotice verse(CompanionNotice at, String kind, int absolute) {
      final pos = quran.fromAbsolute(((absolute - 1) % total) + 1);
      final name = quran.surah(pos.surah).name;
      return CompanionNotice(
        at: at.at,
        slot: at.slot,
        title: planner.mixTitle(kind, n + at.at.hour, surah: quran.surah(surah).name),
        body: '﴿${clip(quran.ayah(pos.surah, pos.ayah))}﴾\n$name · ${toArabicDigits(pos.ayah)}',
        route: '/explain/ayah?s=${pos.surah}&a=${pos.ayah}',
      );
    }

    final out = <CompanionNotice>[];
    for (final (i, notice) in plan.indexed) {
      final kind = kinds[(i + n) % kinds.length];
      final k = used[kind] ?? 0;
      used[kind] = k + 1;
      switch (kind) {
        case 'hadith':
          final h = planner.hadithOfDay(n * 7 + k);
          out.add(
            CompanionNotice(
              at: notice.at,
              slot: notice.slot,
              title: planner.mixTitle(kind, n + k),
              body: '«${h.text}»\n(${h.source})',
              route: '/explain/hadith?src=${Uri.encodeComponent(h.source)}&text=${Uri.encodeComponent(h.text)}',
            ),
          );
        case 'dhikr':
          final all = planner.dhikrs;
          final d = all[(n * 5 + k) % all.length];
          out.add(
            CompanionNotice(
              at: notice.at,
              slot: notice.slot,
              title: planner.mixTitle(kind, n + k),
              body: '${d['text']}\n${d['virtue']} (${d['src']})',
              route: '/tasbih',
            ),
          );
        case 'ordered':
          out.add(verse(notice, kind, (start['ordered'] as int) + k));
        case 'wird':
          out.add(verse(notice, kind, wirdFrom + k));
        case 'surah':
          final count = quran.surah(surah).count;
          final ayah = (((start['surah'] as int) - 1 + k) % count) + 1;
          out.add(verse(notice, kind, quran.absolute(surah, ayah)));
        default:
          out.add(notice);
      }
    }

    seq[dayKey] = {...start, 'orderedUsed': used['ordered'] ?? 0, 'surahUsed': used['surah'] ?? 0};
    final keep = seq.keys.toList()..sort();
    for (final old in keep.take(math.max(0, keep.length - 5))) {
      seq.remove(old);
    }
    await store.setJsonSetting('notice_mix_seq', {...seq, 'reset': mix['reset']});
    return out;
  }

  /// Opening the app pushes this forward, so it only arrives on a day the
  /// reader did not open it: one gentle evening line and a verse on remembrance.
  Future<void> planMissedDay(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.missed, NoticeIds.missed + 2);
    if (!await _on('missed_nudge')) return;
    const verses = [(13, 28, 0, null), (2, 152, 0, null), (57, 16, 0, 9), (33, 41, 0, null)];
    final now = store.now;
    for (var d = 1; d <= 2; d++) {
      final date = now.add(Duration(days: d));
      final (s, a, from, until) = verses[(date.difference(DateTime(2026)).inDays) % verses.length];
      await _schedule(
        LocalNotice(
          id: NoticeIds.missed + d,
          at: DateTime(date.year, date.month, date.day, 20, 30),
          title: l.noticeMissedTitle,
          body: '${content.quran.slice(s, a, from, until)} ﴿${content.quran.surah(s).name} $a﴾',
          channel: 'daily',
          payload: '/home',
        ),
      );
    }
  }

  /// Called whenever the app is left. Coming back cancels it through
  /// [cancelComeback], so it only arrives after a real absence.
  Future<void> planComeback() async {
    await cancelComeback();
    if (!await _on('missed_nudge')) return;
    final at = store.now.add(comebackAfter);
    if (at.hour < _comebackFrom || at.hour >= _comebackUntil) return;
    final planner = await _companion();
    final (title, body, route) = planner.comeback(CompanionPlanner.dayNumber(at) * 3 + at.hour ~/ 5);
    await _schedule(
      LocalNotice(id: NoticeIds.comeback, at: at, title: title, body: body, channel: 'daily', payload: route),
    );
  }

  Future<void> cancelComeback() => notifications.cancel(NoticeIds.comeback);

  /// Shortly after each prayer: the dhikr the Prophet ﷺ said once he had
  /// finished it, with its source.
  Future<void> planAfterPrayer(PrayerSchedule schedule, AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.afterPrayer, NoticeIds.afterPrayer + 19);
    if (!await store.flag('adhan_enabled', fallback: true) || !await _on('notice_after')) return;
    if (await store.setting('excused_since') != null && await store.flag('excused_quiet')) return;
    final now = store.now;
    final labels = [l.prayerFajr, l.prayerDhuhr, l.prayerAsr, l.prayerMaghrib, l.prayerIsha];
    final planner = await _companion();
    for (var d = 0; d < _afterPrayerDays; d++) {
      final day = schedule.day(now.add(Duration(days: d)));
      for (final prayer in Prayer.values) {
        final at = day.timeOf(prayer).add(afterPrayerDelay);
        if (at.isBefore(now) || at.isAfter(now.add(_nudgeWindow))) continue;
        final (title, body) = planner.afterPrayer(at, prayer.index, labels[prayer.index]);
        await _schedule(
          LocalNotice(
            id: NoticeIds.afterPrayer + d * 10 + prayer.index,
            at: at,
            title: title,
            body: body,
            channel: 'daily',
            payload: '/adhkar/prayer',
          ),
        );
      }
    }
  }

  /// Five minutes before each adhan, a call to make wudu; half an hour before
  /// a prayer's time ends, a reminder if it has not been logged yet.
  Future<void> planPrayerNudges(PrayerSchedule schedule, AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.wudu, NoticeIds.wudu + 19);
    await notifications.cancelRange(NoticeIds.pending, NoticeIds.pending + 19);
    if (!await store.flag('adhan_enabled', fallback: true)) return;
    if (await store.setting('excused_since') != null && await store.flag('excused_quiet')) return;
    final before = await _on('notice_before');
    final pendingOn = await _on('notice_pending');
    if (!before && !pendingOn) return;
    final now = store.now;
    final until = now.add(_nudgeWindow);
    final labels = [l.prayerFajr, l.prayerDhuhr, l.prayerAsr, l.prayerMaghrib, l.prayerIsha];
    final planner = await _companion();
    final logs = await store.prayerLogs(now, now.add(const Duration(days: 1)));
    for (var d = 0; d < 2; d++) {
      final date = now.add(Duration(days: d));
      final day = schedule.day(date);
      for (final prayer in Prayer.values) {
        final wuduAt = day.timeOf(prayer).subtract(wuduLead);
        if (before && wuduAt.isAfter(now) && wuduAt.isBefore(until)) {
          final (title, body) = planner.wudu(wuduAt, prayer.index, labels[prayer.index]);
          await _schedule(
            LocalNotice(
              id: NoticeIds.wudu + d * 10 + prayer.index,
              at: wuduAt,
              title: title,
              body: body,
              channel: 'daily',
              payload: '/prayer/log',
            ),
          );
        }
        // Isha runs until the night is half gone, so it gets no such reminder.
        if (!pendingOn || prayer == Prayer.isha || logs.containsKey('${dateKey(date)}:${prayer.index}')) continue;
        final next = prayer == Prayer.fajr ? null : Prayer.values[prayer.index + 1];
        final end = next == null ? day.sunrise : day.timeOf(next);
        final pendingAt = end.subtract(pendingLead);
        if (!pendingAt.isAfter(now) || !pendingAt.isBefore(until) || !pendingAt.isAfter(day.timeOf(prayer))) continue;
        final (title, body) = planner.pending(
          pendingAt,
          labels[prayer.index],
          next == null ? null : labels[next.index],
        );
        await _schedule(
          LocalNotice(
            id: NoticeIds.pending + d * 10 + prayer.index,
            at: pendingAt,
            title: title,
            body: body,
            channel: 'daily',
            payload: '/prayer/log',
            actions: [NoticeAction('prayed:${prayer.index}', l.actionPrayed)],
          ),
        );
      }
    }
  }

  /// A prayer logged for today needs no "have you prayed it?" reminder.
  Future<void> prayerLogged(DateTime date, int prayer) async {
    if (dateKey(date) != dateKey(store.now)) return;
    await notifications.cancel(NoticeIds.pending + prayer);
  }

  /// A few minutes after each adhan, the time between adhan and iqama, when
  /// a dua is not turned back (Abu Dawud 521).
  static const duaIqamaDelay = Duration(minutes: 3);

  Future<void> planDuaIqama(PrayerSchedule schedule, AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.duaIqama, NoticeIds.duaIqama + 19);
    if (!await store.flag('adhan_enabled', fallback: true) || !await _on('notice_dua_iqama')) return;
    if (await store.setting('excused_since') != null && await store.flag('excused_quiet')) return;
    final now = store.now;
    final until = now.add(_nudgeWindow);
    final labels = [l.prayerFajr, l.prayerDhuhr, l.prayerAsr, l.prayerMaghrib, l.prayerIsha];
    for (var d = 0; d < 2; d++) {
      final day = schedule.day(now.add(Duration(days: d)));
      for (final prayer in Prayer.values) {
        final at = day.timeOf(prayer).add(duaIqamaDelay);
        if (!at.isAfter(now) || !at.isBefore(until)) continue;
        await _schedule(
          LocalNotice(
            id: NoticeIds.duaIqama + d * 10 + prayer.index,
            at: at,
            title: l.duaIqamaTitle,
            body: l.duaIqamaBody(labels[prayer.index]),
            channel: 'daily',
            payload: '/duas',
          ),
        );
      }
    }
  }

  /// The waking hours a two-hourly dhikr may land in: nine in the morning to
  /// nine at night, seven a day.
  static const _dhikrHours = [9, 11, 13, 15, 17, 19, 21];
  static const _dhikrDays = 2;

  /// One sound dhikr every two hours, with its virtue and source; the day
  /// walks through the list so the same one does not come back the same hour.
  Future<void> planDhikr() async {
    await notifications.cancelRange(NoticeIds.dhikr, NoticeIds.dhikr + 19);
    if (!await _on('dhikr_2h')) return;
    final planner = await _companion();
    final list = planner.dhikrs;
    if (list.isEmpty) return;
    final now = store.now;
    for (var d = 0; d < _dhikrDays; d++) {
      final date = DateTime(now.year, now.month, now.day + d);
      final dayIndex = date.difference(DateTime(2026)).inDays;
      for (final (i, hour) in _dhikrHours.indexed) {
        final at = DateTime(date.year, date.month, date.day, hour);
        if (!at.isAfter(now)) continue;
        final n = dayIndex * _dhikrHours.length + i;
        final dhikr = list[n % list.length];
        await _schedule(
          LocalNotice(
            id: NoticeIds.dhikr + d * 10 + i,
            at: at,
            title: planner.mixTitle('dhikr', n),
            body: '${dhikr['text']}\n${dhikr['virtue']} (${dhikr['src']})',
            channel: 'daily',
            payload: '/tasbih',
          ),
        );
      }
    }
  }

  /// Juz Tabarak and Juz Amma: the short surahs offered for a quick read.
  static const _shortFrom = 67;

  /// The memorizing order: from An-Nas back to An-Naba.
  static final _hifzOrder = [for (var s = 114; s >= 78; s--) s];

  /// A short surah to read each evening and one to memorize each morning.
  /// The one to memorize stays for a few days, a day for every six verses,
  /// counted from the day the reminder was turned on.
  Future<void> planShortSurahs(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.shortRead, NoticeIds.shortRead + 9);
    await notifications.cancelRange(NoticeIds.shortHifz, NoticeIds.shortHifz + 9);
    final quran = content.quran;
    final now = store.now;
    final today = DateTime(now.year, now.month, now.day);
    if (await _on('short_read')) {
      final minutes = int.tryParse(await store.setting('short_read_minutes') ?? '') ?? 20 * 60 + 30;
      for (var d = 0; d < _shortDays; d++) {
        final date = DateTime(today.year, today.month, today.day + d);
        final at = date.add(Duration(minutes: minutes));
        if (!at.isAfter(now)) continue;
        final surah = _shortFrom + date.difference(DateTime(2026)).inDays % (115 - _shortFrom);
        await _schedule(
          LocalNotice(
            id: NoticeIds.shortRead + d,
            at: at,
            title: l.shortReadTitle,
            body: l.shortReadBody(quran.surah(surah).name, toArabicDigits(quran.surah(surah).count)),
            channel: 'daily',
            payload: '/mushaf?surah=$surah&visit=1',
          ),
        );
      }
    }
    if (await _on('short_hifz')) {
      var since = DateTime.tryParse(await store.setting('short_hifz_since') ?? '');
      if (since == null) {
        since = today;
        await store.setSetting('short_hifz_since', dateKey(today));
      }
      final minutes = int.tryParse(await store.setting('short_hifz_minutes') ?? '') ?? 9 * 60;
      for (var d = 0; d < _shortDays; d++) {
        final date = DateTime(today.year, today.month, today.day + d);
        final at = date.add(Duration(minutes: minutes));
        if (!at.isAfter(now)) continue;
        final surah = _hifzSurahOn(date.difference(since).inDays);
        await _schedule(
          LocalNotice(
            id: NoticeIds.shortHifz + d,
            at: at,
            title: l.shortHifzTitle,
            body: l.shortHifzBody(quran.surah(surah).name),
            channel: 'daily',
            payload: '/hifz/ayah?surah=$surah&ayah=1',
          ),
        );
      }
    }
  }

  int _hifzSurahOn(int day) {
    var left = day;
    while (true) {
      for (final surah in _hifzOrder) {
        final days = (content.quran.surah(surah).count / 6).ceil().clamp(1, 7);
        if (left < days) return surah;
        left -= days;
      }
    }
  }

  Future<void> planAdhan(PrayerSchedule schedule, AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.adhan, NoticeIds.adhan + 99);
    if (!await store.flag('adhan_enabled', fallback: true) || !await _on('notice_adhan')) return;
    if (await store.setting('excused_since') != null && await store.flag('excused_quiet')) return;
    final now = store.now;
    final labels = [l.prayerFajr, l.prayerDhuhr, l.prayerAsr, l.prayerMaghrib, l.prayerIsha];
    final planner = await _companion();
    final duas = await _duasForNotices();
    final qada = await store.setting('qada_plan');
    final owed = qada == null
        ? const <int>[]
        : ((jsonDecode(qada) as Map<String, dynamic>)['left'] as List).cast<int>();
    for (var d = 0; d < _adhanDays; d++) {
      final day = schedule.day(now.add(Duration(days: d)));
      for (final prayer in Prayer.values) {
        final at = day.timeOf(prayer);
        if (at.isBefore(now)) continue;
        final body = planner.adhanBody(at, prayer.index, duas);
        final missed = prayer.index < owed.length ? owed[prayer.index] : 0;
        await _schedule(
          LocalNotice(
            id: NoticeIds.adhan + d * 10 + prayer.index,
            at: at,
            title: l.noticeAdhanTitle(labels[prayer.index]),
            // Someone making up missed prayers is reminded of one of the same
            // prayer with each adhan.
            body: missed > 0 ? '${l.noticeAdhanQada(labels[prayer.index], toArabicDigits(missed))}\n$body' : body,
            channel: 'adhan',
            fullSound: true,
            payload: '/prayer/log',
            actions: [NoticeAction('prayed:${prayer.index}', l.actionPrayed), NoticeAction('later', l.actionLater)],
          ),
        );
      }
    }
  }

  /// How many prayers ahead the pinned countdown is planned; the planner runs
  /// again on every launch, so two days is enough.
  static const _countdownSteps = 10;

  /// A silent notice pinned to the lock screen and the notification shade:
  /// the next prayer, its time, and the system clock counting down to it. One
  /// is shown now; at each prayer the next one takes its place, and each
  /// removes itself when its prayer comes, so only one is ever showing.
  Future<void> planCountdown(PrayerSchedule schedule, AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.countdown, NoticeIds.countdown + _countdownSteps);
    if (!await _on('prayer_countdown')) return;
    final labels = [l.prayerFajr, l.prayerDhuhr, l.prayerAsr, l.prayerMaghrib, l.prayerIsha];
    final now = store.now;
    final times = [
      for (var d = 0; d < 3; d++)
        for (final prayer in Prayer.values) (prayer, schedule.day(now.add(Duration(days: d))).timeOf(prayer)),
    ]..removeWhere((p) => !p.$2.isAfter(now));
    LocalNotice notice(int step, DateTime from) {
      final (prayer, at) = times[step];
      final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
      final clock = '${toArabicDigits(hour)}:${toArabicDigits(at.minute.toString().padLeft(2, '0'))}';
      return LocalNotice(
        id: NoticeIds.countdown + step,
        at: from,
        title: l.countdownTitle(labels[prayer.index]),
        body: '$clock ${at.hour < 12 ? l.am : l.pm}',
        channel: 'countdown',
        payload: '/worship',
        countdownTo: at,
      );
    }

    if (times.isEmpty) return;
    await notifications.show(notice(0, now));
    for (var step = 1; step < times.length && step <= _countdownSteps; step++) {
      await notifications.schedule(notice(step, times[step - 1].$2));
    }
  }

  Future<void> planFajrAlarm(PrayerSchedule schedule, AppLocalizations l) async {
    for (var i = 0; i < fajrAttempts.length; i++) {
      await alarms.cancel(NoticeIds.fajrAlarm + i);
    }
    await notifications.cancelRange(NoticeIds.fajrAlarm, NoticeIds.fajrAlarm + fajrAttempts.length - 1);
    if (!await store.flag('fajr_alarm', fallback: false)) return;
    final now = store.now;
    var day = schedule.day(now);
    if (day.fajr.isBefore(now)) day = schedule.day(now.add(const Duration(days: 1)));
    final advance = int.tryParse(await store.setting('fajr_advance') ?? '') ?? 0;
    final vibrate = await store.flag('vibrate_only');
    for (var i = 0; i < fajrAttempts.length; i++) {
      final at = day.fajr.add(Duration(minutes: fajrAttempts[i] - advance));
      if (at.isAfter(day.sunrise) || at.isBefore(now)) continue;
      try {
        await alarms.schedule(
          AlarmRequest(
            id: NoticeIds.fajrAlarm + i,
            at: at,
            title: l.noticeFajrTitle,
            body: l.noticeFajrBody,
            vibrateOnly: vibrate,
          ),
        );
      } on Exception {
        // The alarm clock path needs the exact-alarm grant. Without it the
        // Fajr wake-up would simply not exist, so the same minute gets a loud
        // notification instead: it cannot take over the screen, but it rings.
        await _schedule(
          LocalNotice(
            id: NoticeIds.fajrAlarm + i,
            at: at,
            title: l.noticeFajrTitle,
            body: l.noticeFajrBody,
            channel: 'adhan',
            fullSound: true,
            payload: '/prayer/log',
          ),
        );
      }
    }
  }

  Future<void> planQiyam(PrayerSchedule schedule, AppLocalizations l) async {
    await alarms.cancel(NoticeIds.qiyamAlarm);
    final plan = await store.setting('qiyam_plan');
    if (plan == null) return;
    final now = store.now;
    for (var d = 0; d < 7; d++) {
      final night = now.add(Duration(days: d));
      final eligible = switch (plan) {
        'nightly' => true,
        'thu_fri' => night.weekday == DateTime.thursday || night.weekday == DateTime.friday,
        _ => night.weekday == DateTime.thursday,
      };
      final at = schedule.lastThirdStart(night);
      if (eligible && at.isAfter(now)) {
        try {
          await alarms.schedule(
            AlarmRequest(id: NoticeIds.qiyamAlarm, at: at, title: l.noticeQiyamTitle, body: l.noticeQiyamBody),
          );
        } on Exception {
          await _schedule(
            LocalNotice(
              id: NoticeIds.qiyamAlarm,
              at: at,
              title: l.noticeQiyamTitle,
              body: l.noticeQiyamBody,
              channel: 'adhan',
              fullSound: true,
              payload: '/qiyam',
            ),
          );
        }
        return;
      }
    }
  }

  Future<void> planDailyName(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.name, NoticeIds.name + 13);
    if (!await _on('daily_name')) return;
    final names = content.names;
    final now = store.now;
    final minutes = int.tryParse(await store.setting('name_minutes') ?? '') ?? 510;
    for (var d = 0; d < _dailyDays; d++) {
      final date = now.add(Duration(days: d));
      final at = DateTime(date.year, date.month, date.day).add(Duration(minutes: minutes));
      if (at.isBefore(now)) continue;
      final name = names[nameIndexFor(date, names.length)];
      await _schedule(
        LocalNotice(
          id: NoticeIds.name + d,
          at: at,
          title: l.noticeNameTitle(name['name'] as String),
          body: name['meaning'] as String,
          channel: 'daily',
          payload: '/names/${names.indexOf(name)}',
        ),
      );
    }
  }

  /// The verse of the day, timed for the evening unless the user moved it.
  Future<void> planDailyVerse(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.verse, NoticeIds.verse + 13);
    if (!await _on('daily_verse')) return;
    final library = await _library();
    final now = store.now;
    final minutes = int.tryParse(await store.setting('verse_minutes') ?? '') ?? 1260;
    for (var d = 0; d < _dailyDays; d++) {
      final date = now.add(Duration(days: d));
      final at = DateTime(date.year, date.month, date.day).add(Duration(minutes: minutes));
      if (at.isBefore(now)) continue;
      final (topic, verse) = library.verseOfDay(date);
      final words = content.quran.ayah(verse.surah, verse.ayah).split(' ');
      final text = verse.hasSlice ? words.sublist(verse.from!, verse.until).join(' ') : words.join(' ');
      await _schedule(
        LocalNotice(
          id: NoticeIds.verse + d,
          at: at,
          title: l.noticeVerseTitle(topic.title),
          body: '$text ﴿${content.quran.surah(verse.surah).name} ${verse.ayah}﴾',
          channel: 'daily',
          payload: '/verse/${topic.key}/${topic.verses.indexOf(verse)}',
        ),
      );
    }
  }

  /// A gentle daily nudge while missed prayers or fasts are still owed.
  Future<void> planQada(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.qada, NoticeIds.qada + 6);
    final raw = await store.setting('qada_plan');
    if (raw == null) return;
    final left = ((jsonDecode(raw) as Map<String, dynamic>)['left'] as List).cast<int>();
    final owed = left.fold<int>(0, (a, b) => a + b);
    if (owed == 0) return;
    final now = store.now;
    final minutes = int.tryParse(await store.setting('qada_minutes') ?? '') ?? 1290;
    for (var d = 0; d < _shortDays; d++) {
      final date = now.add(Duration(days: d));
      final at = DateTime(date.year, date.month, date.day).add(Duration(minutes: minutes));
      if (at.isBefore(now)) continue;
      await _schedule(
        LocalNotice(
          id: NoticeIds.qada + d,
          at: at,
          title: l.noticeQadaTitle,
          body: l.noticeQadaBody(owed),
          channel: 'daily',
          payload: '/qada',
        ),
      );
    }
  }

  /// The reader's own reminders: each repeats daily or rings once on its day.
  Future<void> planCustom(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.custom, NoticeIds.custom + CustomReminder.limit * _shortDays);
    final now = store.now;
    final list = CustomReminder.decode(await store.setting(CustomReminder.key));
    for (final (i, r) in list.take(CustomReminder.limit).indexed) {
      for (var d = 0; d < _shortDays; d++) {
        final date = now.add(Duration(days: d));
        if (r.date != null && r.date != dateKey(date)) continue;
        final at = DateTime(date.year, date.month, date.day).add(Duration(minutes: r.minutes));
        if (at.isBefore(now)) continue;
        await _schedule(
          LocalNotice(
            id: NoticeIds.custom + i * _shortDays + d,
            at: at,
            title: l.noticeCustomTitle,
            body: r.text,
            channel: 'daily',
            payload: '/settings/notifications',
          ),
        );
      }
    }
  }

  static int nameIndexFor(DateTime date, int length) => date.difference(DateTime(2026)).inDays % length;

  Future<void> planHabit(AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.habit, NoticeIds.habit + 6);
    if (!await _on('habit_notice')) return;
    final run = await store.activeHabit();
    if (run == null) return;
    final minutes = run.reminderMinutes ?? _habitDefaultMinutes;
    final now = store.now;
    final progress = await store.habitProgress(run.id);
    for (var d = 0; d < _shortDays; d++) {
      final date = now.add(Duration(days: d));
      final at = DateTime(date.year, date.month, date.day).add(Duration(minutes: minutes));
      if (at.isBefore(now) || progress.isDone(date) || progress.isExcused(date)) continue;
      await _schedule(
        LocalNotice(
          id: NoticeIds.habit + d,
          at: at,
          title: run.title,
          body: l.noticeHabitBody,
          channel: 'daily',
          payload: '/habit',
        ),
      );
    }
  }

  /// Tells the reader when a focus session ends, should the app be closed.
  Future<void> planFocusEnd(String task, DateTime at, AppLocalizations l) async {
    await notifications.cancel(NoticeIds.focus);
    await _schedule(
      LocalNotice(
        id: NoticeIds.focus,
        at: at,
        title: l.focusDoneNoticeTitle,
        body: l.focusDoneNoticeBody(task),
        payload: '/barakah',
      ),
    );
  }

  Future<void> cancelFocusEnd() => notifications.cancel(NoticeIds.focus);

  /// Sends a follow-up only while the level the user chose still allows it.
  Future<bool> allowFollowUp() async {
    final level = int.tryParse(await store.setting('followup_level') ?? '') ?? 3;
    return await store.notificationsToday() < level;
  }

  Future<void> planDuaFollowUp(String label, String text, AppLocalizations l) async {
    await notifications.cancelRange(NoticeIds.dua, NoticeIds.dua + 2);
    final now = store.now;
    for (var d = 1; d <= 3; d++) {
      final date = now.add(Duration(days: d));
      await _schedule(
        LocalNotice(
          id: NoticeIds.dua + d - 1,
          at: DateTime(date.year, date.month, date.day, 10),
          title: l.noticeDuaTitle(label),
          body: text,
          channel: 'daily',
          payload: '/duas',
        ),
      );
    }
    await store.logEvent('dua_followup', ref: dateKey(now));
  }
}

/// A reminder the reader wrote: what to remember, the time of day, and either
/// a date to ring once or none to ring every day.
class CustomReminder {
  const CustomReminder({required this.text, required this.minutes, this.date});

  static const key = 'custom_reminders';
  static const limit = 10;

  final String text;
  final int minutes;
  final String? date;

  Map<String, Object?> toJson() => {'text': text, 'minutes': minutes, 'date': date};

  static List<CustomReminder> decode(String? raw) {
    if (raw == null) return const [];
    return [
      for (final j in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
        CustomReminder(text: j['text'] as String, minutes: j['minutes'] as int, date: j['date'] as String?),
    ];
  }

  static String encode(List<CustomReminder> list) => jsonEncode([for (final r in list) r.toJson()]);
}
