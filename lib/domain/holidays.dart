/// חגים ומועדים לפי מנהג ארץ ישראל, מחושבים מקומית מהלוח העברי.
library;

import 'hebrew_date.dart';
import 'daf_yomi.dart';
import 'parasha.dart';

enum HolidayCategory {
  major('חגי ישראל'),
  erev('ערבי חג'),
  cholHamoed('חול המועד'),
  minor('מועדים'),
  fast('צומות'),
  modern('מועדים מודרניים'),
  roshChodesh('ראשי חודשים'),
  parasha('פרשת השבוע'),
  omer('ספירת העומר'),
  dafYomi('דף יומי');

  final String label;
  const HolidayCategory(this.label);
}

class Holiday {
  final String title;
  final HolidayCategory category;

  /// יום שבתון (איסור מלאכה) - משמש לחישוב הדלקת נרות והבדלה.
  final bool yomTov;
  const Holiday(this.title, this.category, {this.yomTov = false});

  @override
  String toString() => title;
}

class HolidayCalendar {
  /// כל המועדים בתאריך אזרחי נתון.
  final ParashaCalendar _parasha = ParashaCalendar();

  List<Holiday> holidaysOn(CivilDate date) {
    final h = HebrewDate.fromCivil(date);
    final out = _forHebrew(h, date.weekday);
    final p = _parasha.parashaOn(date);
    if (p != null) out.insert(0, Holiday('פרשת $p', HolidayCategory.parasha));
    out.add(Holiday(DafYomi.title(date), HolidayCategory.dafYomi));
    return out;
  }

  /// האם התאריך הוא שבת או יום טוב (בישראל).
  bool isHolyDay(CivilDate date) =>
      date.weekday == 6 || holidaysOn(date).any((x) => x.yomTov);

