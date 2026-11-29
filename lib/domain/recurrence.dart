/// חזרות אירועים (סעיף 4): יומי, שבועי, חודשי, שנתי - וגם שנתי וחודשי לפי התאריך העברי.
library;

import 'hebrew_date.dart';

enum RepeatFreq {
  daily('כל יום'),
  weekly('כל שבוע'),
  monthly('כל חודש'),
  yearly('כל שנה'),
  hebrewMonthly('כל חודש עברי'),
  hebrewYearly('כל שנה לפי התאריך העברי');

  final String label;
  const RepeatFreq(this.label);
}

/// חזרה חודשית: באותו תאריך, ביום בשבוע ה-N, ביום בשבוע האחרון, או ביום האחרון.
enum MonthlyMode { day, nthWeekday, lastWeekday, lastDay }

const weekdayLettersHe = ['א׳', 'ב׳', 'ג׳', 'ד׳', 'ה׳', 'ו׳', 'ש׳'];
const weekdayNamesFull = [
  'ראשון',
  'שני',
  'שלישי',
  'רביעי',
  'חמישי',
  'שישי',
  'שבת'
];
const ordinalsHe = ['הראשון', 'השני', 'השלישי', 'הרביעי', 'החמישי'];
const monthNamesHeShort = [
  'ינו׳',
  'פבר׳',
  'מרץ',
  'אפר׳',
  'מאי',
  'יוני',
  'יולי',
  'אוג׳',
  'ספט׳',
  'אוק׳',
  'נוב׳',
  'דצמ׳'
];

class Recurrence {
  final RepeatFreq freq;
  final int interval;
  final CivilDate? until; // כולל
  final int? count;

  /// שבועי: ימים בשבוע (0=ראשון). ריק = היום של תאריך ההתחלה.
  final Set<int> byDays;

  /// חודשי: איך לבחור את היום בחודש.
  final MonthlyMode monthlyMode;

  /// חודשי: רק בחודשים האלה (1-12). ריק = כל החודשים.
  final Set<int> months;

  const Recurrence(this.freq,
      {this.interval = 1,
      this.until,
      this.count,
      this.byDays = const {},
      this.monthlyMode = MonthlyMode.day,
      this.months = const {}});

  /// "FREQ=weekly;INTERVAL=1;UNTIL=2027-01-01;COUNT=10;BYDAY=0,2"
  String encode() => [
        'FREQ=${freq.name}',
        'INTERVAL=$interval',
        if (until != null) 'UNTIL=${until!.iso}',
        if (count != null) 'COUNT=$count',
        if (freq == RepeatFreq.weekly && byDays.isNotEmpty)
          'BYDAY=${(byDays.toList()..sort()).join(',')}',
        if (freq == RepeatFreq.monthly && monthlyMode != MonthlyMode.day)
          'MODE=${monthlyMode.name}',
        if (freq == RepeatFreq.monthly && months.isNotEmpty)
          'BYMONTH=${(months.toList()..sort()).join(',')}',
      ].join(';');

