import 'hebrew_date.dart';
import 'recurrence.dart';

/// תוצאת "הוספה מהירה": הכותרת בלי מילות הזמן, ותאריך/שעה אם זוהו.
class QuickAddResult {
  final String title;
  final CivilDate? date;
  final int? hour;
  final int? minute;
  final int? durationMinutes;

  /// חזרה שזוהתה ("כל יום שני", "כל יומיים", "כל חודש").
  final Recurrence? repeat;

  /// איפה במשפט (אחרי trim) נמצאו מילות הזמן - לסימון בשדה.
  final List<(int, int)> spans;
  const QuickAddResult(
    this.title, {
    this.date,
    this.hour,
    this.minute,
    this.durationMinutes,
    this.repeat,
    this.spans = const [],
  });
  bool get hasTime => hour != null;
  bool get found => date != null || hour != null || repeat != null;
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

  static const _hebMonths = {
    'תשרי': HebrewMonth.tishrei,
    'חשון': HebrewMonth.cheshvan,
    'חשוון': HebrewMonth.cheshvan,
    'מרחשוון': HebrewMonth.cheshvan,
    'כסלו': HebrewMonth.kislev,
    'כסליו': HebrewMonth.kislev,
    'טבת': HebrewMonth.tevet,
    'שבט': HebrewMonth.shevat,
    'ניסן': HebrewMonth.nisan,
    'אייר': HebrewMonth.iyar,
    'סיון': HebrewMonth.sivan,
    'סיוון': HebrewMonth.sivan,
    'תמוז': HebrewMonth.tammuz,
    'אב': HebrewMonth.av,
    'מנחם אב': HebrewMonth.av,
    'אלול': HebrewMonth.elul,
  };

  // אדר: "אדר" (בשנה מעוברת = אדר ב׳, כמו בפורים), "אדר א׳", "אדר ב׳"
  static final _hebMonthsRe = [
    'אדר\\s*א[׳\']?',
    'אדר\\s*ב[׳\']?',
    'אדר',
    for (final k
        in _hebMonths.keys.toList()
          ..sort((a, b) => b.length.compareTo(a.length)))
      k.replaceAll(' ', '\\s+'),
  ].join('|');

  static int? _hebMonth(String name, bool leap) {
    final n = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (n.startsWith('אדר')) {
      final rest = n.substring(3).trim();
      if (rest.startsWith('א')) return leap ? HebrewMonth.adar : null;
      if (rest.startsWith('ב'))
        return leap ? HebrewMonth.adar2 : HebrewMonth.adar;
      return leap ? HebrewMonth.adar2 : HebrewMonth.adar;
    }
    return _hebMonths[n];
  }

  /// יום בגימטריה ("כ״ח", "ט״ו", "א׳", "טז") או במספר.
  static int? _hebDay(String s) {
    final n = int.tryParse(s);
    if (n != null) return n;
    const v = {
      'א': 1, 'ב': 2, 'ג': 3, 'ד': 4, 'ה': 5, 'ו': 6, 'ז': 7, 'ח': 8, //
      'ט': 9, 'י': 10, 'כ': 20, 'ל': 30,
    };
    final letters = s.replaceAll(RegExp('[״"׳\']'), '');
    if (letters.isEmpty) return null;
    var sum = 0;
    for (final ch in letters.split('')) {
      final x = v[ch];
      if (x == null) return null;
      sum += x;
    }
    // מילים רגילות שנראות כמו אותיות (למשל "בא") - רק עם גרש/גרשיים או אות אחת
    if (letters.length > 1 && !RegExp('[״"׳\']').hasMatch(s)) {
      if (!(letters == 'טו' || letters == 'טז')) return null;
    }
    return sum;
  }

