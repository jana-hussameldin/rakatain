typedef DbRow = Map<String, Object?>;

/// Minimal storage contract, so repositories stay independent of the engine.
abstract interface class LocalDb {
  Future<List<DbRow>> query(String table, {String? where, List<Object?>? args, String? orderBy, int? limit});
  Future<void> upsert(String table, DbRow row);
  Future<int> delete(String table, {String? where, List<Object?>? args});
  Future<void> wipe();
}

/// Tables that sync to the user's account. Anything else stays on the device.
const syncedTables = {
  'profiles',
  'intake_answers',
  'habit_runs',
  'habit_days',
  'prayer_logs',
  'read_positions',
  'bookmarks',
  'notes',
  'khatma_plans',
  'hifz_items',
  'hifz_reviews',
  'adhkar_sessions',
  'events',
  'rafiq_messages',
};

/// Tables that never leave the device, by design.
const privateTables = {
  'repentance_log',
  'private_duas',
  'outbox',
  'settings',
  'kid_progress',
  'kin_contacts',
  'notif_log',
  'quiz_attempts',
};

const schemaVersion = 3;

/// Forward-only migrations; each entry upgrades to its index + 1.
const List<List<String>> migrations = [
  [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE profiles(id TEXT PRIMARY KEY, kind TEXT NOT NULL, name TEXT, gender TEXT, birth_year INTEGER, avatar TEXT, knows_letters INTEGER, memorized TEXT, pin TEXT, daily_limit INTEGER, updated_at INTEGER NOT NULL)',
    'CREATE TABLE intake_answers(id TEXT PRIMARY KEY, profile_id TEXT NOT NULL, part TEXT NOT NULL, question INTEGER NOT NULL, answer TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE habit_runs(id TEXT PRIMARY KEY, profile_id TEXT NOT NULL, title TEXT NOT NULL, kind TEXT NOT NULL, reference TEXT, reason TEXT, small_version TEXT, reminder_minutes INTEGER, started_on TEXT NOT NULL, state TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE habit_days(id TEXT PRIMARY KEY, run_id TEXT NOT NULL, date TEXT NOT NULL, state TEXT NOT NULL, updated_at INTEGER NOT NULL, UNIQUE(run_id, date))',
    'CREATE INDEX habit_days_run ON habit_days(run_id)',
    'CREATE TABLE prayer_logs(id TEXT PRIMARY KEY, profile_id TEXT NOT NULL, date TEXT NOT NULL, prayer INTEGER NOT NULL, state TEXT NOT NULL, updated_at INTEGER NOT NULL, UNIQUE(profile_id, date, prayer))',
    'CREATE INDEX prayer_logs_date ON prayer_logs(date)',
    'CREATE TABLE read_positions(id TEXT PRIMARY KEY, surah INTEGER NOT NULL, ayah INTEGER NOT NULL, page INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE bookmarks(id TEXT PRIMARY KEY, surah INTEGER NOT NULL, ayah INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE notes(id TEXT PRIMARY KEY, surah INTEGER NOT NULL, ayah INTEGER NOT NULL, body TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE khatma_plans(id TEXT PRIMARY KEY, started_on TEXT NOT NULL, total_days INTEGER NOT NULL, pages_read INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE hifz_items(id TEXT PRIMARY KEY, surah INTEGER NOT NULL, ayah INTEGER NOT NULL, stage INTEGER NOT NULL, misses INTEGER NOT NULL, due_on TEXT NOT NULL, learned_on TEXT, updated_at INTEGER NOT NULL)',
    'CREATE TABLE hifz_reviews(id TEXT PRIMARY KEY, item_id TEXT NOT NULL, correct INTEGER NOT NULL, source TEXT NOT NULL, at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE adhkar_sessions(id TEXT PRIMARY KEY, category TEXT NOT NULL, date TEXT NOT NULL, counts TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE events(id TEXT PRIMARY KEY, kind TEXT NOT NULL, ref TEXT, amount INTEGER NOT NULL, at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE INDEX events_kind_at ON events(kind, at)',
    'CREATE TABLE repentance_log(id TEXT PRIMARY KEY, topic TEXT, steps TEXT, updated_at INTEGER NOT NULL)',
    'CREATE TABLE private_duas(id TEXT PRIMARY KEY, body TEXT NOT NULL, state TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE kin_contacts(id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT, every_days INTEGER NOT NULL, last_at INTEGER, updated_at INTEGER NOT NULL)',
    'CREATE TABLE kid_progress(id TEXT PRIMARY KEY, profile_id TEXT NOT NULL, kind TEXT NOT NULL, ref TEXT, stars INTEGER NOT NULL, state TEXT NOT NULL, at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE quiz_attempts(id TEXT PRIMARY KEY, topic TEXT NOT NULL, question TEXT NOT NULL, correct INTEGER NOT NULL, retry INTEGER NOT NULL, at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE notif_log(id TEXT PRIMARY KEY, kind TEXT NOT NULL, date TEXT NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE outbox(id TEXT PRIMARY KEY, table_name TEXT NOT NULL, row_id TEXT NOT NULL, op TEXT NOT NULL, payload TEXT NOT NULL, updated_at INTEGER NOT NULL)',
  ],
  [
    'ALTER TABLE habit_runs ADD COLUMN habit_key TEXT',
    'ALTER TABLE habit_runs ADD COLUMN unit TEXT',
    'ALTER TABLE habit_runs ADD COLUMN target INTEGER',
    'ALTER TABLE habit_runs ADD COLUMN days INTEGER',
    'ALTER TABLE habit_days ADD COLUMN count INTEGER',
  ],
  [
    'CREATE TABLE rafiq_messages(id TEXT PRIMARY KEY, mine INTEGER NOT NULL, body TEXT NOT NULL, ask TEXT, rich INTEGER NOT NULL, at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE INDEX rafiq_messages_at ON rafiq_messages(at)',
  ],
];