  List<Holiday> _forHebrew(HebrewDate h, int weekday) {
    final out = <Holiday>[];
    final y = h.year, m = h.month, d = h.day;
    void add(String t, HolidayCategory c, {bool yt = false}) =>
        out.add(Holiday(t, c, yomTov: yt));

    // ראש חודש (ל׳ בחודש הקודם וא׳ בחודש), לא בא׳ תשרי.
    if (d == 30) {
      final next = _nextMonth(y, m);
      add('ראש חודש ${hebrewMonthName(next.$2, HebrewDate.isLeapYear(next.$1))}',
          HolidayCategory.roshChodesh);
    }
    if (d == 1 && m != HebrewMonth.tishrei) {
      add('ראש חודש ${h.monthName}', HolidayCategory.roshChodesh);
    }

    switch (m) {
      case HebrewMonth.tishrei:
        if (d == 1)
          add('ראש השנה ${gematriaYear(y)}', HolidayCategory.major, yt: true);
        if (d == 2) add('ראש השנה ב׳', HolidayCategory.major, yt: true);
        if ((d == 3 && weekday != 6) || (d == 4 && weekday == 0))
          add('צום גדליה', HolidayCategory.fast);
        if (d == 9) add('ערב יום כיפור', HolidayCategory.erev);
        if (d == 10) add('יום כיפור', HolidayCategory.major, yt: true);
        if (d == 14) add('ערב סוכות', HolidayCategory.erev);
        if (d == 15) add('סוכות', HolidayCategory.major, yt: true);
        if (d >= 16 && d <= 20)
          add('סוכות ${gematria(d - 14)} (חוה״מ)', HolidayCategory.cholHamoed);
        if (d == 21) add('הושענא רבה', HolidayCategory.cholHamoed);
        if (d == 22)
          add('שמיני עצרת ושמחת תורה', HolidayCategory.major, yt: true);
      case HebrewMonth.cheshvan:
        if (d == 29) add('חג הסיגד', HolidayCategory.modern);
      case HebrewMonth.kislev:
        if (d == 24) add('חנוכה: נר א׳', HolidayCategory.minor);
        if (d >= 25)
          add('חנוכה: נר ${gematria(d - 23)}', HolidayCategory.minor);
      case HebrewMonth.tevet:
        final kislevDays = HebrewDate.daysInMonth(y, HebrewMonth.kislev);
        final candle = d + kislevDays - 23; // נר שנדלק בערב התאריך
        if (candle <= 8)
          add('חנוכה: נר ${gematria(candle)}', HolidayCategory.minor);
        if (d == 10) add('עשרה בטבת', HolidayCategory.fast);
      case HebrewMonth.shevat:
        if (d == 15) add('ט״ו בשבט', HolidayCategory.minor);
      default:
        break;
    }

    if (h.isPurimAdar) {
      // תענית אסתר: י״ג אדר, ואם חל בשבת - הוקדם ליום חמישי י״א.
      final taanitDay = _weekdayOfHebrew(y, m, 13) == 6 ? 11 : 13;
      if (d == taanitDay) add('תענית אסתר', HolidayCategory.fast);
      if (d == 14) add('פורים', HolidayCategory.minor);
      if (d == 15) add('שושן פורים', HolidayCategory.minor);
    }

    switch (m) {
      case HebrewMonth.nisan:
        if (d == 14) add('ערב פסח', HolidayCategory.erev);
        if (d == 15) add('פסח', HolidayCategory.major, yt: true);
        if (d >= 16 && d <= 20)
          add('פסח ${gematria(d - 14)} (חוה״מ)', HolidayCategory.cholHamoed);
        if (d == 21) add('שביעי של פסח', HolidayCategory.major, yt: true);
        final shoah = _yomHaShoahDay(y);
        if (d == shoah) add('יום השואה', HolidayCategory.modern);
      case HebrewMonth.iyar:
        final atz = _yomHaAtzmautDay(y);
        if (d == atz - 1) add('יום הזיכרון', HolidayCategory.modern);
        if (d == atz) add('יום העצמאות', HolidayCategory.modern);
        if (d == 18) add('ל״ג בעומר', HolidayCategory.minor);
        if (d == 28) add('יום ירושלים', HolidayCategory.modern);
      case HebrewMonth.sivan:
        if (d == 5) add('ערב שבועות', HolidayCategory.erev);
        if (d == 6) add('שבועות', HolidayCategory.major, yt: true);
      case HebrewMonth.tammuz:
        if ((d == 17 && weekday != 6) || (d == 18 && weekday == 0))
          add('צום י״ז בתמוז', HolidayCategory.fast);
      case HebrewMonth.av:
        final tishaDay = _weekdayOfHebrew(y, m, 9) == 6 ? 10 : 9;
        if (d == tishaDay - 1) add('ערב תשעה באב', HolidayCategory.erev);
        if (d == tishaDay) add('תשעה באב', HolidayCategory.fast);
        if (d == 15) add('ט״ו באב', HolidayCategory.minor);
      case HebrewMonth.elul:
        if (d == 29) add('ערב ראש השנה', HolidayCategory.erev);
      default:
        break;
    }
    // ספירת העומר: יום 1 ב-ט״ז ניסן ... יום 49 ב-ה׳ סיוון (נספר בערב שלפני).
    final omerDay = m == HebrewMonth.nisan && d >= 16
        ? d - 15
        : m == HebrewMonth.iyar
            ? d + 15
            : m == HebrewMonth.sivan && d <= 5
                ? d + 44
                : 0;
    if (omerDay > 0) add('ספירת העומר: יום $omerDay', HolidayCategory.omer);
    return out;
  }

  static (int, int) _nextMonth(int y, int m) {
    if (m == HebrewDate.lastMonthOfYear(y)) return (y, HebrewMonth.nisan);
    if (m == HebrewMonth.elul) return (y + 1, HebrewMonth.tishrei);
    return (y, m + 1);
  }

  static int _weekdayOfHebrew(int y, int m, int d) =>
      HebrewDate(y, m, d).toCivil().weekday;

  /// כ״ז ניסן; אם חל ביום שישי - הוקדם לחמישי; אם חל בראשון - נדחה לשני.
  static int _yomHaShoahDay(int y) {
    final w = _weekdayOfHebrew(y, HebrewMonth.nisan, 27);
    if (w == 5) return 26;
    if (w == 0) return 28;
    return 27;
  }

  /// ה׳ אייר; שישי/שבת -> הוקדם לחמישי; שני -> נדחה לשלישי.
  static int _yomHaAtzmautDay(int y) {
    final w = _weekdayOfHebrew(y, HebrewMonth.iyar, 5);
    if (w == 5) return 4;
    if (w == 6) return 3;
    if (w == 1) return 6;
    return 5;
  }
}
