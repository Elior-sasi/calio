import 'package:timezone/timezone.dart' as tz;

import 'hebrew_date.dart';
import 'holidays.dart';
import 'zmanim.dart';

enum ShabbatTimeKind { candleLighting, candleLightingAfter, havdalah }

class ShabbatTime {
  final ShabbatTimeKind kind;
  final tz.TZDateTime time;
  const ShabbatTime(this.kind, this.time);

  String get title => switch (kind) {
        ShabbatTimeKind.candleLighting => 'הדלקת נרות',
        ShabbatTimeKind.candleLightingAfter => 'הדלקת נרות (לא לפני)',
        ShabbatTimeKind.havdalah => 'הבדלה',
      };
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
          ? _times(date, Zmanim(location), candleMinutes, havdalah)
          : const <ShabbatTime>[];
      return JewishDayInfo(date, HebrewDate.fromCivil(date), shown, times);
    });
  }

  List<ShabbatTime> _times(
      CivilDate d, Zmanim z, int candleMinutes, HavdalahMethod method) {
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
    return out;
  }
}
