import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import '../domain/hebrew_date.dart';
import '../domain/models.dart';
import '../domain/recurrence.dart';
import '../domain/task_repeat.dart';
import 'database.dart';

int? _ms(DateTime? d) => d?.toUtc().millisecondsSinceEpoch;
DateTime? _dt(Object? v) => v == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(v as int, isUtc: true);
CivilDate? _cd(Object? v) => v == null ? null : CivilDate.parse(v as String);

/// שכבת נתונים מקומית. כל שינוי נרשם ב-change_log ומודיע למאזינים.
class CalioRepository extends ChangeNotifier {
  /// מונה שינויים - מטמונים (כמו אירועי החודש) יודעים מתי להתרענן.
  int changeCount = 0;

  @override
  void notifyListeners() {
    changeCount++;
    super.notifyListeners();
  }

  final CalioDatabase _db;
  CalioRepository(this._db);

  Database get _sql => _db.db;

  static const trashRetention = Duration(days: 30);

  void _log(String entity, String id, String action) {
    _sql.execute(
      'INSERT INTO change_log(entity, entity_id, action, at) VALUES (?,?,?,?)',
      [entity, id, action, DateTime.now().toUtc().millisecondsSinceEpoch],
    );
  }

  // ---------- יומנים ----------
  List<CalendarInfo> calendars() => _sql
      .select('SELECT * FROM calendars ORDER BY sort_order, display_name')
      .map(
        (r) => CalendarInfo(
          id: r['id'] as String,
          provider: r['provider'] as String,
          accountId: r['account_id'] as String?,
          displayName: r['display_name'] as String,
          color: r['color'] as int,
          visible: (r['visible'] as int) == 1,
          writable: (r['writable'] as int) == 1,
          sortOrder: r['sort_order'] as int,
        ),
      )
      .toList();

  CalendarInfo? calendar(String id) {
    for (final c in calendars()) {
      if (c.id == id) return c;
    }
    return null;
  }

  void saveCalendar(CalendarInfo c) {
    _sql.execute(
      '''INSERT INTO calendars(id, provider, account_id, display_name, color, visible, writable, sort_order)
         VALUES (?,?,?,?,?,?,?,?)
         ON CONFLICT(id) DO UPDATE SET display_name=excluded.display_name, color=excluded.color,
           visible=excluded.visible, sort_order=excluded.sort_order''',
      [
        c.id,
        c.provider,
        c.accountId,
        c.displayName,
        c.color,
        c.visible ? 1 : 0,
        c.writable ? 1 : 0,
        c.sortOrder,
      ],
    );
    _log('calendar', c.id, 'upsert');
    notifyListeners();
  }

  // ---------- אירועים ----------
  // ---------- נתונים מקומיים לאירוע: לא ודאי, קטגוריות ----------
  Map<String, (bool, List<String>, bool)>? _metaCache;

  Map<String, (bool, List<String>, bool)> get _meta => _metaCache ??= {
        for (final r in _sql.select('SELECT * FROM event_meta'))
          r['event_id'] as String: (
            (r['tentative'] as int) == 1,
            _list(r['categories']),
            (r['private'] as int? ?? 0) == 1,
          ),
      };

  /// מפתח יציב לנתונים המקומיים: סדרה מקומית לפי הסדרה, יומן המכשיר לפי
  /// מזהה האירוע במכשיר (נשמר גם כשהאירוע זז), ואחרת לפי המזהה.
  static String metaKey(CalEvent e) {
    if (e.seriesId != null) return e.seriesId!;
    if (e.calendarId.startsWith('device:') && e.providerEventId != null) {
      return 'device:${e.providerEventId}';
    }
    return e.id;
  }

  /// מדבקה שנבחרה ב-Calio לאירוע מיומן האייפון / Google (שם אין לה מקום)
  Map<String, String>? _stickerCache;
  Map<String, String> get _stickers => _stickerCache ??= {
        for (final r in _sql.select(
          "SELECT key, value FROM settings WHERE key LIKE 'sticker:%'",
        ))
          if ((r['value'] as String).isNotEmpty)
            (r['key'] as String).substring(8): r['value'] as String,
      };

  void setRemoteSticker(String key, String? sticker) {
    setSetting('sticker:$key', sticker ?? '');
    _stickerCache = null;
    notifyListeners();
  }

  CalEvent _applyMeta(CalEvent e) {
    final key = metaKey(e);
    final m = _meta[key];
    var out = m == null
        ? e
        : e.copyMeta(tentative: m.$1, categories: m.$2, isPrivate: m.$3);
    if (e.sticker == null) {
      if (_stickers[key] case final st?) out = out.copyWith(sticker: st);
    }
    return out;
  }

  /// שמירת "לא ודאי" וקטגוריות - עובד גם לאירועי Google ויומן האייפון.
  void setEventMeta(
    String id, {
    required bool tentative,
    required List<String> categories,
    bool isPrivate = false,
  }) {
    if (!tentative && categories.isEmpty && !isPrivate) {
      _sql.execute('DELETE FROM event_meta WHERE event_id = ?', [id]);
      _meta.remove(id);
    } else {
      _sql.execute(
        '''INSERT INTO event_meta(event_id, tentative, categories, private) VALUES (?,?,?,?)
             ON CONFLICT(event_id) DO UPDATE SET tentative=excluded.tentative,
               categories=excluded.categories, private=excluded.private''',
        [id, tentative ? 1 : 0, categories.join(','), isPrivate ? 1 : 0],
      );
      _meta[id] = (tentative, List.of(categories), isPrivate);
    }
    notifyListeners();
  }

