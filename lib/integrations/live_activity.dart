/// האירוע הבא במסך הנעילה (Live Activity באייפון). לבחירה - כבוי כברירת מחדל.
/// מתעדכן כשהאפליקציה יוצאת לרקע ואחרי שינויים ביומן.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/settings.dart';
import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';

class LiveActivityService with WidgetsBindingObserver {
  static const _ch = MethodChannel('calio/live');
  final CalioRepository repo;
  final AppSettings settings;

  LiveActivityService(this.repo, this.settings) {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.inactive || s == AppLifecycleState.paused) {
      refresh();
    }
  }

  /// האירוע הבא: מתחיל בתוך 3 שעות, או מתרחש עכשיו.
  static CalEvent? nextEvent(List<CalEvent> events, DateTime now) {
    CalEvent? best;
    for (final e in events) {
      if (e.allDay || e.startUtc == null || e.endUtc == null) continue;
      final s = e.startUtc!.toLocal(), en = e.endUtc!.toLocal();
      if (!en.isAfter(now)) continue;
      if (s.difference(now) > const Duration(hours: 3)) continue;
      if (best == null || s.isBefore(best.startUtc!.toLocal())) best = e;
    }
    return best;
  }

  Future<void> refresh() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      if (!settings.nextEventLockScreen) {
        await _ch.invokeMethod('end');
        return;
      }
      final now = DateTime.now();
      final today = CivilDate.fromDateTime(now);
      final visible = {
        for (final c in repo.calendars())
          if (c.visible) c.id
      };
      final e = nextEvent(
          repo
              .eventsInRange(today, today.addDays(1))
              .where((e) => visible.contains(e.calendarId))
              .toList(),
          now);
      if (e == null) {
        await _ch.invokeMethod('end');
        return;
      }
      await _ch.invokeMethod('show', {
        'title': e.isPrivate ? '🔒 אירוע פרטי' : e.title,
        'start': e.startUtc!.millisecondsSinceEpoch.toDouble(),
        'end': e.endUtc!.millisecondsSinceEpoch.toDouble(),
        'location': e.isPrivate ? '' : (e.location ?? ''),
      });
    } on MissingPluginException {
      // לא באייפון / בבדיקות
    } catch (_) {}
  }
}
