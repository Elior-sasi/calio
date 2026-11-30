import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';

/// נתונים לווידג׳טים של האייפון דרך תיקייה משותפת (App Group): האירועים
/// הקרובים של Calio (כולל Google ואירועים מקומיים) ואירועי "ספירה לאחור".
/// אם התיקייה לא זמינה (חתימה בלי App Group) - הווידג׳טים קוראים מיומני האייפון.
class WidgetDataService {
  static const _ch = MethodChannel('calio/widget');
  final CalioRepository repo;
  final CivilDate Function() today;
  Timer? _debounce;
  final _seen = <String>{};

  WidgetDataService(this.repo, {required this.today}) {
    if (!supported) return;
    repo.addListener(_schedule);
    _schedule();
  }

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      write().catchError((Object _) => false);
    });
  }

  bool _visible(CalEvent e) => repo.calendar(e.calendarId)?.visible ?? true;

  Map<String, Object?> _json(CalEvent e) {
    final allDay = e.allDay;
    final start =
        allDay ? e.startDate!.toLocalDateTime() : e.startUtc!.toLocal();
    final end =
        allDay ? e.endDateExclusive!.toLocalDateTime() : e.endUtc!.toLocal();
    return {
      'id': e.seriesId == null ? e.id : '${e.seriesId}@${e.occurrenceDate.iso}',
      't': e.isPrivate
          ? '🔒 אירוע פרטי'
          : (e.sticker == null ? e.title : '${e.sticker} ${e.title}'),
      's': start.millisecondsSinceEpoch ~/ 1000,
      'e': end.millisecondsSinceEpoch ~/ 1000,
      'a': allDay,
      'c': e.color ?? repo.calendar(e.calendarId)?.color,
    };
  }

  @visibleForTesting
  String buildJson() {
    _seen.clear();
    final t = today();
    final now = DateTime.now();
    final events = repo
        .eventsInRange(t, t.addDays(14))
        .where((e) =>
            _visible(e) &&
            (e.allDay
                ? !e.endDateExclusive!.toLocalDateTime().isBefore(now)
                : e.endUtc!.toLocal().isAfter(now)))
        // אותו אירוע מכמה יומנים (אותו שם ואותו זמן) - פעם אחת, כמו בלוח
        .where((e) => _seen.add(
            '${e.title.trim().toLowerCase()}|${e.allDay ? e.startDate!.iso : e.startUtc!.millisecondsSinceEpoch}'))
        .take(30)
        .map(_json)
        .toList();
    final countdowns = repo
        .eventsInRange(t, t.addDays(730))
        .where((e) => e.countdown && _visible(e) && !e.isPrivate)
        .take(50)
        .map(_json)
        .toList();
    final tasksToday = repo.tasksDueOn(t).where((x) => !x.done).length;
    return jsonEncode(
        {'events': events, 'countdowns': countdowns, 'tasksToday': tasksToday});
  }

  Future<bool> write() async {
    if (!supported) return false;
    return await _ch.invokeMethod<bool>('write', buildJson()) ?? false;
  }
}