  static QuickAddResult parse(String input, CivilDate today) {
    var text = ' ${input.trim()} ';
    CivilDate? date;
    int? hour, minute, duration;
    Recurrence? repeat;
    final spans = <(int, int)>[];

    // המילים שזוהו מוחלפות ברווחים באותו אורך - כך המיקומים לא זזים
    void blank(int start, int end) {
      var a = start, b = end;
      while (a < b && text[a] == ' ') {
        a++;
      }
      while (b > a && text[b - 1] == ' ') {
        b--;
      }
      if (b > a) spans.add((a - 1, b - 1));
      text = text.replaceRange(start, end, ' ' * (end - start));
    }

    String cut(RegExp re) {
      final m = re.firstMatch(text);
      if (m == null) return '';
      blank(m.start, m.end);
      return m.group(0)!;
    }

    // חזרה: "כל יום", "כל יום שני", "כל יום חול", "כל שבת", "כל 3 ימים",
    // "כל יומיים/שבועיים/חודשיים/שנתיים", "כל שבוע/חודש/שנה"
    final wdNames = _weekdays.keys.join('|');
    final weekdayEvery =
        RegExp('\\sכל\\s+(?:יום\\s+)?($wdNames)(?=\\s)').firstMatch(text);
    final workdays = RegExp(r'\sכל\s+יום\s+חול(?=\s)').firstMatch(text);
    final every = RegExp(
      r'\sכל\s+(?:(\d+)\s+)?(יום|ימים|יומיים|שבוע|שבועות|שבועיים|חודש|חודשים|חודשיים|שנה|שנים|שנתיים)(?=\s)',
    ).firstMatch(text);
    if (workdays != null) {
      repeat = const Recurrence(RepeatFreq.weekly, byDays: {0, 1, 2, 3, 4});
      blank(workdays.start, workdays.end);
    } else if (weekdayEvery != null) {
      final wd = _weekdays[weekdayEvery.group(1)]!;
      repeat = Recurrence(RepeatFreq.weekly, byDays: {wd});
      date = today.addDays((wd - today.weekday) % 7);
      blank(weekdayEvery.start, weekdayEvery.end);
    } else if (every != null) {
      final w = every.group(2)!;
      var n = int.tryParse(every.group(1) ?? '') ?? 1;
      if (w.endsWith('יים') || w == 'שנתיים') n = 2;
      final f = w.startsWith('יו') || w == 'ימים'
          ? RepeatFreq.daily
          : w.startsWith('שבוע')
              ? RepeatFreq.weekly
              : w.startsWith('חודש')
                  ? RepeatFreq.monthly
                  : RepeatFreq.yearly;
      repeat = Recurrence(f, interval: n < 1 ? 1 : n);
      blank(every.start, every.end);
    }

    // טווח שעות: 9-11 / 9:30-11
    final range = RegExp(
      r'\s(?:ב-?|בשעה\s+)?(\d{1,2})(?::(\d{2}))?\s*-\s*(\d{1,2})(?::(\d{2}))?(?=\s)',
    );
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
        blank(rm.start, rm.end);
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
          blank(tm.start, tm.end);
        }
      }
    }

    // תאריך מספרי: 25.12 / 25/12 / 25.12.2027
    final d = RegExp(
      r'\s(?:ב-?)?(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?=\s)',
    );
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
        blank(dm.start, dm.end);
      }
    }

    // תאריך עברי: "בכ״ח באלול", "ט״ו בשבט", "ב-15 בניסן", "א׳ אדר ב׳"
    if (date == null) {
      final hm = RegExp(
        '\\s(?:ב-?)?([א-ת]{1,2}[״"׳\']?[א-ת]?|\\d{1,2})\\s+(?:ב|ל)?($_hebMonthsRe)(?=\\s)',
      ).firstMatch(text);
      if (hm != null) {
        final day = _hebDay(hm.group(1)!);
        final mName = hm.group(2)!;
        if (day != null && day >= 1 && day <= 30) {
          final hToday = HebrewDate.fromCivil(today);
          CivilDate? found;
          for (var y = hToday.year;
              y <= hToday.year + 1 && found == null;
              y++) {
            final mon = _hebMonth(mName, HebrewDate.isLeapYear(y));
            if (mon == null) continue;
            final dd = day.clamp(1, HebrewDate.daysInMonth(y, mon));
            final c = HebrewDate(y, mon, dd).toCivil();
            if (!c.isBefore(today)) found = c;
          }
          if (found != null) {
            date = found;
            blank(hm.start, hm.end);
            // "כל שנה" עם תאריך עברי = לפי התאריך העברי (אזכרה, יום הולדת עברי)
            if (repeat != null && repeat.freq == RepeatFreq.yearly) {
              repeat = Recurrence(
                RepeatFreq.hebrewYearly,
                interval: repeat.interval,
              );
            }
          }
        }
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
          blank(inDays.start, inDays.end);
        } else if (cut(RegExp(r'\sבשבוע הבא(?=\s)')).isNotEmpty) {
          date = today.addDays(7);
        } else {
          final wd = RegExp(
            r'\s(?:ב?יום\s+|ב)(ראשון|שני|שלישי|רביעי|חמישי|שישי|שבת)(?:\s+הבא)?(?=\s)',
          ).firstMatch(text);
          if (wd != null) {
            final target = _weekdays[wd.group(1)]!;
            var diff = (target - today.weekday) % 7;
            if (diff == 0) diff = 7;
            date = today.addDays(diff);
            blank(wd.start, wd.end);
          }
        }
      }
    }
    if (hour != null && date == null) date = today;
    if (repeat != null &&
        repeat.freq == RepeatFreq.weekly &&
        repeat.byDays.isEmpty &&
        date != null) {
      repeat = Recurrence(
        RepeatFreq.weekly,
        interval: repeat.interval,
        byDays: {date.weekday},
      );
    }
    final title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    spans.sort((a, b) => a.$1.compareTo(b.$1));
    return QuickAddResult(
      title.isEmpty ? input.trim() : title,
      date: date,
      hour: hour,
      minute: minute,
      durationMinutes: duration,
      repeat: repeat,
      spans: title.isEmpty ? const [] : spans,
    );
  }
}
