import 'hebrew_date.dart';

/// תוצאת "הוספה מהירה": הכותרת בלי מילות הזמן, ותאריך/שעה אם זוהו.
class QuickAddResult {
  final String title;
  final CivilDate? date;
  final int? hour;
  final int? minute;
  final int? durationMinutes;
  const QuickAddResult(this.title,
      {this.date, this.hour, this.minute, this.durationMinutes});
  bool get hasTime => hour != null;
  bool get found => date != null || hour != null;
}

/// פענוח משפט בעברית: "פגישה עם דנה מחר ב-5", "רופא ביום שלישי בשעה 10:30",
/// "ארוחה 25.12 ב-20:00", "חוג בעוד 3 ימים ב-17", "ישיבה היום 9-11".
class QuickAdd {
  static const _weekdays = {
    'ראשון': 0,
    'שני': 1,
    'שלישי': 2,
    'רביעי': 3,
    'חמישי': 4,
    'שישי': 5,
    'שבת': 6,
  };

  static QuickAddResult parse(String input, CivilDate today) {
    var text = ' ${input.trim()} ';
    CivilDate? date;
    int? hour, minute, duration;

    String cut(RegExp re) {
      final m = re.firstMatch(text);
      if (m == null) return '';
      text = text.replaceRange(m.start, m.end, ' ');
      return m.group(0)!;
    }

    // טווח שעות: 9-11 / 9:30-11
    final range = RegExp(
        r'\s(?:ב-?|בשעה\s+)?(\d{1,2})(?::(\d{2}))?\s*-\s*(\d{1,2})(?::(\d{2}))?(?=\s)');
    final rm = range.firstMatch(text);
    if (rm != null) {
      final h1 = int.parse(rm.group(1)!), h2 = int.parse(rm.group(3)!);
      if (h1 <= 23 && h2 <= 23) {
        hour = h1;
        minute = int.tryParse(rm.group(2) ?? '') ?? 0;
        final m2 = int.tryParse(rm.group(4) ?? '') ?? 0;
        var end = h2 * 60 + m2;
        var start = hour * 60 + minute;
        if (end <= start && h2 <= 12) end += 12 * 60;
        if (start < 8 * 60 && end <= 13 * 60 && h1 < 8) {
          start += 12 * 60;
          end += 12 * 60;
        }
        hour = start ~/ 60;
        minute = start % 60;
        duration = end - start;
        text = text.replaceRange(rm.start, rm.end, ' ');
      }
    }

    // שעה: ב-5 / ב17:30 / בשעה 10 / ב 9
    if (hour == null) {
      final t = RegExp(r'\s(?:ב-?\s?|בשעה\s+)(\d{1,2})(?::(\d{2}))?(?=\s)');
      final tm = t.firstMatch(text);
      if (tm != null) {
        final h = int.parse(tm.group(1)!);
        if (h <= 23) {
          // 1-7 בלי ציון = אחר הצהריים (כמו "ב-5" = 17:00)
          hour = h >= 1 && h <= 7 ? h + 12 : h;
          minute = int.tryParse(tm.group(2) ?? '') ?? 0;
          text = text.replaceRange(tm.start, tm.end, ' ');
        }
      }
    }

    // תאריך מספרי: 25.12 / 25/12 / 25.12.2027
    final d =
        RegExp(r'\s(?:ב-?)?(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?=\s)');
    final dm = d.firstMatch(text);
    if (dm != null) {
      final day = int.parse(dm.group(1)!), mon = int.parse(dm.group(2)!);
      var year = int.tryParse(dm.group(3) ?? '') ?? today.year;
      if (year < 100) year += 2000;
      if (mon >= 1 && mon <= 12 && day >= 1 && day <= 31) {
        var c = CivilDate(year, mon, day);
        if (dm.group(3) == null && c.isBefore(today)) {
          c = CivilDate(year + 1, mon, day);
        }
        date = c;
        text = text.replaceRange(dm.start, dm.end, ' ');
      }
    }

    // מילים יחסיות
    if (date == null) {
      if (cut(RegExp(r'\sמחרתיים(?=\s)')).isNotEmpty) {
        date = today.addDays(2);
      } else if (cut(RegExp(r'\sמחר(?=\s)')).isNotEmpty) {
        date = today.addDays(1);
      } else if (cut(RegExp(r'\sהיום(?=\s)')).isNotEmpty) {
        date = today;
      } else {
        final inDays = RegExp(r'\sבעוד\s+(\d+)\s+ימים(?=\s)').firstMatch(text);
        if (inDays != null) {
          date = today.addDays(int.parse(inDays.group(1)!));
          text = text.replaceRange(inDays.start, inDays.end, ' ');
        } else if (cut(RegExp(r'\sבשבוע הבא(?=\s)')).isNotEmpty) {
          date = today.addDays(7);
        } else {
          final wd = RegExp(
                  r'\s(?:ב?יום\s+|ב)(ראשון|שני|שלישי|רביעי|חמישי|שישי|שבת)(?:\s+הבא)?(?=\s)')
              .firstMatch(text);
          if (wd != null) {
            final target = _weekdays[wd.group(1)]!;
            var diff = (target - today.weekday) % 7;
            if (diff == 0) diff = 7;
            date = today.addDays(diff);
            text = text.replaceRange(wd.start, wd.end, ' ');
          }
        }
      }
    }
    if (hour != null && date == null) date = today;
    final title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return QuickAddResult(title.isEmpty ? input.trim() : title,
        date: date, hour: hour, minute: minute, durationMinutes: duration);
  }
}