  static Recurrence? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    final m = <String, String>{};
    for (final p in s.split(';')) {
      final i = p.indexOf('=');
      if (i > 0) m[p.substring(0, i)] = p.substring(i + 1);
    }
    final f = RepeatFreq.values.where((v) => v.name == m['FREQ']).firstOrNull;
    if (f == null) return null;
    return Recurrence(
      f,
      interval: int.tryParse(m['INTERVAL'] ?? '') ?? 1,
      until: m['UNTIL'] == null ? null : CivilDate.parse(m['UNTIL']!),
      count: int.tryParse(m['COUNT'] ?? ''),
      byDays: _ints(m['BYDAY']),
      monthlyMode:
          MonthlyMode.values.where((v) => v.name == m['MODE']).firstOrNull ??
              MonthlyMode.day,
      months: _ints(m['BYMONTH']),
    );
  }

  static Set<int> _ints(String? v) => v == null || v.isEmpty
      ? const {}
      : v.split(',').map(int.tryParse).whereType<int>().toSet();

  /// תיאור החזרה החודשית לפי תאריך ההתחלה ("ביום שלישי השני בכל חודש").
  static String monthlyLabel(MonthlyMode mode, CivilDate start) {
    final wd = weekdayNamesFull[start.weekday];
    final nth = (start.day - 1) ~/ 7;
    return switch (mode) {
      MonthlyMode.day => 'ב-${start.day} בכל חודש',
      MonthlyMode.nthWeekday => 'ביום $wd ${ordinalsHe[nth]} בכל חודש',
      MonthlyMode.lastWeekday => 'ביום $wd האחרון בכל חודש',
      MonthlyMode.lastDay => 'ביום האחרון בכל חודש',
    };
  }

  String describe([CivilDate? start]) {
    var label = freq.label;
    if (freq == RepeatFreq.weekly && byDays.isNotEmpty) {
      final days = byDays.toList()..sort();
      label = 'כל שבוע ב${days.map((d) => weekdayLettersHe[d]).join(', ')}';
      if (days.length == 5 && days.first == 0 && days.last == 4) {
        label = 'כל יום א׳-ה׳';
      }
    }
    if (freq == RepeatFreq.monthly && start != null) {
      label = monthlyLabel(monthlyMode, start);
    } else if (freq == RepeatFreq.monthly &&
        monthlyMode == MonthlyMode.lastDay) {
      label = 'ביום האחרון בכל חודש';
    }
    if (freq == RepeatFreq.monthly && months.isNotEmpty) {
      final ms = months.toList()..sort();
      label = '$label (${ms.map((m) => monthNamesHeShort[m - 1]).join(', ')})';
    }
    final base = interval == 1 ? label : '$label (כל $interval)';
    if (until != null)
      return '$base עד ${until!.day}.${until!.month}.${until!.year}';
    if (count != null) return '$base, $count פעמים';
    return base;
  }

  /// תאריכי המופעים (לפי תאריך ההתחלה של המופע) בטווח [from, toExclusive).
  Iterable<CivilDate> occurrences(
      CivilDate start, CivilDate from, CivilDate toExclusive,
      {Set<CivilDate> exceptions = const {}}) sync* {
    var n = 0;
    for (final d in _candidates(start, from)) {
      if (!d.isBefore(toExclusive)) return;
      if (until != null && d.isAfter(until!)) return;
      n++;
      if (count != null && n > count!) return;
      if (!d.isBefore(from) && !exceptions.contains(d)) yield d;
    }
  }

  /// כל המועמדים לפי הסדר, החל מתאריך ההתחלה (כולל).
  Iterable<CivilDate> _candidates(CivilDate s, CivilDate from) sync* {
    final h = HebrewDate.fromCivil(s);
    switch (freq) {
      case RepeatFreq.daily:
        var k = 0;
        // דילוג מהיר לחלון (בלי COUNT, שמחייב ספירה מההתחלה)
        if (count == null && from.fixed > s.fixed) {
          k = ((from.fixed - s.fixed) ~/ interval - 1).clamp(0, 1 << 30);
        }
        for (; k < 1000000; k++) {
          yield s.addDays(k * interval);
        }
      case RepeatFreq.weekly:
        final days = byDays.isEmpty ? [s.weekday] : (byDays.toList()..sort());
        final week0 = s.addDays(-s.weekday);
        for (var k = 0; k < 100000; k++) {
          final w = week0.addDays(7 * k * interval);
          for (final d in days) {
            final x = w.addDays(d);
            if (!x.isBefore(s)) yield x;
          }
        }
      case RepeatFreq.monthly:
        for (var k = 0; k < 100000; k++) {
          final m0 = s.month - 1 + k * interval;
          final y = s.year + m0 ~/ 12, m = m0 % 12 + 1;
          if (months.isNotEmpty && !months.contains(m)) continue;
          final x = _inMonth(s, y, m);
          if (x != null && !x.isBefore(s)) yield x;
        }
      case RepeatFreq.yearly:
        for (var k = 0; k < 100000; k++) {
          final y = s.year + k * interval;
          if (s.month == 2 && s.day == 29 && DateTime.utc(y, 3, 0).day != 29) {
            continue;
          }
          yield CivilDate(y, s.month, s.day);
        }
      case RepeatFreq.hebrewYearly:
        for (var k = 0; k < 100000; k++) {
          yield hebrewAnniversary(h, h.year + k * interval).toCivil();
        }
      case RepeatFreq.hebrewMonthly:
        var y = h.year, m = h.month;
        for (var k = 0; k < 100000; k++) {
          final last = HebrewDate.daysInMonth(y, m);
          yield HebrewDate(y, m, h.day > last ? last : h.day).toCivil();
          for (var j = 0; j < interval; j++) {
            final next = _nextHebrewMonth(y, m);
            y = next.$1;
            m = next.$2;
          }
        }
    }
  }

  /// היום המתאים בחודש נתון, לפי סוג החזרה החודשית.
  CivilDate? _inMonth(CivilDate s, int y, int m) {
    final last = DateTime.utc(y, m + 1, 0).day;
    switch (monthlyMode) {
      case MonthlyMode.day:
        return s.day <= last ? CivilDate(y, m, s.day) : null;
      case MonthlyMode.lastDay:
        return CivilDate(y, m, last);
      case MonthlyMode.nthWeekday:
        final nth = (s.day - 1) ~/ 7;
        final first = CivilDate(y, m, 1);
        final offset = (s.weekday - first.weekday + 7) % 7;
        final day = 1 + offset + 7 * nth;
        return day <= last ? CivilDate(y, m, day) : null;
      case MonthlyMode.lastWeekday:
        final lastD = CivilDate(y, m, last);
        final back = (lastD.weekday - s.weekday + 7) % 7;
        return lastD.addDays(-back);
    }
  }

  static (int, int) _nextHebrewMonth(int y, int m) {
    if (m == HebrewMonth.elul) return (y + 1, HebrewMonth.tishrei);
    if (m == HebrewDate.lastMonthOfYear(y)) return (y, HebrewMonth.nisan);
    return (y, m + 1);
  }
}

/// יום השנה העברי בשנה נתונה (יום הולדת עברי):
/// אדר בשנה פשוטה -> אדר ב׳ במעוברת; אדר א׳/ב׳ -> אדר בפשוטה;
/// ל׳ בחודש שאין בו ל׳ -> כ״ט.
HebrewDate hebrewAnniversary(HebrewDate orig, int year) {
  var m = orig.month;
  final leapTarget = HebrewDate.isLeapYear(year);
  if (!orig.isLeap && m == HebrewMonth.adar && leapTarget)
    m = HebrewMonth.adar2;
  if (orig.isLeap &&
      (m == HebrewMonth.adar || m == HebrewMonth.adar2) &&
      !leapTarget) m = HebrewMonth.adar;
  final last = HebrewDate.daysInMonth(year, m);
  return HebrewDate(year, m, orig.day > last ? last : orig.day);
}
