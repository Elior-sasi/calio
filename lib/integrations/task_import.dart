import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';
import 'google_calendar.dart';

/// ייבוא משימות מ-Apple (אפליקציית התזכורות) ומ-Google Tasks.
/// המשימות נשמרות עם מזהה "reminder:..." / "gtask:<list>:<id>", מתעדכנות
/// בכל סנכרון, וסימון "בוצע" ב-Calio נכתב בחזרה למקור.
/// סמסונג: לאפליקציית התזכורות של סמסונג אין ממשק פתוח - מסנכרנים דרך
/// Google Tasks (או חשבון Microsoft) ומייבאים משם.
class TaskImportService extends ChangeNotifier {
  static const applePrefix = 'reminder';
  static const googlePrefix = 'gtask';
  static const _channel = MethodChannel('calio/device_calendar');
  static const _tasksApi = 'https://tasks.googleapis.com/tasks/v1';

  final CalioRepository repo;
  final GoogleCalendarService google;
  TaskImportService(this.repo, this.google);

  bool get appleEnabled => repo.setting('tasks.apple') == '1';
  bool get googleEnabled => repo.setting('tasks.google') == '1';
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
      lastSync = DateTime.now();
    } on GoogleApiException catch (e) {
      _needsConsent = e.status == 403 && e.body.contains('insufficient');
      lastError = e.status == 403
          ? 'צריך להתחבר שוב ל-Google כדי לאשר גישה למשימות'
          : 'Google Tasks: שגיאה ${e.status}';
    } catch (e) {
      lastError = '$e';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncApple() async {
    final list =
        await _channel.invokeListMethod<Map<dynamic, dynamic>>('reminders') ??
            const [];
    repo.replaceProviderTasks(applePrefix, [
      for (final r in list) appleTask(r.cast<String, dynamic>()),
    ]);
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
    final lists = await google.callApi('GET', '$_tasksApi/users/@me/lists',
        query: const {'maxResults': '100'});
    final out = <CalTask>[];
    for (final l in (lists['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>()) {
      final lid = l['id'] as String;
      String? page;
      do {
        final res = await google.callApi(
            'GET', '$_tasksApi/lists/${Uri.encodeComponent(lid)}/tasks',
            query: {
              'maxResults': '100',
              'showCompleted': 'true',
              'showHidden': 'true',
              if (page != null) 'pageToken': page,
            });
        for (final t in (res['items'] as List? ?? const [])
            .cast<Map<String, dynamic>>()) {
          if (t['deleted'] == true) continue;
          out.add(googleTask(lid, t));
        }
        page = res['nextPageToken'] as String?;
      } while (page != null);
    }
    repo.replaceProviderTasks(googlePrefix, out);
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

  /// סימון בוצע/לא בוצע: מקומית מיד, ובמקור (תזכורות / Google) ברקע.
  Future<void> setDone(CalTask t, bool done) async {
    repo.setTaskDone(t, done);
    try {
      if (t.id.startsWith('$applePrefix:')) {
        await _channel.invokeMethod('reminderSetDone',
            {'id': t.id.substring(applePrefix.length + 1), 'done': done});
      } else if (t.id.startsWith('$googlePrefix:')) {
        final rest = t.id.substring(googlePrefix.length + 1);
        final i = rest.indexOf(':');
        final lid = rest.substring(0, i), tid = rest.substring(i + 1);
        await google.callApi('PATCH',
            '$_tasksApi/lists/${Uri.encodeComponent(lid)}/tasks/${Uri.encodeComponent(tid)}',
            body: done
                ? {'status': 'completed'}
                : {'status': 'needsAction', 'completed': null});
      }
    } catch (e) {
      lastError = 'העדכון במקור נכשל: $e';
      notifyListeners();
    }
  }
}