  // ---------- גיבוי ושחזור ----------
  static const _backupTables = {
    'calendars': "provider = 'local'",
    'events':
        "calendar_id IN (SELECT id FROM calendars WHERE provider = 'local')",
    'tasks':
        "id NOT LIKE 'reminder:%' AND id NOT LIKE 'gtask:%' AND id NOT LIKE 'samsung:%'",
    'categories': '1=1',
    'event_meta': '1=1',
    'event_contacts': '1=1',
    'settings': "key NOT LIKE 'geo:%' AND key NOT LIKE '%token%'",
  };

  /// כל המידע המקומי (בלי יומני Google/אייפון, שנשמרים אצלם).
  Map<String, Object?> exportBackup() => {
        'app': 'calio',
        'version': 1,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        for (final e in _backupTables.entries)
          e.key: [
            for (final r
                in _sql.select('SELECT * FROM ${e.key} WHERE ${e.value}'))
              {for (final c in r.keys) c: r[c]},
          ],
      };

  /// שחזור: מוסיף ומעדכן (לא מוחק מה שכבר קיים). מחזיר כמה שורות שוחזרו.
  int importBackup(Map<String, dynamic> j) {
    if (j['app'] != 'calio')
      throw const FormatException('זה לא קובץ גיבוי של Calio');
    var n = 0;
    for (final table in _backupTables.keys) {
      final rows = j[table];
      if (rows is! List) continue;
      final cols = {
        for (final r in _sql.select('PRAGMA table_info($table)'))
          r['name'] as String,
      };
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        final keys = row.keys.where(cols.contains).toList();
        if (keys.isEmpty) continue;
        _sql.execute(
          'INSERT OR REPLACE INTO $table (${keys.join(',')}) VALUES (${List.filled(keys.length, '?').join(',')})',
          [for (final k in keys) row[k]],
        );
        n++;
      }
    }
    _metaCache = null;
    _catCache = null;
    notifyListeners();
    return n;
  }

  // ---------- איש קשר מקושר ----------
  LinkedContact? linkedContact(String eventKey) {
    final r = _sql.select('SELECT * FROM event_contacts WHERE event_key = ?', [
      eventKey,
    ]);
    if (r.isEmpty) return null;
    return LinkedContact(
      r.first['name'] as String,
      r.first['phone'] as String?,
    );
  }

  void setLinkedContact(String eventKey, LinkedContact? c) {
    if (c == null) {
      _sql.execute('DELETE FROM event_contacts WHERE event_key = ?', [
        eventKey,
      ]);
    } else {
      _sql.execute(
        '''INSERT INTO event_contacts(event_key, name, phone) VALUES (?,?,?)
             ON CONFLICT(event_key) DO UPDATE SET name=excluded.name, phone=excluded.phone''',
        [eventKey, c.name, c.phone],
      );
    }
    notifyListeners();
  }

  // ---------- קבצים מצורפים ----------
  List<EventAttachment> attachments(String eventKey) => _sql
      .select(
        'SELECT * FROM attachments WHERE event_key = ? ORDER BY added_at',
        [eventKey],
      )
      .map(
        (r) => EventAttachment(
          r['id'] as String,
          r['name'] as String,
          r['path'] as String,
        ),
      )
      .toList();

  void addAttachment(String eventKey, EventAttachment a) {
    _sql.execute(
      'INSERT INTO attachments(id, event_key, name, path, added_at) VALUES (?,?,?,?,?)',
      [a.id, eventKey, a.name, a.path, DateTime.now().millisecondsSinceEpoch],
    );
    notifyListeners();
  }

  void removeAttachment(String id) {
    _sql.execute('DELETE FROM attachments WHERE id = ?', [id]);
    notifyListeners();
  }

  /// אירוע חדש שקיבל מזהה אחר (למשל אחרי שמירה ביומן חיצוני) - העברת הקבצים.
  void moveAttachments(String fromKey, String toKey) {
    if (fromKey == toKey) return;
    _sql.execute('UPDATE attachments SET event_key = ? WHERE event_key = ?', [
      toKey,
      fromKey,
    ]);
  }

  // ---------- קטגוריות ----------
  List<EventCategory>? _catCache;

  List<EventCategory> categories() => _catCache ??= _sql
      .select('SELECT * FROM categories ORDER BY sort_order, name')
      .map(
        (r) => EventCategory(
          id: r['id'] as String,
          name: r['name'] as String,
          color: r['color'] as int,
        ),
      )
      .toList();

  void saveCategory(EventCategory c) {
    _sql.execute(
      '''INSERT INTO categories(id, name, color, sort_order)
           VALUES (?,?,?,(SELECT COALESCE(MAX(sort_order),0)+1 FROM categories))
           ON CONFLICT(id) DO UPDATE SET name=excluded.name, color=excluded.color''',
      [c.id, c.name.trim(), c.color],
    );
    _catCache = null;
    notifyListeners();
  }

  void deleteCategory(String id) {
    _sql.execute('DELETE FROM categories WHERE id = ?', [id]);
    _catCache = null;
    for (final entry in _meta.entries.toList()) {
      if (entry.value.$2.contains(id)) {
        setEventMeta(
          entry.key,
          tentative: entry.value.$1,
          categories: entry.value.$2.where((c) => c != id).toList(),
          isPrivate: entry.value.$3,
        );
      }
    }
    notifyListeners();
  }

  CalEvent _eventFromRow(Row r) => _applyMeta(_eventFromRow0(r));

  CalEvent _eventFromRow0(Row r) => CalEvent(
        id: r['id'] as String,
        calendarId: r['calendar_id'] as String,
        title: r['title'] as String,
        description: r['description'] as String?,
        location: r['location'] as String?,
        allDay: (r['all_day'] as int) == 1,
        startUtc: _dt(r['start_utc']),
        endUtc: _dt(r['end_utc']),
        startDate: _cd(r['start_date']),
        endDateExclusive: _cd(r['end_date']),
        timezone: r['timezone'] as String,
        color: r['color'] as int?,
        providerEventId: r['provider_event_id'] as String?,
        etag: r['etag'] as String?,
        revision: r['revision'] as int,
        updatedAt: _dt(r['updated_at'])!,
        deletedAt: _dt(r['deleted_at']),
        rrule: r['rrule'] as String?,
        exdates: _list(r['exdates']),
        reminders: _list(r['reminders']).map(int.parse).toList(),
        sticker: r['sticker'] as String?,
        countdown: (r['countdown'] as int? ?? 0) == 1,
        meetingUrl: r['meeting_url'] as String?,
        travelMinutes: r['travel_minutes'] as int?,
        attendees: _attendees(r['attendees']),
      );

  static List<Attendee> _attendees(Object? v) {
    if (v is! String || v.isEmpty) return const [];
    try {
      return [
        for (final x in jsonDecode(v) as List)
          Attendee.fromJson(x as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  static String? _attendeesJson(List<Attendee> a) =>
      a.isEmpty ? null : jsonEncode(a.map((x) => x.toJson()).toList());

  static List<String> _list(Object? v) =>
      v == null || (v as String).isEmpty ? const [] : v.split(',');

  void saveEvent(CalEvent e) {
    if (e.seriesId != null) throw ArgumentError('יש לשמור את הסדרה, לא מופע');
    if (e.title.trim().isEmpty) throw ArgumentError('כותרת ריקה');
    if (e.allDay) {
      if (e.startDate == null ||
          e.endDateExclusive == null ||
          !e.endDateExclusive!.isAfter(e.startDate!)) {
        throw ArgumentError('טווח תאריכים לא תקין');
      }
    } else if (e.startUtc == null ||
        e.endUtc == null ||
        e.endUtc!.isBefore(e.startUtc!)) {
      throw ArgumentError('טווח שעות לא תקין');
    }
    _sql.execute(
      '''INSERT INTO events(id, calendar_id, title, description, location, all_day, start_utc, end_utc,
           start_date, end_date, timezone, color, provider_event_id, etag, revision, updated_at, deleted_at,
           rrule, exdates, reminders, sticker, countdown, meeting_url, travel_minutes, attendees)
         VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
         ON CONFLICT(id) DO UPDATE SET calendar_id=excluded.calendar_id, title=excluded.title,
           description=excluded.description, location=excluded.location, all_day=excluded.all_day,
           start_utc=excluded.start_utc, end_utc=excluded.end_utc, start_date=excluded.start_date,
           end_date=excluded.end_date, timezone=excluded.timezone, color=excluded.color,
           revision=excluded.revision, updated_at=excluded.updated_at, deleted_at=excluded.deleted_at,
           rrule=excluded.rrule, exdates=excluded.exdates, reminders=excluded.reminders,
           sticker=excluded.sticker, countdown=excluded.countdown,
           meeting_url=excluded.meeting_url, travel_minutes=excluded.travel_minutes,
           attendees=excluded.attendees''',
      [
        e.id,
        e.calendarId,
        e.title.trim(),
        e.description,
        e.location,
        e.allDay ? 1 : 0,
        e.allDay ? null : _ms(e.startUtc),
        e.allDay ? null : _ms(e.endUtc),
        e.allDay ? e.startDate!.iso : null,
        e.allDay ? e.endDateExclusive!.iso : null,
        e.timezone,
        e.color,
        e.providerEventId,
        e.etag,
        e.revision,
        _ms(e.updatedAt),
        _ms(e.deletedAt),
        e.isRecurring ? e.rrule : null,
        e.exdates.isEmpty ? null : e.exdates.join(','),
        e.reminders.isEmpty ? null : e.reminders.join(','),
        e.sticker,
        e.countdown ? 1 : 0,
        e.meetingUrl,
        e.travelMinutes,
        _attendeesJson(e.attendees),
      ],
    );
    if (e.tentative ||
        e.categories.isNotEmpty ||
        e.isPrivate ||
        _meta.containsKey(metaKey(e))) {
      setEventMeta(
        metaKey(e),
        tentative: e.tentative,
        categories: e.categories,
        isPrivate: e.isPrivate,
      );
    }
    _log('event', e.id, 'upsert');
    notifyListeners();
  }

  CalEvent? event(String id) {
    final rs = _sql.select('SELECT * FROM events WHERE id = ?', [id]);
    return rs.isEmpty ? null : _eventFromRow(rs.first);
  }

  /// אירועים פעילים ביומנים גלויים שנוגעים בטווח הימים [from, toExclusive).
  List<CalEvent> eventsInRange(
    CivilDate from,
    CivilDate toExclusive, {
    bool includeHidden = false,
  }) {
    final fromMs = from.toLocalDateTime().toUtc().millisecondsSinceEpoch;
    final toMs = toExclusive.toLocalDateTime().toUtc().millisecondsSinceEpoch;
    final rs = _sql.select(
      '''SELECT e.* FROM events e JOIN calendars c ON c.id = e.calendar_id
         WHERE e.deleted_at IS NULL AND e.rrule IS NULL AND (? = 1 OR c.visible = 1) AND (
           (e.all_day = 0 AND e.start_utc < ? AND (e.end_utc > ? OR (e.end_utc = e.start_utc AND e.start_utc >= ?)))
           OR (e.all_day = 1 AND e.start_date < ? AND e.end_date > ?)
         )
         ORDER BY e.all_day DESC, e.start_utc, e.start_date, e.title''',
      [includeHidden ? 1 : 0, toMs, fromMs, fromMs, toExclusive.iso, from.iso],
    );
    final out = rs.map(_eventFromRow).toList();
    // סדרות חוזרות: פריסה למופעים בטווח
    final series = _sql.select(
      '''SELECT e.* FROM events e JOIN calendars c ON c.id = e.calendar_id
         WHERE e.deleted_at IS NULL AND e.rrule IS NOT NULL AND (? = 1 OR c.visible = 1)
           AND (e.start_utc < ? OR e.start_date < ?)''',
      [includeHidden ? 1 : 0, toMs, toExclusive.iso],
    ).map(_eventFromRow);
    for (final s in series) {
      final rec = Recurrence.decode(s.rrule);
      if (rec == null) continue;
      final start = s.occurrenceDate;
      final span =
          s.allDay ? s.endDateExclusive!.fixed - s.startDate!.fixed : 1;
      final ex = s.exdates.map(CivilDate.parse).toSet();
      for (final d in rec.occurrences(
        start,
        from.addDays(-span),
        toExclusive,
        exceptions: ex,
      )) {
        final occ = s.occurrenceOn(d);
        if (_overlaps(occ, from, toExclusive)) out.add(occ);
      }
    }
    if (series.isNotEmpty) {
      out.sort((a, b) {
        if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
        if (a.allDay) return a.startDate!.compareTo(b.startDate!);
        return a.startUtc!.compareTo(b.startUtc!);
      });
    }
    return out;
  }

  static bool _overlaps(CalEvent e, CivilDate from, CivilDate toExclusive) {
    if (e.allDay)
      return e.startDate!.isBefore(toExclusive) &&
          e.endDateExclusive!.isAfter(from);
    final f = from.toLocalDateTime(), t = toExclusive.toLocalDateTime();
    final s = e.startUtc!.toLocal(), en = e.endUtc!.toLocal();
    return s.isBefore(t) && (en.isAfter(f) || (en == s && !s.isBefore(f)));
  }

  /// ביטול מופע בודד של סדרה.
  void skipOccurrence(String seriesId, CivilDate d) {
    final s = event(seriesId);
    if (s == null) return;
    saveEvent(s.copyWith(exdates: [...s.exdates, d.iso]));
  }

  /// סיום סדרה לפני תאריך (מחיקת "מופע זה והבאים").
  void endSeriesBefore(String seriesId, CivilDate d) {
    final s = event(seriesId);
    if (s == null) return;
    final rec = Recurrence.decode(s.rrule)!;
    final until = d.addDays(-1);
    if (until.isBefore(s.occurrenceDate)) {
      trashEvent(seriesId);
    } else {
      saveEvent(s.copyWith(rrule: rec.withEnd(until: until).encode()));
    }
  }

  /// כל האירועים המקומיים השמורים (סדרות כאירוע אחד) - לייצוא.
  /// תבניות חכמות: אירועים קודמים שהכותרת שלהם מתחילה/מכילה את הטקסט,
  /// אחד לכל כותרת, האחרונים קודם.
  List<CalEvent> similarEvents(String text, {int limit = 3}) {
    final t = text.trim();
    if (t.length < 2) return const [];
    final rs = _sql.select(
      '''SELECT * FROM events WHERE deleted_at IS NULL AND title LIKE ?
           AND id NOT LIKE 'rtrash:%'
           ORDER BY updated_at DESC LIMIT 60''',
      ['%${t.replaceAll('%', '').replaceAll('_', '')}%'],
    );
    final seen = <String>{};
    final out = <CalEvent>[];
    for (final r in rs) {
      final e = _eventFromRow(r);
      if (seen.add(e.title.trim())) out.add(e);
      if (out.length >= limit) break;
    }
    out.sort(
      (a, b) => (b.title.startsWith(t) ? 1 : 0).compareTo(
        a.title.startsWith(t) ? 1 : 0,
      ),
    );
    return out;
  }

  List<CalEvent> allLocalEvents() => _sql
      .select(
        '''SELECT e.* FROM events e JOIN calendars c ON c.id = e.calendar_id
                 WHERE e.deleted_at IS NULL AND c.provider = 'local' ''',
      )
      .map(_eventFromRow)
      .toList();

  List<CalEvent> searchEvents(String query) {
    final q = '%${query.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rs = _sql.select(
      r'''SELECT * FROM events WHERE deleted_at IS NULL AND
          (title LIKE ? ESCAPE '\' OR description LIKE ? ESCAPE '\' OR location LIKE ? ESCAPE '\')
          ORDER BY COALESCE(start_utc, 0) DESC LIMIT 200''',
      [q, q, q],
    );
    return rs.map(_eventFromRow).toList();
  }

  /// עותק בסל המחזור של אירוע שנמחק מיומן האייפון / Google, כדי שאפשר יהיה לשחזר.
  static const remoteTrashPrefix = 'rtrash:';

  void trashRemoteCopy(CalEvent e) {
    final copy = CalEvent(
      id: '$remoteTrashPrefix${newId()}',
      calendarId: e.calendarId,
      title: e.title,
      description: e.description,
      location: e.location,
      allDay: e.allDay,
      startUtc: e.startUtc,
      endUtc: e.endUtc,
      startDate: e.startDate,
      endDateExclusive: e.endDateExclusive,
      timezone: e.timezone,
      color: e.color,
      updatedAt: DateTime.now().toUtc(),
      deletedAt: DateTime.now().toUtc(),
      reminders: e.reminders,
      meetingUrl: e.meetingUrl,
    );
    saveEvent(copy);
  }

  /// מחיקה לסל המחזור (30 יום).
  void trashEvent(String id) {
    _sql.execute(
      'UPDATE events SET deleted_at = ?, revision = revision + 1 WHERE id = ?',
      [DateTime.now().toUtc().millisecondsSinceEpoch, id],
    );
    _log('event', id, 'trash');
    notifyListeners();
  }

  void deleteEventHard(String id) {
    _sql.execute('DELETE FROM events WHERE id = ?', [id]);
    notifyListeners();
  }

  void restoreEvent(String id) {
    _sql.execute(
      'UPDATE events SET deleted_at = NULL, revision = revision + 1 WHERE id = ?',
      [id],
    );
    _log('event', id, 'restore');
    notifyListeners();
  }

  List<CalEvent> trashedEvents() => _sql
      .select(
        'SELECT * FROM events WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC',
      )
      .map(_eventFromRow)
      .toList();

  // ---------- מקורות חיצוניים (יומני מכשיר, Google) ----------

  /// מחליף את המטמון של ספק בחלון זמן: upsert ליומנים ולאירועים, ומחיקת אירועים
  /// שנעלמו מהמקור בתוך החלון. עסקה אטומית אחת.
  void replaceProviderWindow(
    String provider,
    List<CalendarInfo> calendars,
    List<CalEvent> events,
    CivilDate from,
    CivilDate toExclusive,
  ) {
    final fromMs = from.toLocalDateTime().toUtc().millisecondsSinceEpoch;
    final toMs = toExclusive.toLocalDateTime().toUtc().millisecondsSinceEpoch;
    _db.transaction(() {
      final keepCals = calendars.map((c) => c.id).toSet();
      for (final c in calendars) {
        _sql.execute(
          '''INSERT INTO calendars(id, provider, account_id, display_name, color, visible, writable, sort_order)
             VALUES (?,?,?,?,?,?,?,?)
             ON CONFLICT(id) DO UPDATE SET account_id=excluded.account_id, writable=excluded.writable''',
          [
            c.id,
            provider,
            c.accountId,
            c.displayName,
            c.color,
            c.visible ? 1 : 0,
            c.writable ? 1 : 0,
            c.sortOrder,
          ],
        );
      }
      // יומנים שנמחקו במקור
      final stale = _sql
          .select('SELECT id FROM calendars WHERE provider = ?', [provider])
          .map((r) => r['id'] as String)
          .where((id) => !keepCals.contains(id))
          .toList();
      final local = _sql.select(
        "SELECT id FROM calendars WHERE provider = 'local' ORDER BY sort_order LIMIT 1",
      );
      for (final id in stale) {
        _sql.execute(
          "DELETE FROM events WHERE calendar_id = ? AND id NOT LIKE 'rtrash:%'",
          [id],
        );
        // עותקים בסל המחזור של יומן שכבר לא קיים במקור: עוברים ליומן של
        // Calio (אפשר עדיין לשחזר); בלי יומן מקומי - נמחקים. אחרת מחיקת
        // היומן נכשלת (FOREIGN KEY) וכל הסנכרון נופל.
        if (local.isNotEmpty) {
          _sql.execute(
            'UPDATE events SET calendar_id = ? WHERE calendar_id = ?',
            [local.first['id'], id],
          );
        } else {
          _sql.execute('DELETE FROM events WHERE calendar_id = ?', [id]);
        }
        _sql.execute('DELETE FROM calendars WHERE id = ?', [id]);
      }
      // אירועים בחלון שאינם עוד במקור
      final ids = events.map((e) => e.id).toSet();
      final inWindow = _sql.select(
        '''SELECT e.id FROM events e JOIN calendars c ON c.id = e.calendar_id
           WHERE c.provider = ? AND (
             (e.all_day = 0 AND e.start_utc >= ? AND e.start_utc < ?) OR
             (e.all_day = 1 AND e.start_date >= ? AND e.start_date < ?))''',
        [provider, fromMs, toMs, from.iso, toExclusive.iso],
      );
      for (final r in inWindow) {
        final id = r['id'] as String;
        if (!ids.contains(id) && !id.startsWith(remoteTrashPrefix))
          _sql.execute('DELETE FROM events WHERE id = ?', [id]);
      }
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      for (final e in events) {
        _sql.execute(
          '''INSERT INTO events(id, calendar_id, title, description, location, all_day, start_utc, end_utc,
               start_date, end_date, timezone, color, provider_event_id, etag, revision, updated_at, deleted_at,
               reminders, meeting_url, attendees)
             VALUES (?,?,?,?,?,?,?,?,?,?,?,NULL,?,?,1,?,NULL,?,?,?)
             ON CONFLICT(id) DO UPDATE SET calendar_id=excluded.calendar_id, title=excluded.title,
               description=excluded.description, location=excluded.location, all_day=excluded.all_day,
               start_utc=excluded.start_utc, end_utc=excluded.end_utc, start_date=excluded.start_date,
               end_date=excluded.end_date, timezone=excluded.timezone, provider_event_id=excluded.provider_event_id,
               etag=excluded.etag, updated_at=excluded.updated_at, deleted_at=NULL,
               reminders=excluded.reminders, meeting_url=excluded.meeting_url,
               attendees=excluded.attendees''',
          [
            e.id,
            e.calendarId,
            e.title,
            e.description,
            e.location,
            e.allDay ? 1 : 0,
            e.allDay ? null : _ms(e.startUtc),
            e.allDay ? null : _ms(e.endUtc),
            e.allDay ? e.startDate!.iso : null,
            e.allDay ? e.endDateExclusive!.iso : null,
            e.timezone,
            e.providerEventId,
            e.etag,
            now,
            e.reminders.isEmpty ? null : e.reminders.join(','),
            e.meetingUrl,
            _attendeesJson(e.attendees),
          ],
        );
      }
    });
    notifyListeners();
  }

  /// הסרת העותק המקומי של ספק (ניתוק). לא נוגע במקור.
  void removeProviderData(String provider) {
    _db.transaction(() {
      _sql.execute(
        'DELETE FROM events WHERE calendar_id IN (SELECT id FROM calendars WHERE provider = ?)',
        [provider],
      );
      _sql.execute('DELETE FROM calendars WHERE provider = ?', [provider]);
    });
    _log('provider', provider, 'disconnect');
    notifyListeners();
  }

  // ---------- משימות ----------
  CalTask _taskFromRow(Row r) => CalTask(
        id: r['id'] as String,
        title: r['title'] as String,
        notes: r['notes'] as String?,
        dueDate: _cd(r['due_date']),
        completedAt: _dt(r['completed_at']),
        priority: r['priority'] as int,
        linkedEventId: r['linked_event_id'] as String?,
        updatedAt: _dt(r['updated_at'])!,
        deletedAt: _dt(r['deleted_at']),
        subtasks: _subtasks(r['subtasks']),
      );

  static List<Subtask> _subtasks(Object? v) {
    if (v is! String || v.isEmpty) return const [];
    try {
      return [
        for (final x in jsonDecode(v) as List)
          Subtask.fromJson(x as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  void saveTask(CalTask t) {
    if (t.title.trim().isEmpty) throw ArgumentError('כותרת ריקה');
    _sql.execute(
      '''INSERT INTO tasks(id, title, notes, due_date, completed_at, priority, linked_event_id, updated_at, deleted_at, subtasks)
         VALUES (?,?,?,?,?,?,?,?,?,?)
         ON CONFLICT(id) DO UPDATE SET title=excluded.title, notes=excluded.notes, due_date=excluded.due_date,
           completed_at=excluded.completed_at, priority=excluded.priority, updated_at=excluded.updated_at,
           deleted_at=excluded.deleted_at, subtasks=excluded.subtasks''',
      [
        t.id,
        t.title.trim(),
        t.notes,
        t.dueDate?.iso,
        _ms(t.completedAt),
        t.priority,
        t.linkedEventId,
        _ms(t.updatedAt),
        _ms(t.deletedAt),
        t.subtasks.isEmpty
            ? null
            : jsonEncode(t.subtasks.map((x) => x.toJson()).toList()),
      ],
    );
    _log('task', t.id, 'upsert');
    notifyListeners();
  }

  List<CalTask> tasks({bool includeCompleted = true}) => _sql
      .select(
        '''SELECT * FROM tasks WHERE deleted_at IS NULL ${includeCompleted ? '' : 'AND completed_at IS NULL'}
           ORDER BY completed_at IS NOT NULL, due_date IS NULL, due_date, priority DESC, updated_at DESC''',
      )
      .map(_taskFromRow)
      .toList();

  List<CalTask> tasksDueOn(CivilDate d) => _sql
      .select(
        'SELECT * FROM tasks WHERE deleted_at IS NULL AND due_date = ? ORDER BY completed_at IS NOT NULL, title',
        [d.iso],
      )
      .map(_taskFromRow)
      .toList();

  /// החלפת כל המשימות המיובאות מספק (מזהה שמתחיל ב-"prefix:") ברשימה חדשה.
  /// מחליף את המשימות של מקור; משימה שנמחקה ב-Calio נשארת מחוקה גם אם
  /// עדיין קיימת במקור (המחיקה שם נכשלה או לא הסתיימה). מחזיר את המזהים האלה,
  /// כדי לנסות שוב למחוק אותם במקור.
  Set<String> _tombstones() {
    final v = setting('tasks.tombstones');
    if (v == null || v.isEmpty) return {};
    return {for (final x in (jsonDecode(v) as List)) x as String};
  }

  void _setTombstones(Set<String> ids) => setSetting(
        'tasks.tombstones',
        jsonEncode(ids.toList().reversed.take(500).toList()),
      );

  List<String> replaceProviderTasks(String prefix, List<CalTask> tasks) {
    // נמחקו מהסל אבל עוד קיימים במקור: לא מוחזרים, ומנסים שוב למחוק במקור
    final tomb = _tombstones();
    final incoming = {for (final t in tasks) t.id};
    final stillThere = {
      for (final id in tomb)
        if (!id.startsWith('$prefix:') || incoming.contains(id)) id,
    };
    if (stillThere.length != tomb.length) _setTombstones(stillThere);
    final trashed = {
      for (final r in _sql.select(
        'SELECT id, deleted_at FROM tasks WHERE id LIKE ? AND deleted_at IS NOT NULL',
        ['$prefix:%'],
      ))
        r['id'] as String: r['deleted_at'] as int,
    };
    final again = <String>[];
    _sql.execute('BEGIN');
    try {
      _sql.execute("DELETE FROM tasks WHERE id LIKE ?", ['$prefix:%']);
      for (final t in tasks) {
        if (tomb.contains(t.id)) {
          again.add(t.id);
          continue;
        }
        final del = trashed[t.id];
        if (del != null) again.add(t.id);
        _sql.execute(
          '''INSERT INTO tasks(id, title, notes, due_date, completed_at, priority, updated_at, deleted_at)
             VALUES (?,?,?,?,?,?,?,?)''',
          [
            t.id,
            t.title.trim().isEmpty ? '(ללא כותרת)' : t.title,
            t.notes,
            t.dueDate?.iso,
            t.completedAt?.millisecondsSinceEpoch,
            t.priority,
            t.updatedAt.millisecondsSinceEpoch,
            del,
          ],
        );
      }
      _sql.execute('COMMIT');
    } catch (_) {
      _sql.execute('ROLLBACK');
      rethrow;
    }
    notifyListeners();
    return again;
  }

  void setTaskDone(CalTask t, bool done) => saveTask(
        done
            ? t.copyWith(completedAt: DateTime.now().toUtc())
            : t.copyWith(clearCompleted: true),
      );

  void postponeTask(CalTask t, CivilDate today) =>
      saveTask(t.copyWith(dueDate: today.addDays(1)));

  /// העברה אוטומטית של משימות פתוחות שעבר מועדן להיום (לפי בחירת המשתמש).
  int rollOverOverdueTasks(CivilDate today) {
    _sql.execute(
      'UPDATE tasks SET due_date = ?, updated_at = ? WHERE deleted_at IS NULL AND completed_at IS NULL AND due_date < ?',
      [today.iso, DateTime.now().toUtc().millisecondsSinceEpoch, today.iso],
    );
    final n = _sql.updatedRows;
    if (n > 0) notifyListeners();
    return n;
  }

  /// מזהה משימה השתנה במקור (מזהה ישן -> יציב): שומרים על מצבה (כולל מחיקה).
  void renameTaskId(String from, String to) {
    if (from == to) return;
    final exists = _sql.select('SELECT 1 FROM tasks WHERE id = ?', [
      to,
    ]).isNotEmpty;
    if (exists) return;
    _sql.execute('UPDATE tasks SET id = ? WHERE id = ?', [to, from]);
    moveTaskMeta(from, to);
  }

  /// הסרת יומן מקליאו (אחרי מחיקה במקור, או יומן מקומי) - עם האירועים שלו.
  void removeCalendar(String id) {
    _sql.execute('DELETE FROM events WHERE calendar_id = ?', [id]);
    _sql.execute('DELETE FROM calendars WHERE id = ?', [id]);
    notifyListeners();
  }

  int calendarEventCount(String id) => _sql.select(
        "SELECT COUNT(*) AS n FROM events WHERE calendar_id = ? AND id NOT LIKE 'rtrash:%'",
        [id],
      ).first['n'] as int;

  // ---------- שם, צבע, מדבקה והתראות של יומן ----------
  /// השם והצבע ביומן שמגיע מסנכרון: מהמקור (אייפון / Google), אלא אם נקבעו
  /// "רק בקליאו". מעבר חד-פעמי: שם/צבע ששונו בעבר בקליאו נשמרים כ"רק בקליאו".
  (String, int) syncedLook(
    String id,
    CalendarInfo? prev,
    String srcName,
    int srcColor,
  ) {
    if (prev != null && setting('callook1:$id') == null) {
      if (prev.displayName != srcName || prev.color != srcColor) {
        setSetting('calcustom:$id', '1');
      }
    }
    setSetting('callook1:$id', '1');
    if (prev != null && setting('calcustom:$id') == '1') {
      return (prev.displayName, prev.color);
    }
    return (srcName, srcColor);
  }

  bool calendarCustomLook(String id) => setting('calcustom:$id') == '1';
  void setCalendarCustomLook(String id, bool on) =>
      on ? setSetting('calcustom:$id', '1') : removeSetting('calcustom:$id');

  /// מדבקת היומן - לאירועים בלי מדבקה משלהם.
  // במטמון: נקרא לכל צ׳יפ בחודש
  final _calStickers = <String, String?>{};
  String? calendarSticker(String id) =>
      _calStickers.putIfAbsent(id, () => setting('calsticker:$id'));

  /// מדבקת האירוע, או של היומן שלו.
  String? stickerFor(CalEvent e) => e.sticker ?? calendarSticker(e.calendarId);

  void setCalendarSticker(String id, String? s) {
    s == null
        ? removeSetting('calsticker:$id')
        : setSetting('calsticker:$id', s);
    _calStickers.remove(id);
    notifyListeners();
  }

  /// התראות ליומן: null = לפי ההגדרה הכללית, true/false - קבוע ליומן.
  bool? calendarNotify(String id) => switch (setting('calnotify:$id')) {
        '1' => true,
        '0' => false,
        _ => null,
      };
  void setCalendarNotify(String id, bool? on) => on == null
      ? removeSetting('calnotify:$id')
      : setSetting('calnotify:$id', on ? '1' : '0');

  /// תזכורת קבועה (דקות לפני) לאירועים ביומן שאין להם תזכורת משלהם.
  int? calendarDefaultAlert(String id) =>
      int.tryParse(setting('calalert:$id') ?? '');
  void setCalendarDefaultAlert(String id, int? minutes) => minutes == null
      ? removeSetting('calalert:$id')
      : setSetting('calalert:$id', '$minutes');

  // ---------- שעה וחזרה למשימה (בהגדרות, לפי מזהה - שורדות סנכרון מהמקור) ----------
  static const _taskMetaKeys = ['taskalert:', 'taskrepeat:', 'tasknext:'];

  TaskRepeat? taskRepeat(String id) =>
      TaskRepeat.decode(setting('taskrepeat:$id'));

  void setTaskRepeat(String id, TaskRepeat? r) {
    if (r == null) {
      removeSetting('taskrepeat:$id');
    } else {
      setSetting('taskrepeat:$id', r.encode());
    }
    notifyListeners();
  }

  /// שעת המשימה ("HH:MM"), או null - מחיקה.
  void setTaskTime(String id, int? minutes) {
    if (minutes == null) {
      removeSetting('taskalert:$id');
    } else {
      setSetting(
        'taskalert:$id',
        '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}',
      );
    }
  }

  /// המשימה קיבלה מזהה חדש (מהמקור): השעה והחזרה עוברות איתה.
  void moveTaskMeta(String from, String to) {
    if (from == to) return;
    for (final k in _taskMetaKeys) {
      final v = setting('$k$from');
      if (v == null) continue;
      setSetting('$k$to', v);
      removeSetting('$k$from');
    }
  }

  void trashTask(String id) {
    _sql.execute('UPDATE tasks SET deleted_at = ? WHERE id = ?', [
      DateTime.now().toUtc().millisecondsSinceEpoch,
      id,
    ]);
    _log('task', id, 'trash');
    notifyListeners();
  }

  /// מתי נוצר פריט (הרישום הראשון ביומן השינויים), אם ידוע.
  DateTime? createdAt(String entity, String id) {
    final r = _sql.select(
      'SELECT MIN(at) AS at FROM change_log WHERE entity = ? AND entity_id = ?',
      [entity, id],
    );
    final at = r.isEmpty ? null : r.first['at'] as int?;
    return at == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(at, isUtc: true);
  }

  /// מחיקה סופית (משימה שהוחלפה במזהה מהמקור).
  void purgeTask(String id) {
    _sql.execute('DELETE FROM tasks WHERE id = ?', [id]);
    notifyListeners();
  }

  void restoreTask(String id) {
    _sql.execute('UPDATE tasks SET deleted_at = NULL WHERE id = ?', [id]);
    _log('task', id, 'restore');
    notifyListeners();
  }

  List<CalTask> trashedTasks() => _sql
      .select(
        'SELECT * FROM tasks WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC',
      )
      .map(_taskFromRow)
      .toList();

  /// ריקון פריטים שנמצאים בסל יותר מ-30 יום.
  int purgeTrash({DateTime? now}) {
    final cutoff = (now ?? DateTime.now())
        .toUtc()
        .subtract(trashRetention)
        .millisecondsSinceEpoch;
    var n = 0;
    _db.transaction(() {
      _sql.execute(
        'DELETE FROM events WHERE deleted_at IS NOT NULL AND deleted_at < ?',
        [cutoff],
      );
      n += _sql.updatedRows;
      // משימה מתזכורות אפל / Google שנמחקה ב-Calio ועוד לא נמחקה במקור:
      // זוכרים אותה, כדי שלא "תחזור" בסנכרון אחרי שהסל התרוקן
      final gone = [
        for (final r in _sql.select(
          "SELECT id FROM tasks WHERE deleted_at IS NOT NULL AND deleted_at < ? AND id LIKE '%:%'",
          [cutoff],
        ))
          r['id'] as String,
      ];
      if (gone.isNotEmpty) {
        _setTombstones({..._tombstones(), ...gone});
      }
      _sql.execute(
        'DELETE FROM tasks WHERE deleted_at IS NOT NULL AND deleted_at < ?',
        [cutoff],
      );
      n += _sql.updatedRows;
    });
    if (n > 0) notifyListeners();
    return n;
  }

  int changeLogCount() =>
      _sql.select('SELECT COUNT(*) AS n FROM change_log').first['n'] as int;

  // ---------- הגדרות ----------
  String? setting(String key) {
    final rs = _sql.select('SELECT value FROM settings WHERE key = ?', [key]);
    return rs.isEmpty ? null : rs.first['value'] as String;
  }

  /// מפתחות הגדרות לפי קידומת (למשל "georem:", "daysticker:").
  List<String> settingKeys(String prefix) => [
        for (final r in _sql.select(
          "SELECT key FROM settings WHERE key LIKE ? ESCAPE '\\'",
          ['${prefix.replaceAll('_', r'\_').replaceAll('%', r'\%')}%'],
        ))
          r['key'] as String,
      ];

  /// הגדרה שמשפיעה על התצוגה (מדבקה ליום) - מרעננת את המסכים.
  void setSettingAndNotify(String key, String value) {
    setSetting(key, value);
    notifyListeners();
  }

  void removeSetting(String key) =>
      _sql.execute('DELETE FROM settings WHERE key = ?', [key]);

  void setSetting(String key, String value) {
    _sql.execute(
      'INSERT INTO settings(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  Map<String, dynamic>? settingJson(String key) {
    final v = setting(key);
    return v == null ? null : jsonDecode(v) as Map<String, dynamic>;
  }
}
