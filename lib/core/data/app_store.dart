import 'dart:convert';
import 'dart:math';

import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/domain/planning.dart';

class Profile {
  const Profile({
    required this.id,
    required this.kind,
    this.name,
    this.gender,
    this.birthYear,
    this.avatar,
    this.pin,
    this.dailyLimit,
  });

  factory Profile.fromRow(DbRow r) => Profile(
    id: r['id']! as String,
    kind: r['kind']! as String,
    name: r['name'] as String?,
    gender: r['gender'] as String?,
    birthYear: r['birth_year'] as int?,
    avatar: r['avatar'] as String?,
    pin: r['pin'] as String?,
    dailyLimit: r['daily_limit'] as int?,
  );

  final String id;
  final String kind;
  final String? name;
  final String? gender;
  final int? birthYear;
  final String? avatar;
  final String? pin;
  final int? dailyLimit;

  bool get isChild => kind == 'child';
  bool get isFemale => gender == 'f';
  int ageOn(DateTime now) => now.year - (birthYear ?? now.year);
}

enum PrayerState { onTime, late, excused }

class ProgressSummary {
  const ProgressSummary({
    required this.fajr,
    required this.onTime,
    required this.pages,
    required this.ayahs,
    required this.duas,
    required this.opens,
    required this.weekly,
    this.qiyam = 0,
  });
  final int fajr;
  final int onTime;
  final int pages;
  final int ayahs;
  final int duas;
  final int opens;
  final List<int> weekly;

  /// Nights marked as prayed.
  final int qiyam;
}

class HifzItem {
  const HifzItem(this.id, this.surah, this.ayah, this.stage, this.misses, this.dueOn, this.learnedOn);
  final String id;
  final int surah;
  final int ayah;
  final int stage;
  final int misses;
  final String dueOn;
  final String? learnedOn;
}

class HabitRun {
  const HabitRun({
    required this.id,
    required this.title,
    required this.kind,
    this.habitKey,
    this.unit,
    this.target,
    this.days = 40,
    this.reference,
    this.reason,
    this.smallVersion,
    this.reminderMinutes,
    required this.startedOn,
    required this.state,
  });
  final String id;
  final String title;
  final String kind;

  /// Catalogue entry the run was started from; null for a custom habit.
  final String? habitKey;

  /// 'once', 'count' or 'pages'. A run without a unit is a plain daily check.
  final String? unit;

  /// Daily amount for counted habits.
  final int? target;

  /// Length of the run in days.
  final int days;

  bool get counted => (unit == 'count' || unit == 'pages') && (target ?? 0) > 0;
  final String? reference;
  final String? reason;
  final String? smallVersion;
  final int? reminderMinutes;
  final String startedOn;
  final String state;
}

/// All reads and writes of user data. Synced tables are mirrored to the outbox
/// in the same call, keyed by row id, so a retry can never double count.
class AppStore {
  AppStore(this._db, {DateTime Function()? clock, this.onChanged}) : _clock = clock ?? DateTime.now;

  final LocalDb _db;
  final DateTime Function() _clock;
  final void Function()? onChanged;
  final _random = Random();

  DateTime get now => _clock();
  int get _stamp => now.millisecondsSinceEpoch;

  String newId() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _write(String table, DbRow row, {bool notify = true}) async {
    final stamped = {...row, 'updated_at': _stamp};
    await _db.upsert(table, stamped);
    if (syncedTables.contains(table)) {
      final payload = Map.of(stamped)..remove('pin');
      await _db.upsert('outbox', {
        'id': '$table:${row['id']}',
        'table_name': table,
        'row_id': row['id'],
        'op': 'upsert',
        'payload': jsonEncode(payload),
        'updated_at': _stamp,
      });
    }
    if (notify) onChanged?.call();
  }

  Future<void> _remove(String table, String id) async {
    await _db.delete(table, where: 'id = ?', args: [id]);
    if (syncedTables.contains(table)) {
      await _db.upsert('outbox', {
        'id': '$table:$id',
        'table_name': table,
        'row_id': id,
        'op': 'delete',
        'payload': '{}',
        'updated_at': _stamp,
      });
    }
    onChanged?.call();
  }

  // Settings ----------------------------------------------------------------

