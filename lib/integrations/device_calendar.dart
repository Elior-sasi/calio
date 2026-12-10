import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';

/// יומני המכשיר: EventKit באייפון (iCloud, Google ושאר החשבונות בהגדרות iOS),
/// Calendar Provider באנדרואיד. סעיפים 5, 5.2.
///
/// מודל: מקור האמת הוא יומן המכשיר. Calio שומר עותק מטמון בחלון זמן, מעדכן אותו
/// בפתיחה, בחזרה לאפליקציה ובכל שינוי ביומן, וכותב שינויים ישירות למכשיר.
class DeviceCalendarService extends ChangeNotifier {
  static const provider = 'device';
  static const _channel = MethodChannel('calio/device_calendar');

  final CalioRepository repo;
  final CivilDate Function() today;

  DeviceCalendarService(this.repo, {required this.today}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') scheduleSync();
      return null;
    });
  }

  bool get connected => repo.setting('device.connected') == '1';
  DateTime? get lastSync {
    final v = repo.setting('device.lastSync');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(int.parse(v));
  }

  String? lastError;
  bool syncing = false;

  /// האם הפלטפורמה תומכת (ב-Web ובבדיקות ללא מוק - לא).
  static bool get supportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<String> status() async =>
      await _channel.invokeMethod<String>('status') ?? 'unknown';

  /// בקשת הרשאה וחיבור. מחזיר false אם המשתמש סירב.
  Future<bool> connect() async {
    final ok = await _channel.invokeMethod<bool>('requestAccess') ?? false;
    if (!ok) {
      lastError = 'אין הרשאה ליומן. אפשר לאשר בהגדרות המכשיר ← Calio ← יומנים.';
      notifyListeners();
      return false;
    }
    repo.setSetting('device.connected', '1');
    await sync();
    return true;
  }

  /// ניתוק: מסיר את העותק המקומי בלבד. לא נוגע ביומן המכשיר.
  void disconnect() {
    repo.setSetting('device.connected', '0');
    repo.removeProviderData(provider);
    notifyListeners();
  }

  Timer? _debounce;
  void scheduleSync() {
    if (!connected) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), sync);
  }

  /// חלון המטמון: חודשיים אחורה, שנה וחודש קדימה.
  (CivilDate, CivilDate) get window =>
      (today().addDays(-62), today().addDays(400));

  Future<void> sync() async {
    if (!connected || syncing) return;
    syncing = true;
    notifyListeners();
    try {
      final rawCals =
          await _channel.invokeListMethod<Map<Object?, Object?>>('calendars') ??
              const [];
      final existing = {for (final c in repo.calendars()) c.id: c};
      final calendars = <CalendarInfo>[];
      var order = 100;
      // יומני Google שמגיעים גם בחיבור הישיר של קליאו - מוצגים פעם אחת, מהחיבור
      // הישיר (שם קליאו יודע מי הוסיף, ומשנה שם וצבע ב-Google). העותק שמגיע
      // דרך חשבון ה-Gmail באייפון לא נכנס.
      final direct = repo.setting('google.connected') == '1'
          ? {
              for (final c in repo.calendars())
                if (c.provider == 'google')
                  for (final n
                      in (repo.setting('calsrcname:${c.id}') ?? c.displayName)
                          .split('\n'))
                    n.trim().toLowerCase(),
            }
          : const <String>{};
      final skipped = <String>{};
      for (final m in rawCals) {
        final id = '$provider:${m['id']}';
        if (m['kind'] == 'google' &&
            direct.contains(
              (m['title'] as String? ?? '').trim().toLowerCase(),
            )) {
          skipped.add(id);
          continue;
        }
        // סוג היומן לפי EventKit (מינוי / ימי הולדת / iCloud / Google...)
        if (m['kind'] case final String k) repo.setSetting('calkind:$id', k);
        final prev = existing[id];
        // שם וצבע מהמקור (שינוי באייפון מגיע לקליאו), אלא אם "רק בקליאו"
        if (m['immutable'] == true) repo.setSetting('calimm:$id', '1');
        final (name, color) = repo.syncedLook(
          id,
          prev,
          m['title'] as String? ?? '',
          snapToPalette(m['color'] as int? ?? 0xFF419CF5),
        );
        calendars.add(
          CalendarInfo(
            id: id,
            provider: provider,
            accountId: m['source'] as String?,
            displayName: name,
            color: color,
            visible: prev?.visible ?? true,
            writable: m['writable'] as bool? ?? false,
            sortOrder: prev?.sortOrder ?? order++,
          ),
        );
      }
      final (from, to) = window;
      final rawEvents =
          await _channel.invokeListMethod<Map<Object?, Object?>>('events', {
                'from': from.toLocalDateTime().millisecondsSinceEpoch,
                'to': to.toLocalDateTime().millisecondsSinceEpoch,
                'calendarIds': const <String>[],
              }) ??
              const [];
      final events = rawEvents
          .map(eventFromNative)
          .whereType<CalEvent>()
          .where((e) => !skipped.contains(e.calendarId))
          .toList();
      // חוק החזרה של כל סדרה (לעורך: הצגה ושינוי, "רק הזה" / "גם הבאים")
      final seenRules = <String>{};
      for (final m in rawEvents) {
        if (m['id'] case final String nid
            when m['rrule'] is String && seenRules.add(nid)) {
          repo.setSetting('devrrule:$nid', m['rrule'] as String);
        }
      }
      repo.replaceProviderWindow(provider, calendars, events, from, to);
      repo.setSetting(
        'device.lastSync',
        DateTime.now().millisecondsSinceEpoch.toString(),
      );
      lastError = null;
    } on PlatformException catch (e) {
      lastError = e.message ?? e.code;
    } on MissingPluginException {
      lastError = 'יומני המכשיר אינם זמינים בפלטפורמה הזו';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// המרת אירוע מהמכשיר. מזהה מקומי יציב לכל מופע: device:<id>:<start>.
  static CalEvent? eventFromNative(Map<Object?, Object?> m) {
    final nativeId = m['id'] as String?;
    final start = m['start'] as int?;
    final end = m['end'] as int?;
    final calId = m['calendarId'] as String?;
    if (nativeId == null || start == null || end == null || calId == null)
      return null;
    final allDay = m['allDay'] as bool? ?? false;
    final common = (
      id: '$provider:$nativeId:$start',
      calendarId: '$provider:$calId',
      title: (m['title'] as String?)?.trim().isNotEmpty == true
          ? (m['title'] as String).trim()
          : '(ללא כותרת)',
    );
    final updated = DateTime.now().toUtc();
    if (allDay) {
      final s = civilFromAllDayMs(start, isEnd: false);
      var e = civilFromAllDayMs(end, isEnd: true);
      if (!e.isAfter(s)) e = s.addDays(1);
      return CalEvent(
        id: common.id,
        calendarId: common.calendarId,
        title: common.title,
        description: m['notes'] as String?,
        location: m['location'] as String?,
        allDay: true,
        startDate: s,
        endDateExclusive: e,
        timezone: (m['tz'] as String?) ?? 'Asia/Jerusalem',
        providerEventId: nativeId,
        etag: 'occ:$start',
        updatedAt: updated,
        reminders: _alarms(m),
        attendees: _attendees(m),
      );
    }
    return CalEvent(
      id: common.id,
      calendarId: common.calendarId,
      title: common.title,
      description: m['notes'] as String?,
      location: m['location'] as String?,
      allDay: false,
      startUtc: DateTime.fromMillisecondsSinceEpoch(start, isUtc: true),
      endUtc: DateTime.fromMillisecondsSinceEpoch(
        end < start ? start : end,
        isUtc: true,
      ),
      timezone: (m['tz'] as String?) ?? 'Asia/Jerusalem',
      providerEventId: nativeId,
      etag: 'occ:$start',
      updatedAt: updated,
      reminders: _alarms(m),
      attendees: _attendees(m),
    );
  }

  static List<Attendee> _attendees(Map m) => [
        for (final a in (m['attendees'] as List? ?? const []))
          if (a is Map && (a['e'] as String? ?? '').isNotEmpty)
            Attendee(
              a['e'] as String,
              name: (a['n'] as String?)?.isEmpty ?? true
                  ? null
                  : a['n'] as String,
              status: a['s'] as String? ?? 'needsAction',
              self: a['me'] == true,
            ),
      ];

  static List<int> _alarms(Map m) => ((m['alarms'] as List?) ?? const [])
      .map((x) => (x as num).toInt())
      .toSet()
      .toList();

  /// אירוע יום שלם: באנדרואיד הוא בחצות UTC, ב-iOS בחצות מקומית (והסיום 23:59:59).
  @visibleForTesting
  static CivilDate civilFromAllDayMs(int ms, {required bool isEnd}) {
    final utc = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    if (utc.hour == 0 && utc.minute == 0 && utc.second == 0)
      return CivilDate(utc.year, utc.month, utc.day);
    final local = DateTime.fromMillisecondsSinceEpoch(ms);
    final d = CivilDate(local.year, local.month, local.day);
    final atMidnight =
        local.hour == 0 && local.minute == 0 && local.second == 0;
    return isEnd && !atMidnight ? d.addDays(1) : d;
  }

  /// כתיבה ליומן המכשיר (יצירה או עדכון), ואז רענון המטמון.
  /// יומן "Calio" בתוך יומני האייפון (iCloud) - יוצר אם אין, ומחזיר את המזהה ב-Calio.
  Future<String?> ensureCalioCalendar() async {
    if (!connected && !await connect()) return null;
    final id = await _channel.invokeMethod<String>('ensureCalendar', {
      'title': 'Calio',
    });
    if (id == null) return null;
    await sync();
    return '$provider:$id';
  }

  /// חוק החזרה (בפורמט של Calio) של אירוע מיומן האייפון, או null.
  static String? ruleOf(CalioRepository repo, CalEvent e) {
    if (!e.calendarId.startsWith('$provider:') || e.providerEventId == null) {
      return null;
    }
    final r = repo.setting('devrrule:${e.providerEventId}');
    return r == null || r.isEmpty ? null : r;
  }

  /// [rrule]: null = בלי שינוי בחזרה; '' = הסרת החזרה; אחרת חוק חדש.
  /// [span]: אירוע חוזר - 'one' רק המופע, 'next' גם הבאים, 'all' כל הסדרה.
  /// [lat]/[lon]: מיקום עם קואורדינטות (מפה וזמן יציאה ביומן של אפל).
  Future<void> saveToDevice(
    CalEvent e, {
    String? rrule,
    String span = 'one',
    double? lat,
    double? lon,
  }) async {
    final nativeCal = e.calendarId.substring(provider.length + 1);
    final occ = e.etag != null && e.etag!.startsWith('occ:')
        ? int.tryParse(e.etag!.substring(4))
        : null;
    final int start, end;
    if (e.allDay) {
      // אנדרואיד מחייב יום שלם בחצות UTC; iOS עובד בחצות מקומית.
      final android = defaultTargetPlatform == TargetPlatform.android;
      start = (android
              ? e.startDate!.toUtcMidnight()
              : e.startDate!.toLocalDateTime())
          .millisecondsSinceEpoch;
      // iOS: סוף של אירוע יום שלם הוא הרגע האחרון של היום האחרון
      // (23:59:59). חצות של היום שאחרי נחשב אצל EventKit עוד יום - כל
      // שמירה/גרירה הוסיפה יום (28 הפך ל-28-29, גם אחרי תיקון בעורך)
      end = (android
              ? e.endDateExclusive!.toUtcMidnight()
              : e.endDateExclusive!.toLocalDateTime().subtract(
                    const Duration(seconds: 1),
                  ))
          .millisecondsSinceEpoch;
    } else {
      start = e.startUtc!.millisecondsSinceEpoch;
      end = e.endUtc!.millisecondsSinceEpoch;
    }
    await _channel.invokeMethod<String>('saveEvent', {
      if (e.providerEventId != null) 'id': e.providerEventId,
      if (occ != null) 'occurrenceStart': occ,
      'calendarId': nativeCal,
      'title': e.title,
      'notes': e.description,
      'location': e.location,
      'allDay': e.allDay,
      'start': start,
      'end': end,
      if (rrule != null) 'rrule': rrule,
      if (span == 'next') 'span': 'future',
      // כל הסדרה: הצד של iOS מחיל את השינוי (באותו הפרש) על המופע הראשון
      if (span == 'all') 'span': 'all',
      if (lat != null && lon != null) ...{'lat': lat, 'lon': lon},
    });
    if (rrule != null && e.providerEventId != null) {
      repo.setSetting('devrrule:${e.providerEventId}', rrule);
    }
    await sync();
  }

  /// פותח את מסך האירוע של אפל, שבו אפשר לענות להזמנה (אפל לא מאפשרת לענות מאפליקציה אחרת).
  Future<bool> showNative(CalEvent e) async {
    final occ = e.etag != null && e.etag!.startsWith('occ:')
        ? int.tryParse(e.etag!.substring(4))
        : null;
    return await _channel.invokeMethod<bool>('showEvent', {
          'id': e.providerEventId,
          if (occ != null) 'occurrenceStart': occ,
        }) ??
        false;
  }

  /// [span]: 'one' רק המופע, 'next' המופע והבאים, 'all' כל הסדרה.
  Future<void> deleteFromDevice(CalEvent e, {String span = 'one'}) async {
    final occ = e.etag != null && e.etag!.startsWith('occ:')
        ? int.tryParse(e.etag!.substring(4))
        : null;
    await _channel.invokeMethod<bool>('deleteEvent', {
      'id': e.providerEventId,
      if (occ != null) 'occurrenceStart': occ,
      if (span == 'next') 'span': 'future',
      if (span == 'all') 'span': 'all',
    });
    await sync();
  }

  /// מחיקה מרוכזת: הכל בפעולה אחת ביומן האייפון - אם משהו נכשל, שום דבר לא נמחק
  /// (נזרקת שגיאה).
  Future<void> deleteManyFromDevice(List<CalEvent> list) async {
    if (list.isEmpty) return;
    await _channel.invokeMethod<bool>('deleteEvents', {
      'items': [
        for (final e in list)
          {
            'id': e.providerEventId,
            if (e.etag != null && e.etag!.startsWith('occ:'))
              'occurrenceStart': int.tryParse(e.etag!.substring(4)),
          },
      ],
    });
    await sync();
  }

  // ---------- ניהול יומנים במכשיר ----------
  String _nid(String calId) => calId.substring(provider.length + 1);

  /// שם וצבע ביומן המכשיר (באנדרואיד - רק השם; הצבע שמור למערכת הסנכרון).
  Future<bool> updateCalendarLook(
    String calId, {
    required String name,
    required int color,
  }) async =>
      await _channel.invokeMethod<bool>('updateCalendar', {
        'id': _nid(calId),
        'title': name,
        'color': color,
      }) ??
      false;

  /// יומן חדש ב-iCloud (או בחשבון ברירת המחדל). רק באייפון.
  Future<String?> createCalendar(String name, int color) async {
    final nid = await _channel.invokeMethod<String>('createCalendar', {
      'title': name,
      'color': color,
    });
    return nid == null ? null : '$provider:$nid';
  }

  Future<bool> deleteCalendar(String calId) async =>
      await _channel.invokeMethod<bool>('deleteCalendar', {
        'id': _nid(calId),
      }) ??
      false;

  /// אפשר לשנות את היומן במקור (לא חגים / ימי הולדת / מינוי).
  bool canEditSource(String calId) =>
      repo.setting('calimm:$calId') != '1' &&
      defaultTargetPlatform == TargetPlatform.iOS;
  bool get canCreate => defaultTargetPlatform == TargetPlatform.iOS;
}
