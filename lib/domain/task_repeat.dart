/// משימה חוזרת: כשמסמנים "בוצע", נוצרת המשימה הבאה (כמו ב-Google Tasks).
library;

import 'dart:convert';

import 'hebrew_date.dart';
import 'recurrence.dart';

class TaskRepeat {
  /// הכלל (כמו באירועים: יומי/שבועי/חודשי/שנתי, עברי, כל N, ימים, סיום).
  final Recurrence rule;

  /// true - המועד הבא נספר מיום הביצוע ("שבועיים אחרי שסיימתי"),
  /// false - לפי לוח קבוע ("כל ב׳ ו-ד׳").
  final bool fromCompletion;

  /// מועד שנופל בשבת או בחג עובר ליום החול הבא.
  final bool skipHoly;

  const TaskRepeat(
    this.rule, {
    this.fromCompletion = false,
    this.skipHoly = false,
  });

  String encode() => jsonEncode({
        'r': rule.encode(),
        if (fromCompletion) 'done': true,
        if (skipHoly) 'holy': true,
      });

  static TaskRepeat? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      final r = Recurrence.decode(j['r'] as String?);
      if (r == null) return null;
      return TaskRepeat(
        r,
        fromCompletion: j['done'] == true,
        skipHoly: j['holy'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  TaskRepeat copyWith({
    Recurrence? rule,
    bool? fromCompletion,
    bool? skipHoly,
  }) =>
      TaskRepeat(
        rule ?? this.rule,
        fromCompletion: fromCompletion ?? this.fromCompletion,
        skipHoly: skipHoly ?? this.skipHoly,
      );

  /// תיאור קצר לשבב / לרשימה ("כל שבוע ביום שני").
  String describe(CivilDate due) {
    final r = fromCompletion
        ? Recurrence(
            rule.freq,
            interval: rule.interval,
            until: rule.until,
            count: rule.count,
          )
        : rule;
    var s = fromCompletion ? _fromDoneLabel() : r.describe(due);
    if (fromCompletion) {
      if (rule.until != null) {
        s = '$s עד ${rule.until!.day}.${rule.until!.month}.${rule.until!.year}';
      } else if (rule.count != null) {
        s = '$s, ${rule.count} פעמים';
      }
    }
    if (skipHoly) s = '$s · לא בשבת ובחג';
    return s;
  }

  String _fromDoneLabel() {
    final n = rule.interval;
    final unit = switch (rule.freq) {
      RepeatFreq.daily => n == 1
          ? 'יום'
          : n == 2
              ? 'יומיים'
              : '$n ימים',
      RepeatFreq.weekly => n == 1
          ? 'שבוע'
          : n == 2
              ? 'שבועיים'
              : '$n שבועות',
      RepeatFreq.monthly || RepeatFreq.hebrewMonthly => n == 1
          ? 'חודש'
          : n == 2
              ? 'חודשיים'
              : '$n חודשים',
      RepeatFreq.yearly || RepeatFreq.hebrewYearly => n == 1
          ? 'שנה'
          : n == 2
              ? 'שנתיים'
              : '$n שנים',
    };
    return '$unit אחרי הביצוע';
  }

  /// המועד הבא, או null אם הסדרה הסתיימה.
  /// [due] - המועד של המשימה שבוצעה, [doneOn] - היום שבו סומנה,
  /// [isHoly] - שבת/חג. הספירה ("COUNT") כוללת את המשימה הנוכחית.
  CivilDate? next(
    CivilDate due,
    CivilDate doneOn, {
    bool Function(CivilDate)? isHoly,
  }) {
    if (rule.count != null && rule.count! <= 1) return null;
    CivilDate? n;
    if (fromCompletion) {
      final r = Recurrence(rule.freq, interval: rule.interval);
      n = r
          .occurrences(doneOn, doneOn.addDays(1), doneOn.addDays(400 * 20))
          .firstOrNull;
    } else {
      final r = rule.withEnd(); // הספירה מנוהלת כאן, לא מתאריך ההתחלה
      // לא ליצור משימה בעבר: אם בוצעה באיחור, הבאה היא הראשונה מהיום והלאה
      final from = due.isBefore(doneOn) ? doneOn : due.addDays(1);
      n = r.occurrences(due, from, from.addDays(400 * 20)).firstOrNull;
    }
    if (n == null) return null;
    var d = n;
    if (skipHoly && isHoly != null) {
      var guard = 0;
      while (isHoly(d) && guard++ < 10) {
        d = d.addDays(1);
      }
    }
    if (rule.until != null && d.isAfter(rule.until!)) return null;
    return d;
  }

  /// המועדים העתידיים של הסדרה (לתצוגה ביומן) בטווח [from, to), אחרי [due].
  /// במשימה "אחרי הביצוע" - בהנחה שכל מועד מבוצע בזמן.
  Iterable<CivilDate> upcoming(
    CivilDate due,
    CivilDate from,
    CivilDate to, {
    bool Function(CivilDate)? isHoly,
  }) sync* {
    final r = fromCompletion
        ? Recurrence(
            rule.freq,
            interval: rule.interval,
            until: rule.until,
            count: rule.count,
          )
        : rule;
    // הזזה משבת/חג יכולה להכניס לטווח מועד שהתחיל לפניו
    final pad = skipHoly ? 10 : 0;
    final start = from.addDays(-pad).isAfter(due) ? from.addDays(-pad) : due;
    for (final o in r.occurrences(due, start, to)) {
      if (!o.isAfter(due)) continue;
      var d = o;
      if (skipHoly && isHoly != null) {
        var guard = 0;
        while (isHoly(d) && guard++ < 10) {
          d = d.addDays(1);
        }
      }
      if (rule.until != null && d.isAfter(rule.until!)) return;
      if (!d.isBefore(to)) return;
      if (!d.isBefore(from)) yield d;
    }
  }

  /// הכלל של המשימה הבאה (ספירה פחות אחת).
  TaskRepeat forNext() => rule.count == null
      ? this
      : copyWith(rule: rule.withEnd(count: rule.count! - 1));
}