  /// Settings as last read or written. Only this store writes the settings
  /// table, so the copy in memory is always current, and a choice the reader
  /// makes shows on screen at once instead of after the database write.
  final _settings = <String, String?>{};

  Future<String?> setting(String key) async {
    if (_settings.containsKey(key)) return _settings[key];
    final rows = await _db.query('settings', where: 'key = ?', args: [key], limit: 1);
    final value = rows.isEmpty ? null : rows.first['value'] as String?;
    // A write made while this read was in flight wins.
    return _settings.putIfAbsent(key, () => value);
  }

  Future<void> setSetting(String key, String? value) async {
    final changed = !_settings.containsKey(key) || _settings[key] != value;
    _settings[key] = value;
    if (changed) onChanged?.call();
    if (value == null) {
      await _db.delete('settings', where: 'key = ?', args: [key]);
    } else {
      await _db.upsert('settings', {'key': key, 'value': value});
    }
  }

  Future<Map<String, dynamic>> jsonSetting(String key) async {
    final raw = await setting(key);
    return raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> setJsonSetting(String key, Map<String, dynamic> value) => setSetting(key, jsonEncode(value));

  Future<bool> flag(String key, {bool fallback = false}) async {
    final v = await setting(key);
    return v == null ? fallback : v == '1';
  }

  Future<void> setFlag(String key, bool value) => setSetting(key, value ? '1' : '0');

  // Profiles ----------------------------------------------------------------

  Future<List<Profile>> profiles() async => (await _db.query('profiles')).map(Profile.fromRow).toList();

  Future<Profile?> activeProfile() async {
    final id = await setting('active_profile');
    final all = await profiles();
    if (all.isEmpty) return null;
    return all.where((p) => p.id == id).firstOrNull ?? all.firstWhere((p) => !p.isChild, orElse: () => all.first);
  }

  Future<Profile?> adultProfile() async => (await profiles()).where((p) => !p.isChild).firstOrNull;

  Future<Profile> saveAdult({String? name, String? gender}) async {
    final existing = await adultProfile();
    final id = existing?.id ?? newId();
    await _write('profiles', {
      'id': id,
      'kind': 'adult',
      'name': name ?? existing?.name,
      'gender': gender ?? existing?.gender,
      'birth_year': null,
      'avatar': null,
      'knows_letters': null,
      'memorized': null,
      'pin': existing?.pin,
      'daily_limit': null,
    });
    return Profile(
      id: id,
      kind: 'adult',
      name: name ?? existing?.name,
      gender: gender ?? existing?.gender,
      pin: existing?.pin,
    );
  }

  Future<String> saveChild({
    String? id,
    required String name,
    required String gender,
    required int age,
    required bool knowsLetters,
    required List<String> memorized,
    String? avatar,
    int dailyLimit = 20,
  }) async {
    final rowId = id ?? newId();
    await _db.upsert('profiles', {
      'id': rowId,
      'kind': 'child',
      'name': name,
      'gender': gender,
      'birth_year': now.year - age,
      'avatar': avatar,
      'knows_letters': knowsLetters ? 1 : 0,
      'memorized': jsonEncode(memorized),
      'pin': null,
      'daily_limit': dailyLimit,
      'updated_at': _stamp,
    });
    onChanged?.call();
    return rowId;
  }

  Future<void> updateChild(String id, {String? avatar, int? dailyLimit}) async {
    final rows = await _db.query('profiles', where: 'id = ?', args: [id], limit: 1);
    if (rows.isEmpty) return;
    await _db.upsert('profiles', {...rows.first, 'avatar': ?avatar, 'daily_limit': ?dailyLimit, 'updated_at': _stamp});
    onChanged?.call();
  }

  Future<void> setParentPin(String pin) async {
    final adult = await adultProfile();
    if (adult == null) return;
    final rows = await _db.query('profiles', where: 'id = ?', args: [adult.id], limit: 1);
    await _db.upsert('profiles', {...rows.first, 'pin': pin, 'updated_at': _stamp});
    onChanged?.call();
  }

  // Intake ------------------------------------------------------------------

  Future<void> saveAnswer(String part, int question, String answer) async {
    final profile = await adultProfile();
    await _write('intake_answers', {
      'id': '$part:$question',
      'profile_id': profile?.id ?? '',
      'part': part,
      'question': question,
      'answer': answer,
    });
  }

  Future<Map<int, String>> answers(String part) async {
    final rows = await _db.query('intake_answers', where: 'part = ?', args: [part]);
    return {for (final r in rows) r['question']! as int: r['answer']! as String};
  }

  // Activity events ------------------------------------------------------------

  Future<void> logEvent(String kind, {String? ref, int amount = 1}) =>
      _write('events', {'id': newId(), 'kind': kind, 'ref': ref, 'amount': amount, 'at': _stamp});

  Future<List<DbRow>> eventsOn(DateTime day, {String? kind}) async {
    final start = DateTime(day.year, day.month, day.day);
    final rows = await _db.query(
      'events',
      where: 'at >= ? AND at < ?',
      args: [start.millisecondsSinceEpoch, start.add(const Duration(days: 1)).millisecondsSinceEpoch],
      orderBy: 'at DESC',
    );
    return kind == null ? rows : rows.where((r) => r['kind'] == kind).toList();
  }

  /// The refs of every event of [kind] since [since].
  Future<List<String>> eventsRefsSince(String kind, DateTime since) async {
    final rows = await _db.query(
      'events',
      where: 'kind = ? AND at >= ?',
      args: [kind, since.millisecondsSinceEpoch],
      orderBy: 'at DESC',
    );
    return [
      for (final r in rows)
        if (r['ref'] case final String ref) ref,
    ];
  }

  /// Every event of [kind] since [since], newest first, as (when, amount).
  Future<List<(DateTime, int)>> eventsSince(String kind, DateTime since) async {
    final rows = await _db.query(
      'events',
      where: 'kind = ? AND at >= ?',
      args: [kind, since.millisecondsSinceEpoch],
      orderBy: 'at DESC',
    );
    return [for (final r in rows) (DateTime.fromMillisecondsSinceEpoch(r['at']! as int), r['amount']! as int)];
  }

  Future<int> eventTotal(String kind, DateTime since) async {
    final rows = await _db.query('events', where: 'kind = ? AND at >= ?', args: [kind, since.millisecondsSinceEpoch]);
    return rows.fold<int>(0, (sum, r) => sum + (r['amount']! as int));
  }

  Future<ProgressSummary> progress(int days) async {
    final since = now.subtract(Duration(days: days));
    final logs = await _db.query('prayer_logs', where: 'date >= ?', args: [dateKey(since)]);
    final onTime = logs.where((r) => r['state'] == PrayerState.onTime.name).toList();
    final weekly = <int>[];
    for (var w = 3; w >= 0; w--) {
      final from = dateKey(now.subtract(Duration(days: 7 * (w + 1))));
      final to = dateKey(now.subtract(Duration(days: 7 * w)));
      weekly.add(
        logs
            .where(
              (r) =>
                  (r['date']! as String).compareTo(from) > 0 &&
                  (r['date']! as String).compareTo(to) <= 0 &&
                  r['state'] != PrayerState.excused.name,
            )
            .length,
      );
    }
    return ProgressSummary(
      fajr: onTime.where((r) => r['prayer'] == 0).length,
      onTime: onTime.length,
      pages: await eventTotal('page_read', since),
      ayahs: await eventTotal('ayah_learned', since),
      duas: await eventTotal('dua_read', since),
      opens: await eventTotal('app_open', since),
      weekly: weekly,
      qiyam: (await eventsSince('qiyam', since)).length,
    );
  }

  // Rafiq ----------------------------------------------------------------------

  /// The latest messages of the conversation, oldest first. They sync with the
  /// account, so the same chat shows on every device signed in to it.
  Future<List<DbRow>> rafiqHistory({int limit = 80}) async =>
      (await _db.query('rafiq_messages', orderBy: 'at DESC', limit: limit)).reversed.toList();

  /// [ask] is the question a reply answered; a reply that carried cards or
  /// buttons ([rich]) can be shown again in full by asking it once more.
  Future<void> saveRafiqMessage({
    required String id,
    required bool mine,
    required String body,
    required int at,
    String? ask,
    bool rich = false,
  }) => _write('rafiq_messages', {
    'id': id,
    'mine': mine ? 1 : 0,
    'body': body,
    'ask': ask,
    'rich': rich ? 1 : 0,
    'at': at,
  }, notify: false);

  Future<void> clearRafiqHistory() async {
    for (final row in await _db.query('rafiq_messages')) {
      await _remove('rafiq_messages', row['id']! as String);
    }
  }

  // Prayer ---------------------------------------------------------------------

  Future<void> logPrayer(String profileId, DateTime date, int prayer, PrayerState state) => _write('prayer_logs', {
    'id': '$profileId:${dateKey(date)}:$prayer',
    'profile_id': profileId,
    'date': dateKey(date),
    'prayer': prayer,
    'state': state.name,
  });

  Future<void> clearPrayer(String profileId, DateTime date, int prayer) =>
      _remove('prayer_logs', '$profileId:${dateKey(date)}:$prayer');

  Future<Map<String, PrayerState>> prayerLogs(DateTime from, DateTime to) async {
    final rows = await _db.query('prayer_logs', where: 'date >= ? AND date <= ?', args: [dateKey(from), dateKey(to)]);
    return {for (final r in rows) '${r['date']}:${r['prayer']}': PrayerState.values.byName(r['state']! as String)};
  }

  /// Fajr prayers kept on time; the basis of the three-fajr step-up.
  Future<int> fajrCount() async {
    final rows = await _db.query('prayer_logs', where: 'prayer = ? AND state = ?', args: [0, PrayerState.onTime.name]);
    return rows.length;
  }

  // Quran ---------------------------------------------------------------------

  Future<void> saveReadPosition(int surah, int ayah, int page) =>
      _write('read_positions', {'id': 'current', 'surah': surah, 'ayah': ayah, 'page': page}, notify: false);

  Future<DbRow?> readPosition() async =>
      (await _db.query('read_positions', where: 'id = ?', args: ['current'], limit: 1)).firstOrNull;

  Future<bool> isBookmarked(int s, int a) async =>
      (await _db.query('bookmarks', where: 'id = ?', args: ['$s:$a'], limit: 1)).isNotEmpty;

  Future<void> toggleBookmark(int s, int a) async {
    if (await isBookmarked(s, a)) {
      await _remove('bookmarks', '$s:$a');
    } else {
      await _write('bookmarks', {'id': '$s:$a', 'surah': s, 'ayah': a});
    }
  }

  Future<List<DbRow>> bookmarks() => _db.query('bookmarks', orderBy: 'updated_at DESC');

  Future<String?> note(int s, int a) async =>
      (await _db.query('notes', where: 'id = ?', args: ['$s:$a'], limit: 1)).firstOrNull?['body'] as String?;

  Future<void> saveNote(int s, int a, String body) => body.trim().isEmpty
      ? _remove('notes', '$s:$a')
      : _write('notes', {'id': '$s:$a', 'surah': s, 'ayah': a, 'body': body.trim()});

  Future<List<DbRow>> notes() => _db.query('notes', orderBy: 'updated_at DESC');

  Future<KhatmaPlan?> khatma() async {
    final r = (await _db.query('khatma_plans', where: 'id = ?', args: ['current'], limit: 1)).firstOrNull;
    if (r == null) return null;
    return KhatmaPlan(
      startedOn: DateTime.parse(r['started_on']! as String),
      totalDays: r['total_days']! as int,
      pagesRead: r['pages_read']! as int,
    );
  }

  Future<void> startKhatma(int days) =>
      _write('khatma_plans', {'id': 'current', 'started_on': dateKey(now), 'total_days': days, 'pages_read': 0});

  /// Pages turned in any reading session, for the progress screen.
  Future<void> logPagesRead(int pages) => logEvent('page_read', amount: pages);

  /// The khatma advances only from sessions opened for it, and only forward:
  /// re-reading or opening a surah elsewhere never moves it.
  Future<void> markKhatmaUpTo(int page) async {
    final plan = await khatma();
    if (plan == null || page <= plan.pagesRead) return;
    await _write('khatma_plans', {
      'id': 'current',
      'started_on': dateKey(plan.startedOn),
      'total_days': plan.totalDays,
      'pages_read': page.clamp(0, plan.totalPages),
    });
  }

  // Memorization ------------------------------------------------------------------

  HifzItem _hifz(DbRow r) => HifzItem(
    r['id']! as String,
    r['surah']! as int,
    r['ayah']! as int,
    r['stage']! as int,
    r['misses']! as int,
    r['due_on']! as String,
    r['learned_on'] as String?,
  );

  Future<List<HifzItem>> hifzItems() async =>
      (await _db.query('hifz_items', orderBy: 'updated_at DESC')).map(_hifz).toList();

  Future<void> learnAyah(int s, int a) async {
    await _write('hifz_items', {
      'id': '$s:$a',
      'surah': s,
      'ayah': a,
      'stage': 0,
      'misses': 0,
      'due_on': dateKey(SpacedReview.nextDue(now, 0)),
      'learned_on': dateKey(now),
    });
    await logEvent('ayah_learned', ref: '$s:$a');
  }

  Future<void> reviewAyah(HifzItem item, {required bool correct, required String source}) async {
    final stage = SpacedReview.stageAfter(item.stage, correct: correct);
    await _write('hifz_items', {
      'id': item.id,
      'surah': item.surah,
      'ayah': item.ayah,
      'stage': stage,
      'misses': item.misses + (correct ? 0 : 1),
      'due_on': dateKey(SpacedReview.nextDue(now, stage)),
      'learned_on': item.learnedOn,
    });
    await _write('hifz_reviews', {
      'id': newId(),
      'item_id': item.id,
      'correct': correct ? 1 : 0,
      'source': source,
      'at': _stamp,
    });
  }

  Future<List<HifzItem>> dueReviews() async {
    final today = dateKey(now);
    return (await hifzItems()).where((i) => i.dueOn.compareTo(today) <= 0).toList();
  }

  // Habits ------------------------------------------------------------------

  HabitRun _run(DbRow r) => HabitRun(
    id: r['id']! as String,
    title: r['title']! as String,
    kind: r['kind']! as String,
    habitKey: r['habit_key'] as String?,
    unit: r['unit'] as String?,
    target: r['target'] as int?,
    days: (r['days'] as int?) ?? 40,
    reference: r['reference'] as String?,
    reason: r['reason'] as String?,
    smallVersion: r['small_version'] as String?,
    reminderMinutes: r['reminder_minutes'] as int?,
    startedOn: r['started_on']! as String,
    state: r['state']! as String,
  );

  Future<HabitRun?> activeHabit({String kind = 'adult'}) async {
    final rows = await _db.query('habit_runs', where: 'state = ? AND kind = ?', args: ['active', kind], limit: 1);
    return rows.isEmpty ? null : _run(rows.first);
  }

  /// Starts a run and ends any other active run of the same kind, so there is
  /// only ever one habit being built at a time.
  Future<String> startHabit({
    required String title,
    String kind = 'adult',
    String? habitKey,
    String? unit,
    int? target,
    int days = 40,
    String? reference,
    String? reason,
    String? smallVersion,
    int? reminderMinutes,
  }) async {
    final current = await activeHabit(kind: kind);
    if (current != null) await stopHabit(current.id);
    final id = newId();
    await _write('habit_runs', {
      'id': id,
      'profile_id': (await adultProfile())?.id ?? '',
      'title': title,
      'kind': kind,
      'habit_key': habitKey,
      'unit': unit,
      'target': target,
      'days': days,
      'reference': reference,
      'reason': reason,
      'small_version': smallVersion,
      'reminder_minutes': reminderMinutes,
      'started_on': dateKey(now),
      'state': 'active',
    });
    return id;
  }

  Future<void> stopHabit(String runId) async {
    final row = (await _db.query('habit_runs', where: 'id = ?', args: [runId], limit: 1)).firstOrNull;
    if (row != null) await _write('habit_runs', {...row, 'state': 'stopped'});
  }

  Future<void> setHabitReminder(String runId, int? minutes) async {
    final row = (await _db.query('habit_runs', where: 'id = ?', args: [runId], limit: 1)).firstOrNull;
    if (row != null) await _write('habit_runs', {...row, 'reminder_minutes': minutes});
  }

  /// One row per run and day: a day is done, excused or has nothing recorded.
  Future<void> markHabit(String runId, DateTime date, String state, {int? count}) => _write('habit_days', {
    'id': '$runId:${dateKey(date)}',
    'run_id': runId,
    'date': dateKey(date),
    'state': state,
    'count': count,
  });

  Future<void> clearHabitDay(String runId, DateTime date) => _remove('habit_days', '$runId:${dateKey(date)}');

  Future<HabitProgress> habitProgress(String runId) async {
    final run = (await _db.query('habit_runs', where: 'id = ?', args: [runId], limit: 1)).firstOrNull;
    final rows = await _db.query('habit_days', where: 'run_id = ?', args: [runId]);
    return HabitProgress(
      doneDates: {for (final r in rows.where((r) => r['state'] == 'done')) r['date']! as String},
      excusedDates: {for (final r in rows.where((r) => r['state'] == 'excused')) r['date']! as String},
      counts: {
        for (final r in rows)
          if (r['count'] is int) r['date']! as String: r['count']! as int,
      },
      target: (run?['days'] as int?) ?? 40,
    );
  }

  // Adhkar ------------------------------------------------------------------

  Future<Map<String, int>> adhkarCounts(String category) async {
    final r = (await _db.query(
      'adhkar_sessions',
      where: 'id = ?',
      args: ['$category:${dateKey(now)}'],
      limit: 1,
    )).firstOrNull;
    return r == null ? {} : (jsonDecode(r['counts']! as String) as Map<String, dynamic>).cast<String, int>();
  }

  Future<void> saveAdhkarCounts(String category, Map<String, int> counts) => _write('adhkar_sessions', {
    'id': '$category:${dateKey(now)}',
    'category': category,
    'date': dateKey(now),
    'counts': jsonEncode(counts),
  }, notify: false);

  // Device-only spaces ---------------------------------------------------------

  Future<List<DbRow>> privateDuas(String state) =>
      _db.query('private_duas', where: 'state = ?', args: [state], orderBy: 'created_at DESC');
  Future<void> addPrivateDua(String body) =>
      _write('private_duas', {'id': newId(), 'body': body, 'state': 'open', 'created_at': _stamp});
  Future<void> answerPrivateDua(DbRow row) => _write('private_duas', {...row, 'state': 'answered'});

  Future<DbRow?> repentance() async =>
      (await _db.query('repentance_log', where: 'id = ?', args: ['current'], limit: 1)).firstOrNull;
  Future<void> saveRepentance(String? topic, Set<int> steps) =>
      _write('repentance_log', {'id': 'current', 'topic': topic, 'steps': jsonEncode(steps.toList())});
  Future<void> wipeRepentance() => _remove('repentance_log', 'current');

  Future<List<DbRow>> kin() => _db.query('kin_contacts');
  Future<void> addKin(String name, String? phone, int everyDays) =>
      _write('kin_contacts', {'id': newId(), 'name': name, 'phone': phone, 'every_days': everyDays, 'last_at': null});
  Future<void> markKinCalled(DbRow row) => _write('kin_contacts', {...row, 'last_at': _stamp});

  Future<void> addKidStars(String profileId, String kind, String? ref, {int stars = 1, String state = 'done'}) =>
      _write('kid_progress', {
        'id': newId(),
        'profile_id': profileId,
        'kind': kind,
        'ref': ref,
        'stars': stars,
        'state': state,
        'at': _stamp,
      });
  Future<List<DbRow>> kidProgress(String profileId) =>
      _db.query('kid_progress', where: 'profile_id = ?', args: [profileId], orderBy: 'at DESC');
  Future<void> setKidState(DbRow row, String state, {int? stars}) =>
      _write('kid_progress', {...row, 'state': state, 'stars': ?stars});
  Future<int> kidStars(String profileId) async => (await kidProgress(
    profileId,
  )).where((r) => r['state'] == 'done').fold<int>(0, (s, r) => s + (r['stars']! as int));

  Future<void> saveAttempt(String topic, String question, bool correct, {bool retry = false}) =>
      _write('quiz_attempts', {
        'id': newId(),
        'topic': topic,
        'question': question,
        'correct': correct ? 1 : 0,
        'retry': retry ? 1 : 0,
        'at': _stamp,
      });
  Future<List<DbRow>> wrongAttempts() async {
    final rows = await _db.query('quiz_attempts', orderBy: 'at DESC');
    final seen = <String>{};
    return [
      for (final r in rows)
        if (seen.add(r['question']! as String) && r['correct'] == 0) r,
    ];
  }

  /// Questions answered correctly at least once, so a new round skips them.
  Future<Set<String>> masteredQuestions() async {
    final rows = await _db.query('quiz_attempts', where: 'correct = 1');
    return {for (final r in rows) r['question']! as String};
  }

  /// First answers given today, not counting reviews of earlier mistakes.
  Future<int> questionsAnsweredToday() async {
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final rows = await _db.query('quiz_attempts', where: 'at >= ? AND retry = 0', args: [start]);
    return {for (final r in rows) r['question']! as String}.length;
  }

  // Notification budget ---------------------------------------------------------

  Future<int> notificationsToday() async =>
      (await _db.query('notif_log', where: 'date = ?', args: [dateKey(now)])).length;
  Future<void> recordNotification(String kind) =>
      _db.upsert('notif_log', {'id': newId(), 'kind': kind, 'date': dateKey(now), 'updated_at': _stamp});

  // Sync and account ------------------------------------------------------------

  Future<List<DbRow>> pendingOutbox() => _db.query('outbox', orderBy: 'updated_at', limit: 200);
  Future<void> clearOutbox(String id) async => _db.delete('outbox', where: 'id = ?', args: [id]);

  /// Applies a row pulled from the account: last write wins on `updated_at`.
  /// Only plain column names are accepted, so a malformed row cannot reach SQL.
  Future<void> applyRemote(String table, DbRow row) async {
    if (!syncedTables.contains(table)) return;
    final id = row['id'];
    final stamp = row['updated_at'];
    if (id is! String || stamp is! int) return;
    final clean = {
      for (final e in row.entries)
        if (_column.hasMatch(e.key)) e.key: e.value,
    };
    final local = (await _db.query(table, where: 'id = ?', args: [id], limit: 1)).firstOrNull;
    if (local != null && (local['updated_at']! as int) >= stamp) return;
    await _db.upsert(table, {...?local, ...clean});
    onChanged?.call();
  }

  static final _column = RegExp(r'^[a-z][a-z0-9_]{0,40}$');

  /// Drops everything that belongs to the previous account before another one
  /// starts syncing on this device. Device-only tables stay untouched.
  /// Moves everything recorded under the adult profile [guestId] to the other
  /// adult profile on the device, then removes [guestId]. Used when a reader
  /// who started without an account signs in to one that already has its own
  /// profile: one name, with the history of both. A prayer logged on both is
  /// kept as the account recorded it.
  Future<void> foldAdultInto(String guestId) async {
    final adults = (await profiles()).where((p) => !p.isChild).toList();
    final target = adults.where((p) => p.id != guestId).firstOrNull;
    if (target == null || !adults.any((p) => p.id == guestId)) return;

    for (final table in const ['intake_answers', 'habit_runs']) {
      for (final row in await _db.query(table, where: 'profile_id = ?', args: [guestId])) {
        await _write(table, {...row, 'profile_id': target.id}, notify: false);
      }
    }
    for (final row in await _db.query('prayer_logs', where: 'profile_id = ?', args: [guestId])) {
      final id = '${target.id}:${row['date']}:${row['prayer']}';
      final taken = await _db.query('prayer_logs', where: 'id = ?', args: [id], limit: 1);
      if (taken.isEmpty) await _write('prayer_logs', {...row, 'id': id, 'profile_id': target.id}, notify: false);
      await _remove('prayer_logs', row['id']! as String);
    }
    await _remove('profiles', guestId);
    if (await setting('active_profile') == guestId) await setSetting('active_profile', target.id);
  }

  Future<void> resetSyncedData() async {
    for (final table in syncedTables) {
      await _db.delete(table);
    }
    await _db.delete('outbox');
    await _db.delete('settings', where: 'key LIKE ?', args: ['sync_cursor%']);
    _settings.removeWhere((key, _) => key.startsWith('sync_cursor'));
    onChanged?.call();
  }

  Future<Map<String, List<DbRow>>> exportAll() async => {for (final t in syncedTables) t: await _db.query(t)};

  Future<void> wipeEverything() async {
    await _db.wipe();
    _settings.clear();
    onChanged?.call();
  }
}
