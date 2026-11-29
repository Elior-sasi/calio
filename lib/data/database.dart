import 'package:sqlite3/sqlite3.dart';

/// מסד נתונים מקומי (SQLite). מיגרציות לא הרסניות לפי user_version.
class CalioDatabase {
  final Database db;
  CalioDatabase._(this.db);

  static const int schemaVersion = 8;

  factory CalioDatabase.open(String path) =>
      CalioDatabase._(sqlite3.open(path))..migrate();
  factory CalioDatabase.inMemory() =>
      CalioDatabase._(sqlite3.openInMemory())..migrate();

  static final List<List<String>> _migrations = [
    // v1
    [
      '''CREATE TABLE calendars(
        id TEXT PRIMARY KEY,
        provider TEXT NOT NULL,
        account_id TEXT,
        display_name TEXT NOT NULL,
        color INTEGER NOT NULL,
        visible INTEGER NOT NULL DEFAULT 1,
        writable INTEGER NOT NULL DEFAULT 1,
        sort_order INTEGER NOT NULL DEFAULT 0
      )''',
      '''CREATE TABLE events(
        id TEXT PRIMARY KEY,
        calendar_id TEXT NOT NULL REFERENCES calendars(id),
        title TEXT NOT NULL,
        description TEXT,
        location TEXT,
        all_day INTEGER NOT NULL,
        start_utc INTEGER,
        end_utc INTEGER,
        start_date TEXT,
        end_date TEXT,
        timezone TEXT NOT NULL,
        color INTEGER,
        provider_event_id TEXT,
        etag TEXT,
        revision INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )''',
      'CREATE INDEX idx_events_range ON events(start_utc, end_utc)',
      'CREATE INDEX idx_events_dates ON events(start_date, end_date)',
      'CREATE INDEX idx_events_provider ON events(calendar_id, provider_event_id)',
      '''CREATE TABLE tasks(
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        notes TEXT,
        due_date TEXT,
        completed_at INTEGER,
        priority INTEGER NOT NULL DEFAULT 0,
        linked_event_id TEXT,
        provider_task_id TEXT,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )''',
      'CREATE INDEX idx_tasks_due ON tasks(due_date)',
      '''CREATE TABLE settings(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''',
      '''CREATE TABLE change_log(
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        entity TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        at INTEGER NOT NULL
      )''',
      '''CREATE TABLE sync_state(
        source TEXT PRIMARY KEY,
        cursor TEXT,
        last_success INTEGER,
        error TEXT,
        retry_at INTEGER
      )''',
      '''CREATE TABLE outbox(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        idempotency_key TEXT NOT NULL UNIQUE,
        target TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload TEXT NOT NULL,
        base_revision TEXT,
        retries INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''',
      '''INSERT INTO calendars(id, provider, display_name, color, sort_order)
         VALUES ('local-personal', 'local', 'אישי', 4282490101, 0)''',
      '''INSERT INTO calendars(id, provider, display_name, color, sort_order)
         VALUES ('local-work', 'local', 'עבודה', 4281911717, 1)''',
      '''INSERT INTO calendars(id, provider, display_name, color, writable, sort_order)
         VALUES ('hebcal', 'hebcal', 'לוח עברי וזמני שבת', 4288050669, 0, 2)''',
    ],
    // v2: חזרות, תזכורות, מדבקה, ספירה לאחור (ALTER בלבד - לא הרסני)
    [
      'ALTER TABLE events ADD COLUMN rrule TEXT',
      'ALTER TABLE events ADD COLUMN exdates TEXT',
      'ALTER TABLE events ADD COLUMN reminders TEXT',
      'ALTER TABLE events ADD COLUMN sticker TEXT',
      'ALTER TABLE events ADD COLUMN countdown INTEGER NOT NULL DEFAULT 0',
      'CREATE INDEX idx_events_rrule ON events(rrule) WHERE rrule IS NOT NULL',
    ],
    // v3: קישור לפגישה וזמן נסיעה
    [
      'ALTER TABLE events ADD COLUMN meeting_url TEXT',
      'ALTER TABLE events ADD COLUMN travel_minutes INTEGER',
    ],
    // v4: נתונים מקומיים לכל אירוע (גם של Google/אייפון): לא ודאי, קטגוריות
    [
      '''CREATE TABLE event_meta (
        event_id TEXT PRIMARY KEY,
        tentative INTEGER NOT NULL DEFAULT 0,
        categories TEXT
      )''',
      '''CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
      )''',
    ],
    // v5: אירוע פרטי (מוסתר עד Face ID)
    [
      'ALTER TABLE event_meta ADD COLUMN private INTEGER NOT NULL DEFAULT 0',
    ],
    // v6: משתתפים (JSON)
    [
      'ALTER TABLE events ADD COLUMN attendees TEXT',
    ],
    // v7: קבצים מצורפים (נשמרים במכשיר, לפי מפתח האירוע)
    [
      '''CREATE TABLE attachments (
        id TEXT PRIMARY KEY,
        event_key TEXT NOT NULL,
        name TEXT NOT NULL,
        path TEXT NOT NULL,
        added_at INTEGER NOT NULL
      )''',
      'CREATE INDEX idx_attachments_event ON attachments(event_key)',
    ],
    // v8: איש קשר מקושר לאירוע, תת-משימות
    [
      '''CREATE TABLE event_contacts (
        event_key TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT
      )''',
      'ALTER TABLE tasks ADD COLUMN subtasks TEXT',
    ],
  ];

  int get userVersion => db.userVersion;

  void migrate() {
    db.execute('PRAGMA foreign_keys = ON');
    final current = db.userVersion;
    for (var v = current; v < _migrations.length; v++) {
      db.execute('BEGIN');
      try {
        for (final sql in _migrations[v]) {
          db.execute(sql);
        }
        db.userVersion = v + 1;
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }
  }

  T transaction<T>(T Function() body) {
    db.execute('BEGIN');
    try {
      final r = body();
      db.execute('COMMIT');
      return r;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() => db.dispose();
}
