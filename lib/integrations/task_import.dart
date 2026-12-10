import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/holidays.dart';
import '../domain/models.dart';
import '../domain/task_repeat.dart';
import 'google_calendar.dart';

/// ייבוא משימות מ-Apple (אפליקציית התזכורות) ומ-Google Tasks.
/// המשימות נשמרות עם מזהה "reminder:..." / "gtask:<list>:<id>", מתעדכנות
/// בכל סנכרון, וסימון "בוצע" ב-Calio נכתב בחזרה למקור.
/// סמסונג: לאפליקציית התזכורות של סמסונג אין ממשק פתוח - מסנכרנים דרך
/// Google Tasks (או חשבון Microsoft) ומייבאים משם.
class TaskImportService extends ChangeNotifier {
  static const applePrefix = 'reminder';
  static const googlePrefix = 'gtask';
  static const samsungPrefix = 'samsung';
  static const _channel = MethodChannel('calio/device_calendar');
  static const _tasksApi = 'https://tasks.googleapis.com/tasks/v1';

  final CalioRepository repo;
  final GoogleCalendarService google;
  TaskImportService(this.repo, this.google);

  bool get appleEnabled => repo.setting('tasks.apple') == '1';
  bool get googleEnabled => repo.setting('tasks.google') == '1';
  bool get samsungEnabled => repo.setting('tasks.samsung') == '1';

  static bool get samsungSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// מה נמצא בניסיון האחרון לקרוא משימות מסמסונג (לאבחון במכשיר אמיתי).
  String? samsungReport;

  Future<bool> enableSamsung() async {
    try {
      final ok = await _channel.invokeMethod<bool>('requestAccess') ?? false;
      if (!ok) {
        lastError = 'צריך הרשאת יומן כדי לקרוא משימות מסמסונג';
        notifyListeners();
        return false;
      }
      repo.setSetting('tasks.samsung', '1');
      await sync();
      return true;
    } on PlatformException catch (e) {
      lastError = e.message;
      notifyListeners();
      return false;
    }
  }

  void disableSamsung() {
    repo.setSetting('tasks.samsung', '0');
    repo.replaceProviderTasks(samsungPrefix, const []);
    notifyListeners();
  }

