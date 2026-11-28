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

class Recurrence {
  final RepeatFreq freq;
  final int interval;
  final CivilDate? until; // כולל
  final int? count;

  const Recurrence(this.freq, {this.interval = 1, this.until, this.count});

  /// "FREQ=weekly;INTERVAL=1;UNTIL=2027-01-01;COUNT=10"
  String encode() => [
        'FREQ=${freq.name}',
        'INTERVAL=$interval',
        if (until != null) 'UNTIL=${until!.iso}',
        if (count != null) 'COUNT=$count',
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
    );
  }

  String describe() {
    final base = interval == 1 ? freq.label : '${freq.label} (כל $interval)';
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
    final startHeb = HebrewDate.fromCivil(start);
    for (var k = 0; k < 100000; k++) {
      final d = _nth(start, startHeb, k);
      if (d == null) {
        if (freq == RepeatFreq.monthly || freq == RepeatFreq.yearly)
          continue; // חודש בלי היום הזה
        break;
      }
      if (!d.isBefore(toExclusive)) return;
      if (until != null && d.isAfter(until!)) return;
      n++;
      if (count != null && n > count!) return;
      if (!d.isBefore(from) && !exceptions.contains(d)) yield d;
      if (k > 0 && freq == RepeatFreq.daily && d.isBefore(from)) {
        // דילוג מהיר לחלון (בלי COUNT, שמחייב ספירה מההתחלה)
        if (count == null) {
          final skip = ((from.fixed - d.fixed) ~/ interval) - 1;
          if (skip > 1) k += skip;
        }
      }
    }
  }

  CivilDate? _nth(CivilDate s, HebrewDate h, int k) {
    final i = k * interval;
    switch (freq) {
      case RepeatFreq.daily:
        return s.addDays(i);
      case RepeatFreq.weekly:
        return s.addDays(7 * i);
      case RepeatFreq.monthly:
        final m0 = s.month - 1 + i;
        final y = s.year + m0 ~/ 12, m = m0 % 12 + 1;
        final last = DateTime.utc(y, m + 1, 0).day;
        return s.day <= last ? CivilDate(y, m, s.day) : null;
      case RepeatFreq.yearly:
        final y = s.year + i;
        if (s.month == 2 && s.day == 29 && DateTime.utc(y, 3, 0).day != 29)
          return null;
        return CivilDate(y, s.month, s.day);
      case RepeatFreq.hebrewYearly:
        return hebrewAnniversary(h, h.year + i).toCivil();
      case RepeatFreq.hebrewMonthly:
        var y = h.year, m = h.month;
        for (var j = 0; j < i; j++) {
          final next = _nextHebrewMonth(y, m);
          y = next.$1;
          m = next.$2;
        }
        final last = HebrewDate.daysInMonth(y, m);
        return HebrewDate(y, m, h.day > last ? last : h.day).toCivil();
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
