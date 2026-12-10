import '../domain/hebrew_date.dart';

const gregorianMonthsHe = [
  'ינואר', 'פברואר', 'מרץ', 'אפריל', 'מאי', 'יוני', //
  'יולי', 'אוגוסט', 'ספטמבר', 'אוקטובר', 'נובמבר', 'דצמבר',
];

/// 0=ראשון ... 6=שבת
const weekdayNamesHe = [
  'ראשון',
  'שני',
  'שלישי',
  'רביעי',
  'חמישי',
  'שישי',
  'שבת',
];
const weekdayLettersHe = ['א׳', 'ב׳', 'ג׳', 'ד׳', 'ה׳', 'ו׳', 'ש׳'];

/// היום הראשון בשבוע בתצוגות (0 ראשון, 1 שני, 6 שבת) - מההגדרות.
int firstWeekday = 0;
void setFirstWeekday(int d) => firstWeekday = d % 7;

/// אינדקס יום בשבוע (0=ראשון) של העמודה [col] בשורת השבוע.
int weekdayAt(int col) => (col + firstWeekday) % 7;

String monthYearHe(int year, int month) =>
    '${gregorianMonthsHe[month - 1]} $year';

String dayLongHe(CivilDate d) =>
    'יום ${weekdayNamesHe[d.weekday]}, ${d.day} ב${gregorianMonthsHe[d.month - 1]} ${d.year}';

/// שורת תאריך לחלון פרטים (כמו בסמסונג): "שישי, 13 בנובמבר · ג׳ כסלו".
/// השנה רק כשהיא לא השנה של [today].
String dayDetailHe(CivilDate d, {required CivilDate today, String? hebrew}) => [
      '${weekdayNamesHe[d.weekday]}, ${d.day} ב${gregorianMonthsHe[d.month - 1]}${d.year == today.year ? '' : ' ${d.year}'}',
      if (hebrew != null) hebrew,
    ].join(' · ');

String dayShortHe(CivilDate d) =>
    '${weekdayLettersHe[d.weekday]} ${d.day}.${d.month}';

String hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// טווח חודשים עבריים שחודש לועזי חוצה: "כסלו-טבת תשפ״ז"
/// [currentHebrewYear]: השנה העברית הנוכחית - כמו בלועזי, השנה לא מוצגת
/// כשהיא השנה הנוכחית ("כסלו-טבת"); בחודש של שנה אחרת היא מוצגת.
String hebrewMonthRange(int year, int month, {int? currentHebrewYear}) {
  final first = HebrewDate.fromCivil(CivilDate(year, month, 1));
  final lastDay = DateTime.utc(year, month + 1, 0).day;
  final last = HebrewDate.fromCivil(CivilDate(year, month, lastDay));
  final y = first.year == last.year && first.year == currentHebrewYear
      ? ''
      : ' ${gematriaYear(last.year)}';
  if (first.month == last.month) return '${first.monthName}$y';
  if (first.year == last.year) return '${first.monthName}-${last.monthName}$y';
  return '${first.monthName} ${gematriaYear(first.year)}-${last.monthName} ${gematriaYear(last.year)}';
}

/// תאריך עברי קצר: "י״ח כסלו"
String hebrewDayMonthHe(CivilDate d) {
  final h = HebrewDate.fromCivil(d);
  return '${gematria(h.day)} ${h.monthName}';
}
