/// מנוע לוח עברי דטרמיניסטי (Reingold & Dershowitz, Calendrical Calculations).
/// ללא תלות ברשת. חודשים ממוספרים כמו במקור: ניסן=1 ... אדר=12, אדר ב׳=13,
/// תשרי=7.
library;

/// תאריך אזרחי בלי שעה ובלי אזור זמן (לאירועי יום שלם ולחישובי לוח).
class CivilDate implements Comparable<CivilDate> {
  final int year;
  final int month;
  final int day;
  const CivilDate(this.year, this.month, this.day);

  factory CivilDate.fromDateTime(DateTime d) =>
      CivilDate(d.year, d.month, d.day);

  factory CivilDate.fromFixed(int rd) {
    final dt = _rdEpoch.add(Duration(days: rd - 1));
    return CivilDate(dt.year, dt.month, dt.day);
  }

  /// "yyyy-mm-dd"
  factory CivilDate.parse(String s) {
    final p = s.split('-');
    return CivilDate(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  static final DateTime _rdEpoch = DateTime.utc(1, 1, 1);

  /// R.D. (Rata Die): 1 בינואר שנה 1 גרגוריאנית = 1.
  int get fixed =>
      DateTime.utc(year, month, day).difference(_rdEpoch).inDays + 1;

  /// 0=ראשון ... 6=שבת
  int get weekday => DateTime.utc(year, month, day).weekday % 7;

  CivilDate addDays(int n) => CivilDate.fromFixed(fixed + n);

  DateTime toUtcMidnight() => DateTime.utc(year, month, day);
  DateTime toLocalDateTime() => DateTime(year, month, day);

  String get iso =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(CivilDate other) => fixed.compareTo(other.fixed);
  bool isBefore(CivilDate o) => fixed < o.fixed;
  bool isAfter(CivilDate o) => fixed > o.fixed;

  @override
  bool operator ==(Object other) =>
      other is CivilDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => iso;
}

class HebrewMonth {
  static const nisan = 1, iyar = 2, sivan = 3, tammuz = 4, av = 5, elul = 6;
  static const tishrei = 7, cheshvan = 8, kislev = 9, tevet = 10, shevat = 11;
  static const adar = 12, adar2 = 13;
}

class HebrewDate {
  final int year;
  final int month;
  final int day;
  const HebrewDate(this.year, this.month, this.day);

  static const int _epoch = -1373427; // R.D. של א׳ תשרי שנת 1

  static bool isLeapYear(int y) => ((7 * y + 1) % 19) < 7;
  static int lastMonthOfYear(int y) => isLeapYear(y) ? 13 : 12;

  static int _elapsedDays(int y) {
    final monthsElapsed = _floorDiv(235 * y - 234, 19);
    final partsElapsed = 12084 + 13753 * monthsElapsed;
    final day = 29 * monthsElapsed + _floorDiv(partsElapsed, 25920);
    return ((3 * (day + 1)) % 7) < 3 ? day + 1 : day;
  }

  static int _yearLengthCorrection(int y) {
    final ny0 = _elapsedDays(y - 1);
    final ny1 = _elapsedDays(y);
    final ny2 = _elapsedDays(y + 1);
    if (ny2 - ny1 == 356) return 2;
    if (ny1 - ny0 == 382) return 1;
    return 0;
  }

  static int newYear(int y) =>
      _epoch + _elapsedDays(y) + _yearLengthCorrection(y);
  static int daysInYear(int y) => newYear(y + 1) - newYear(y);
  static bool longCheshvan(int y) => daysInYear(y) % 10 == 5; // 355/385
  static bool shortKislev(int y) => daysInYear(y) % 10 == 3; // 353/383

  static int daysInMonth(int y, int m) {
    if (m == 2 || m == 4 || m == 6 || m == 10 || m == 13) return 29;
    if (m == 12 && !isLeapYear(y)) return 29;
    if (m == 8 && !longCheshvan(y)) return 29;
    if (m == 9 && shortKislev(y)) return 29;
    return 30;
  }

  int get fixed {
    var days = newYear(year) + day - 1;
    if (month < HebrewMonth.tishrei) {
      for (var m = HebrewMonth.tishrei; m <= lastMonthOfYear(year); m++) {
        days += daysInMonth(year, m);
      }
      for (var m = HebrewMonth.nisan; m < month; m++) {
        days += daysInMonth(year, m);
      }
    } else {
      for (var m = HebrewMonth.tishrei; m < month; m++) {
        days += daysInMonth(year, m);
      }
    }
    return days;
  }

  CivilDate toCivil() => CivilDate.fromFixed(fixed);

  factory HebrewDate.fromFixed(int rd) {
    final approx = _floorDiv((rd - _epoch) * 98496, 35975351) + 1;
    var year = approx - 1;
    while (newYear(year + 1) <= rd) {
      year++;
    }
    final start = rd < HebrewDate(year, HebrewMonth.nisan, 1).fixed
        ? HebrewMonth.tishrei
        : HebrewMonth.nisan;
    var month = start;
    while (rd > HebrewDate(year, month, daysInMonth(year, month)).fixed) {
      month++;
    }
    final day = rd - HebrewDate(year, month, 1).fixed + 1;
    return HebrewDate(year, month, day);
  }

  factory HebrewDate.fromCivil(CivilDate d) => HebrewDate.fromFixed(d.fixed);

  bool get isLeap => isLeapYear(year);

  /// האם החודש הוא אדר "האחרון" (אדר בשנה פשוטה, אדר ב׳ במעוברת) - לפורים.
  bool get isPurimAdar =>
      isLeap ? month == HebrewMonth.adar2 : month == HebrewMonth.adar;

  String get monthName => hebrewMonthName(month, isLeap);

  /// לדוגמה: "י״ח כסלו תשפ״ז"
  String format({bool withYear = true}) => withYear
      ? '${gematria(day)} $monthName ${gematriaYear(year)}'
      : '${gematria(day)} $monthName';

  @override
  bool operator ==(Object other) =>
      other is HebrewDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;
  @override
  int get hashCode => Object.hash(year, month, day);
  @override
  String toString() => 'HebrewDate($year, $month, $day)';
}

String hebrewMonthName(int month, bool leap) {
  const names = {
    1: 'ניסן',
    2: 'אייר',
    3: 'סיוון',
    4: 'תמוז',
    5: 'אב',
    6: 'אלול',
    7: 'תשרי',
    8: 'חשוון',
    9: 'כסלו',
    10: 'טבת',
    11: 'שבט',
    13: 'אדר ב׳',
  };
  if (month == 12) return leap ? 'אדר א׳' : 'אדר';
  return names[month]!;
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q;
}

const _ones = ['', 'א', 'ב', 'ג', 'ד', 'ה', 'ו', 'ז', 'ח', 'ט'];
const _tens = ['', 'י', 'כ', 'ל', 'מ', 'נ', 'ס', 'ע', 'פ', 'צ'];
const _hundreds = ['', 'ק', 'ר', 'ש', 'ת'];

/// מספר לגימטריה עם גרש/גרשיים (1-999). 15=ט״ו, 16=ט״ז.
String gematria(int n) {
  assert(n > 0 && n < 1000);
  final buf = StringBuffer();
  var h = n ~/ 100;
  while (h > 4) {
    buf.write('ת');
    h -= 4;
  }
  buf.write(_hundreds[h]);
  final rest = n % 100;
  if (rest == 15) {
    buf.write('טו');
  } else if (rest == 16) {
    buf.write('טז');
  } else {
    buf.write(_tens[rest ~/ 10]);
    buf.write(_ones[rest % 10]);
  }
  final s = buf.toString();
  if (s.length == 1) return '$s׳';
  return '${s.substring(0, s.length - 1)}״${s.substring(s.length - 1)}';
}

/// שנה ללא אלפים: 5787 -> תשפ״ז
String gematriaYear(int year) => gematria(year % 1000);