  Future<void> _syncSamsung() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('samsungTasks');
    final rows = ((res?['rows'] as List?) ?? const [])
        .map((r) => (r as Map).cast<String, dynamic>())
        .toList();
    final errors = ((res?['errors'] as List?) ?? const []).cast<String>();
    final tasks = <CalTask>[];
    for (final r in rows) {
      final t = samsungTask(r);
      if (t != null) tasks.add(t);
    }
    samsungReport = 'נמצאו ${tasks.length} משימות'
        '${errors.isEmpty ? '' : ' · לא נגיש: ${errors.length} מקורות'}';
    if (tasks.isEmpty && errors.isNotEmpty) {
      lastError =
          'סמסונג לא מאפשרת גישה למשימות במכשיר הזה. אפשר לסנכרן את התזכורות של סמסונג עם Google Tasks ולייבא משם';
    }
    repo.replaceProviderTasks(samsungPrefix, tasks);
  }

  /// מיפוי שורה ממקור של סמסונג. שמות העמודות לא מתועדים - בודקים כמה אפשרויות.
  @visibleForTesting
  static CalTask? samsungTask(Map<String, dynamic> r) {
    T? pick<T>(List<String> keys) {
      for (final k in keys) {
        final v = r[k];
        if (v is T) return v;
      }
      return null;
    }

    if ((pick<int>(['deleted', 'is_deleted']) ?? 0) == 1) return null;
    final title = pick<String>(['subject', 'title', 'text', 'name'])?.trim();
    if (title == null || title.isEmpty) return null;
    final id = pick<int>(['_id', 'id'])?.toString() ??
        pick<String>(['uuid', 'id', '_id']) ??
        title;
    final dueMs = pick<int>([
      'due_date',
      'utc_due_date',
      'dueDate',
      'due_time',
      'time',
    ]);
    final done =
        (pick<int>(['complete', 'completed', 'is_completed', 'status']) ?? 0) ==
            1;
    final src =
        (r['_source'] as String?)?.contains('reminder') == true ? 'r' : 'c';
    return CalTask(
      id: '$samsungPrefix:$src:$id',
      title: title,
      notes: pick<String>(['body', 'notes', 'description']),
      dueDate: dueMs == null || dueMs <= 0
          ? null
          : CivilDate.fromDateTime(DateTime.fromMillisecondsSinceEpoch(dueMs)),
      completedAt: done ? DateTime.now().toUtc() : null,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  bool syncing = false;
  bool _needsConsent = false;
  String? lastError;
  DateTime? lastSync;

  static bool get appleSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> enableApple() async {
    try {
      final ok = await _channel.invokeMethod<bool>('remindersRequest') ?? false;
      if (!ok) {
        lastError = 'אין הרשאה לתזכורות. אפשר לאשר בהגדרות האייפון ← Calio';
        notifyListeners();
        return false;
      }
      repo.setSetting('tasks.apple', '1');
      await sync();
      return true;
    } on PlatformException catch (e) {
      lastError = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> enableGoogle() async {
    if (!google.connected) {
      final ok = await google.connect();
      if (!ok) return false;
    }
    repo.setSetting('tasks.google', '1');
    await sync();
    if (_needsConsent) {
      // החשבון חובר לפני שנוספה הרשאת המשימות - אישור מחדש פעם אחת
      if (await google.connect()) await sync();
    }
    return lastError == null;
  }

  void disableApple() {
    repo.setSetting('tasks.apple', '0');
    repo.replaceProviderTasks(applePrefix, const []);
    notifyListeners();
  }

  void disableGoogle() {
    repo.setSetting('tasks.google', '0');
    repo.replaceProviderTasks(googlePrefix, const []);
    notifyListeners();
  }

  Future<void> sync() async {
    if (syncing) return;
    syncing = true;
    lastError = null;
    _needsConsent = false;
    notifyListeners();
    try {
      if (appleEnabled && appleSupported) await _syncApple();
      if (googleEnabled && google.connected) await _syncGoogle();
      if (samsungEnabled && samsungSupported) await _syncSamsung();
      lastSync = DateTime.now();
    } on GoogleApiException catch (e) {
      _needsConsent = e.status == 403 && e.body.contains('insufficient');
      lastError = e.status == 403
          ? 'צריך להתחבר שוב ל-Google כדי לאשר גישה למשימות'
          : 'Google Tasks: שגיאה ${e.status}';
    } catch (e) {
      lastError = friendlyError(e);
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// משימות חוזרות מהמקור (סימון "בוצע" מעביר אותן למועד הבא).
  final Set<String> recurringIds = {};

  bool isRecurring(CalTask t) => recurringIds.contains(t.id);

  Future<void> _syncApple() async {
    final list =
        await _channel.invokeListMethod<Map<dynamic, dynamic>>('reminders') ??
            const [];
    recurringIds
      ..removeWhere((id) => id.startsWith('$applePrefix:'))
      ..addAll([
        for (final r in list)
          if (r['recurring'] == true) '$applePrefix:${r['id']}',
      ]);
    // מזהה ישן (משתנה בסנכרון iCloud) -> יציב: משימה שנמחקה לא חוזרת
    for (final r in list) {
      final lid = r['lid'] as String?;
      if (lid != null && lid != r['id']) {
        repo.renameTaskId('$applePrefix:$lid', '$applePrefix:${r['id']}');
      }
    }
    final again = repo.replaceProviderTasks(applePrefix, [
      for (final r in list) appleTask(r.cast<String, dynamic>()),
    ]);
    // נמחקו ב-Calio אבל עדיין בתזכורות - מנסים שוב למחוק שם
    for (final id in again) {
      try {
        await _channel.invokeMethod('reminderDelete', {
          'id': id.substring(applePrefix.length + 1),
        });
      } catch (e) {
        lastError = 'מחיקה בתזכורות של אפל נכשלה - ננסה שוב בסנכרון הבא';
      }
    }
  }

  @visibleForTesting
  static CalTask appleTask(Map<String, dynamic> r) {
    final due = r['due'] as String?;
    final done = r['completed'] == true;
    final at = r['completedAt'] as int?;
    final p = r['priority'] as int? ?? 0;
    return CalTask(
      id: '$applePrefix:${r['id']}',
      title: (r['title'] as String?) ?? '',
      notes: r['notes'] as String?,
      dueDate: due == null ? null : CivilDate.parse(due),
      completedAt: done
          ? (at == null
              ? DateTime.now().toUtc()
              : DateTime.fromMillisecondsSinceEpoch(at, isUtc: true))
          : null,
      priority: p >= 1 && p <= 4 ? 1 : 0, // 1-4 = גבוהה ב-EventKit
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> _syncGoogle() async {
    final lists = await google.callApi(
      'GET',
      '$_tasksApi/users/@me/lists',
      query: const {'maxResults': '100'},
    );
    final out = <CalTask>[];
    for (final l
        in (lists['items'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final lid = l['id'] as String;
      String? page;
      do {
        final res = await google.callApi(
          'GET',
          '$_tasksApi/lists/${Uri.encodeComponent(lid)}/tasks',
          query: {
            'maxResults': '100',
            'showCompleted': 'true',
            'showHidden': 'true',
            if (page != null) 'pageToken': page,
          },
        );
        for (final t in (res['items'] as List? ?? const [])
            .cast<Map<String, dynamic>>()) {
          if (t['deleted'] == true) continue;
          out.add(googleTask(lid, t));
        }
        page = res['nextPageToken'] as String?;
      } while (page != null);
    }
    final again = repo.replaceProviderTasks(googlePrefix, out);
    for (final id in again) {
      try {
        final (lid, tid) = _googleIds(id);
        await google.callApi(
          'DELETE',
          '$_tasksApi/lists/${Uri.encodeComponent(lid)}/tasks/${Uri.encodeComponent(tid)}',
        );
      } catch (e) {
        lastError = 'מחיקה ב-Google Tasks נכשלה - ננסה שוב בסנכרון הבא';
      }
    }
  }

  @visibleForTesting
  static CalTask googleTask(String listId, Map<String, dynamic> t) {
    final due = t['due'] as String?; // RFC3339, תאריך בלבד (חצות UTC)
    final done = t['status'] == 'completed';
    return CalTask(
      id: '$googlePrefix:$listId:${t['id']}',
      title: (t['title'] as String?) ?? '',
      notes: t['notes'] as String?,
      dueDate: due == null ? null : CivilDate.parse(due.substring(0, 10)),
      completedAt: done
          ? (DateTime.tryParse(t['completed'] as String? ?? '')?.toUtc() ??
              DateTime.now().toUtc())
          : null,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// לאן הולכת משימה חדשה: 'calio' (מקומית), 'apple' (התזכורות), 'google'.
  String get newTasksTarget {
    final v = repo.setting('tasks.target') ?? 'calio';
    if (v == 'apple' && !(appleEnabled && appleSupported)) return 'calio';
    if (v == 'google' && !(googleEnabled && google.connected)) return 'calio';
    return v;
  }

  set newTasksTarget(String v) {
    repo.setSetting('tasks.target', v);
    notifyListeners();
  }

  /// משימה חדשה - ביעד שנבחר (סנכרון דו-כיווני, כמו ב-Calendars).
  Future<String> create(CalTask t) async {
    final target = newTasksTarget;
    if (target == 'calio') {
      repo.saveTask(t);
      return t.id;
    }
    repo.saveTask(t); // מיד, כדי שתופיע; מוחלפת במזהה מהמקור
    try {
      final remoteId = target == 'apple'
          ? await _saveApple(t, null)
          : await _saveGoogle(t, null, null);
      if (remoteId == null) return t.id;
      repo.purgeTask(t.id);
      repo.saveTask(t.copyWith(id: remoteId));
      repo.moveTaskMeta(t.id, remoteId);
      return remoteId;
    } catch (e) {
      lastError = 'השמירה במקור נכשלה: $e';
      notifyListeners();
      return t.id;
    }
  }

  /// שמירת עריכה: מקומית מיד, ובמקור (תזכורות / Google) ברקע.
  Future<void> save(CalTask t) async {
    repo.saveTask(t);
    try {
      if (t.id.startsWith('$applePrefix:')) {
        await _saveApple(t, t.id.substring(applePrefix.length + 1));
      } else if (t.id.startsWith('$googlePrefix:')) {
        final (lid, tid) = _googleIds(t.id);
        await _saveGoogle(t, lid, tid);
      }
    } catch (e) {
      lastError = 'העדכון במקור נכשל: $e';
      notifyListeners();
    }
  }

  /// מחיקה: לסל מקומית, ומחיקה מהמקור.
  Future<void> trash(CalTask t) async {
    repo.trashTask(t.id);
    try {
      if (t.id.startsWith('$applePrefix:')) {
        await _channel.invokeMethod('reminderDelete', {
          'id': t.id.substring(applePrefix.length + 1),
        });
      } else if (t.id.startsWith('$googlePrefix:')) {
        final (lid, tid) = _googleIds(t.id);
        await google.callApi(
          'DELETE',
          '$_tasksApi/lists/${Uri.encodeComponent(lid)}/tasks/${Uri.encodeComponent(tid)}',
        );
      }
    } catch (e) {
      lastError = 'המחיקה במקור נכשלה: $e';
      notifyListeners();
    }
  }

  (String, String) _googleIds(String id) {
    final rest = id.substring(googlePrefix.length + 1);
    final i = rest.indexOf(':');
    return (rest.substring(0, i), rest.substring(i + 1));
  }

  Future<String?> _saveApple(CalTask t, String? id) async {
    final r = await _channel.invokeMethod<String>('reminderSave', {
      if (id != null) 'id': id,
      'title': t.title,
      'notes': t.notes,
      'due': t.dueDate?.iso,
      'done': t.done,
      'priority': t.priority,
    });
    return r == null ? null : '$applePrefix:$r';
  }

  Future<String?> _saveGoogle(CalTask t, String? listId, String? id) async {
    final body = {
      'title': t.title,
      'notes': t.notes,
      'due': t.dueDate == null ? null : '${t.dueDate!.iso}T00:00:00.000Z',
      'status': t.done ? 'completed' : 'needsAction',
    };
    if (listId != null && id != null) {
      await google.callApi(
        'PATCH',
        '$_tasksApi/lists/${Uri.encodeComponent(listId)}/tasks/${Uri.encodeComponent(id)}',
        body: body,
      );
      return null;
    }
    final res = await google.callApi(
      'POST',
      '$_tasksApi/lists/@default/tasks',
      body: body,
    );
    final newId = res['id'] as String?;
    if (newId == null) return null;
    // מזהה הרשימה האמיתי (ל-%40default אין מזהה קבוע)
    final lists = await google.callApi(
      'GET',
      '$_tasksApi/users/@me/lists',
      query: const {'maxResults': '1'},
    );
    final first = (lists['items'] as List?)?.firstOrNull as Map?;
    final lid = first?['id'] as String? ?? '@default';
    return '$googlePrefix:$lid:$newId';
  }

  /// סימון בוצע/לא בוצע: מקומית מיד, ובמקור (תזכורות / Google) ברקע.
  Future<void> setDone(CalTask t, bool done) async {
    // ביטול סימון של מועד שסומן מראש: המועד חוזר להיות מועד עתידי של הסדרה
    if (!done && repo.setting('taskahead:${t.id}') != null) {
      _undoAhead(t);
      return;
    }
    repo.setTaskDone(t, done);
    if (done) {
      await _spawnNext(t);
    } else {
      _unspawn(t);
    }
    try {
      if (t.id.startsWith('$applePrefix:')) {
        await _channel.invokeMethod('reminderSetDone', {
          'id': t.id.substring(applePrefix.length + 1),
          'done': done,
        });
      } else if (t.id.startsWith('$googlePrefix:')) {
        final rest = t.id.substring(googlePrefix.length + 1);
        final i = rest.indexOf(':');
        final lid = rest.substring(0, i), tid = rest.substring(i + 1);
        await google.callApi(
          'PATCH',
          '$_tasksApi/lists/${Uri.encodeComponent(lid)}/tasks/${Uri.encodeComponent(tid)}',
          body: done
              ? {'status': 'completed'}
              : {'status': 'needsAction', 'completed': null},
        );
      }
    } catch (e) {
      lastError = 'העדכון במקור נכשל: $e';
      notifyListeners();
    }
  }

  static final _holidays = HolidayCalendar();

  /// היום (מהיומן - כך גם בבדיקות עם תאריך קבוע).
  CivilDate Function() today = () => CivilDate.fromDateTime(DateTime.now());

  /// חוזרת (בקליאו, או תזכורת חוזרת של האייפון).
  bool isRepeating(CalTask t) =>
      isRecurring(t) || repo.taskRepeat(t.id) != null;

  /// משימה חוזרת סומנה "בוצע": נוצרת הבאה, והחזרה עוברת אליה.
  /// תזכורת חוזרת של האייפון - האייפון יוצר בעצמו את הבאה.
  Future<void> _spawnNext(CalTask t) async {
    final rep = repo.taskRepeat(t.id);
    if (rep == null || isRecurring(t)) return;
    final day = today();
    var nextDue = rep.next(t.dueDate ?? day, day, isHoly: _holidays.isHolyDay);
    if (nextDue == null) return;
    // מועדים שכבר סומנו "בוצע" מראש - מדלגים עליהם
    var nextRep = rep.forNext();
    final skip = _skips(t.id);
    var guard = 0;
    while (skip.contains(nextDue) && guard++ < 50) {
      skip.remove(nextDue);
      final n2 = nextRep.next(nextDue!, nextDue, isHoly: _holidays.isHolyDay);
      if (n2 == null) {
        repo.removeSetting('taskskip:${t.id}');
        return;
      }
      nextDue = n2;
      nextRep = nextRep.forNext();
    }
    final n = CalTask(
      id: newId(),
      title: t.title,
      notes: t.notes,
      dueDate: nextDue!,
      priority: t.priority,
      updatedAt: DateTime.now().toUtc(),
      subtasks: [for (final x in t.subtasks) Subtask(x.title)],
    );
    final time = repo.setting('taskalert:${t.id}');
    repo.setTaskRepeat(n.id, nextRep);
    if (time != null) repo.setSetting('taskalert:${n.id}', time);
    repo.removeSetting('taskskip:${t.id}');
    _saveSkips(n.id, skip);
    final id = await create(n);
    repo.setSetting('tasknext:${t.id}', id);
  }

  /// ביטול "בוצע": המשימה הבאה שנוצרה (אם עוד לא נגעו בה) נמחקת.
  void _unspawn(CalTask t) {
    final nextId = repo.setting('tasknext:${t.id}');
    if (nextId == null) return;
    repo.removeSetting('tasknext:${t.id}');
    final n = repo.tasks().where((x) => x.id == nextId).firstOrNull;
    if (n == null || n.done) return;
    repo.removeSetting('taskrepeat:$nextId');
    repo.removeSetting('taskalert:$nextId');
    if (n.id.contains(':')) {
      trash(n);
    } else {
      repo.purgeTask(n.id);
    }
  }

  // ---- מועדים עתידיים של משימה חוזרת (כמו בסמסונג ובאייפון: ביומן רואים
  // את כל המועדים, אבל מאחורי הקלעים זו משימה אחת) ----

  int _repCacheAt = -1;
  List<(CalTask, TaskRepeat, Set<CivilDate>)> _repCache = const [];

  List<(CalTask, TaskRepeat, Set<CivilDate>)> _openRepeats() {
    if (_repCacheAt == repo.changeCount) return _repCache;
    _repCacheAt = repo.changeCount;
    return _repCache = [
      for (final t in repo.tasks(includeCompleted: false))
        if (t.dueDate != null && !isRecurring(t))
          if (repo.taskRepeat(t.id) case final r?) (t, r, _skips(t.id)),
    ];
  }

  /// המשימות החוזרות שיש להן מועד עתידי ב-[d] (המשימה הפתוחה של כל סדרה).
  List<CalTask> upcomingOn(CivilDate d) => [
        for (final (t, r, skip) in _openRepeats())
          if (t.dueDate!.isBefore(d) &&
              !skip.contains(d) &&
              r
                  .upcoming(
                    t.dueDate!,
                    d,
                    d.addDays(1),
                    isHoly: _holidays.isHolyDay,
                  )
                  .isNotEmpty)
            t,
      ];

  Set<CivilDate> _skips(String id) {
    final v = repo.setting('taskskip:$id');
    if (v == null || v.isEmpty) return {};
    try {
      return {
        for (final x in jsonDecode(v) as List) CivilDate.parse(x as String),
      };
    } catch (_) {
      return {};
    }
  }

  void _saveSkips(String id, Set<CivilDate> s) {
    if (s.isEmpty) {
      repo.removeSetting('taskskip:$id');
    } else {
      repo.setSetting('taskskip:$id', jsonEncode([for (final d in s) d.iso]));
    }
  }

  /// "בוצע" על מועד עתידי (למשל תשלום מראש): נוצרת משימה שבוצעה באותו יום,
  /// והסדרה ממשיכה בלי המועד הזה.
  Future<void> completeAhead(CalTask series, CivilDate d) async {
    final copy = CalTask(
      id: newId(),
      title: series.title,
      notes: series.notes,
      dueDate: d,
      priority: series.priority,
      updatedAt: DateTime.now().toUtc(),
      subtasks: [for (final x in series.subtasks) Subtask(x.title)],
    );
    _saveSkips(series.id, _skips(series.id)..add(d));
    final id = await create(copy);
    repo.setSetting('taskahead:$id', series.id);
    final made = repo.tasks().where((x) => x.id == id).firstOrNull;
    if (made != null) {
      await setDone(made, true);
    } else {
      repo.notifyListeners();
    }
  }

  void _undoAhead(CalTask t) {
    var sid = repo.setting('taskahead:${t.id}')!;
    repo.removeSetting('taskahead:${t.id}');
    // הסדרה אולי כבר התקדמה: המשימה הפתוחה הנוכחית שלה
    for (var i = 0; i < 500; i++) {
      final n = repo.setting('tasknext:$sid');
      if (n == null) break;
      sid = n;
    }
    final d = t.dueDate;
    if (d != null) _saveSkips(sid, _skips(sid)..remove(d));
    if (t.id.contains(':')) {
      trash(t);
    } else {
      repo.purgeTask(t.id);
    }
    repo.notifyListeners();
  }

  // ---- משימות שלא בוצעו עוברות להיום (הגדרה "העברת משימות פתוחות להיום") ----

  /// התאריך המקורי של משימה שהועברה להיום (ל"מאתמול" / "מ-3.12").
  CivilDate? rolledFrom(CalTask t) {
    final v = repo.setting('taskfrom:${t.id}');
    if (v == null || t.done) return null;
    final CivilDate d;
    try {
      d = CivilDate.parse(v);
    } catch (_) {
      return null;
    }
    return t.dueDate != today() ? null : d;
  }

  /// מעביר להיום משימות פתוחות מימים קודמים (לא חוזרות - שם הסדרה מנהלת),
  /// גם במקור (תזכורות האייפון / Google), ושומר מאיזה יום ל"מאתמול".
  Future<void> rollOver() async {
    final t = today();
    for (final task in repo.tasks(includeCompleted: false)) {
      final due = task.dueDate;
      if (due == null || !due.isBefore(t) || isRepeating(task)) continue;
      if (repo.setting('taskfrom:${task.id}') == null) {
        repo.setSetting('taskfrom:${task.id}', due.iso);
      }
      await save(task.copyWith(dueDate: t));
    }
  }
}
