import 'package:timezone/timezone.dart' as tz;

import 'hebrew_date.dart';
import 'holidays.dart';
import 'zmanim.dart';

enum ShabbatTimeKind {
  candleLighting,
  candleLightingAfter,
  havdalah,
  fastStart,
  fastEnd,
}

class ShabbatTime {
  final ShabbatTimeKind kind;
  final tz.TZDateTime time;
  const ShabbatTime(this.kind, this.time);

  String get title => switch (kind) {
        ShabbatTimeKind.candleLighting => 'הדלקת נרות',
        ShabbatTimeKind.candleLightingAfter => 'הדלקת נרות (לא לפני)',
        ShabbatTimeKind.havdalah => 'הבדלה',
        ShabbatTimeKind.fastStart => 'תחילת צום',
        ShabbatTimeKind.fastEnd => 'סיום צום',
      };

  bool get isFast =>
      kind == ShabbatTimeKind.fastStart || kind == ShabbatTimeKind.fastEnd;
}

class JewishDayInfo {
  final CivilDate date;
  final HebrewDate hebrew;
  final List<Holiday> holidays;
  final List<ShabbatTime> times;
  const JewishDayInfo(this.date, this.hebrew, this.holidays, this.times);
}

/// מאחד לוח עברי, חגים וזמני כניסה/יציאה ליום אזרחי. מחושב מקומית, עם מטמון.
class JewishDayService {
  final HolidayCalendar holidays = HolidayCalendar();
  final Map<CivilDate, JewishDayInfo> _cache = {};
  String _cacheKey = '';

  JewishDayInfo dayInfo(
    CivilDate date, {
    required GeoLocation location,
    required int candleMinutes,
    required HavdalahMethod havdalah,
    required Set<HolidayCategory> categories,
    required bool withTimes,
  }) {
    final key =
        '${location.latitude},${location.longitude},${location.tzid},$candleMinutes,${havdalah.name},'
        '${categories.map((c) => c.index).join('.')},$withTimes';
    if (key != _cacheKey) {
      _cache.clear();
      _cacheKey = key;
    }
    return _cache.putIfAbsent(date, () {
      final all = holidays.holidaysOn(date);
      final shown = all.where((h) => categories.contains(h.category)).toList();
      final times = withTimes
          ? _times(
              date,
              Zmanim(location),
              candleMinutes,
              havdalah,
              fasts: categories.contains(HolidayCategory.fast),
            )
          : const <ShabbatTime>[];
      return JewishDayInfo(date, HebrewDate.fromCivil(date), shown, times);
    });
  }

  List<ShabbatTime> _times(
    CivilDate d,
    Zmanim z,
    int candleMinutes,
    HavdalahMethod method, {
    bool fasts = true,
  }) {
    final holyToday = holidays.isHolyDay(d);
    final holyTomorrow = holidays.isHolyDay(d.addDays(1));
    final out = <ShabbatTime>[];
    if (!holyToday && holyTomorrow) {
      final t = z.candleLighting(d, candleMinutes);
      if (t != null) out.add(ShabbatTime(ShabbatTimeKind.candleLighting, t));
    } else if (holyToday && holyTomorrow) {
      if (d.addDays(1).weekday == 6) {
        // יום טוב ביום שישי: הדלקה לשבת לפני השקיעה.
        final t = z.candleLighting(d, candleMinutes);
        if (t != null) out.add(ShabbatTime(ShabbatTimeKind.candleLighting, t));
      } else {
        // שבת/יו״ט שלמחרתו יו״ט: הדלקה מאש קיימת אחרי צאת.
        final t = z.havdalah(d, method);
        if (t != null)
          out.add(ShabbatTime(ShabbatTimeKind.candleLightingAfter, t));
      }
    } else if (holyToday && !holyTomorrow) {
      final t = z.havdalah(d, method);
      if (t != null) out.add(ShabbatTime(ShabbatTimeKind.havdalah, t));
    }
    if (fasts) {
      // צומות: תשעה באב מהשקיעה של אתמול; צום קל מעלות השחר. סיום בצאת הכוכבים.
      // (יום כיפור - כניסה ויציאה כמו חג, למעלה.)
      bool tisha(CivilDate x) =>
          holidays.holidaysOn(x).any((h) => h.title == 'תשעה באב');
      final fastToday =
          holidays.holidaysOn(d).any((h) => h.category == HolidayCategory.fast);
      if (tisha(d.addDays(1))) {
        final t = z.sunset(d);
        if (t != null) out.add(ShabbatTime(ShabbatTimeKind.fastStart, t));
      }
      if (fastToday) {
        if (!tisha(d)) {
          final t = z.alotHashachar(d);
          if (t != null)
            out.insert(0, ShabbatTime(ShabbatTimeKind.fastStart, t));
        }
        final e = z.tzeit(d);
        if (e != null) out.add(ShabbatTime(ShabbatTimeKind.fastEnd, e));
      }
      out.sort((a, b) => a.time.compareTo(b.time));
    }
    return out;
  }
}
