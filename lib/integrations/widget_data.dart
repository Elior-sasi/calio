import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repositories.dart';
import '../app/format.dart';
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

  /// צ׳יפים של יום לווידג׳ט החודש (כמו בלוח: אירועים, חגים, שבת) -
  /// [{'t': שם, 'c': צבע ARGB}]. נקבע ע״י AppServices (תלוי בתצוגה).
  List<Map<String, Object?>> Function(CivilDate d)? dayChips;

  /// אירועים שלא מוצגים (ימי הולדת כפולים מיומן האייפון) - כמו בלוח.
  bool Function(CalEvent e)? hide;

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
        .where(
          (e) =>
              _visible(e) &&
              !(hide?.call(e) ?? false) &&
              (e.allDay
                  ? !e.endDateExclusive!.toLocalDateTime().isBefore(now)
                  : e.endUtc!.toLocal().isAfter(now)),
        )
        // אותו אירוע מכמה יומנים (אותו שם ואותו זמן) - פעם אחת, כמו בלוח
        .where(
          (e) => _seen.add(
            '${e.title.trim().toLowerCase()}|${e.allDay ? e.startDate!.iso : e.startUtc!.millisecondsSinceEpoch}',
          ),
        )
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
    return jsonEncode({
      'events': events,
      'countdowns': countdowns,
      'tasksToday': tasksToday,
      if (dayChips != null)
        'months': [_month(t.year, t.month), _month(t.year, t.month + 1)],
    });
  }

  /// חודש לווידג׳ט החודש: 6 שבועות מיום ראשון, לכל יום תאריך עברי
  /// ועד 3 צ׳יפים.
  Map<String, Object?> _month(int year, int month) {
    if (month > 12) {
      year++;
      month = 1;
    }
    final first = CivilDate(year, month, 1);
    final start = first.addDays(-first.weekday);
    return {
      'y': year,
      'm': month,
      'title': '${gregorianMonthsHe[month - 1]} $year',
      'heb': hebrewMonthRange(year, month),
      'start': start.iso,
      'days': [
        for (var i = 0; i < 42; i++)
          () {
            final d = start.addDays(i);
            final chips = d.month == month ? dayChips!(d) : const [];
            return {
              'd': d.day,
              'h': gematria(HebrewDate.fromCivil(d).day),
              'in': d.month == month,
              'ev': chips.take(3).toList(),
              'n': chips.length,
            };
          }(),
      ],
    };
  }

  Future<bool> write() async {
    if (!supported) return false;
    return await _ch.invokeMethod<bool>('write', buildJson()) ?? false;
  }
}
