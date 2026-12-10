/// מנוע זמני היום מקומי (אלגוריתם NOAA), לפי קווי רוחב ואורך ואזור זמן IANA.
/// אין תלות ברשימת ערים או ברשת. נבדק מול Hebcal (ראו test/unit/zmanim_test.dart).
library;

import 'dart:math' as math;

import 'package:timezone/timezone.dart' as tz;

import 'hebrew_date.dart';

class GeoLocation {
  final String name;
  final double latitude;
  final double longitude;
  final String tzid;
  const GeoLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.tzid,
  });

  Map<String, Object> toJson() => {
        'name': name,
        'lat': latitude,
        'lng': longitude,
        'tz': tzid,
      };
  static GeoLocation fromJson(Map<String, dynamic> j) => GeoLocation(
        name: j['name'] as String,
        latitude: (j['lat'] as num).toDouble(),
        longitude: (j['lng'] as num).toDouble(),
        tzid: j['tz'] as String,
      );
}

/// שיטת חישוב הבדלה / צאת שבת.
enum HavdalahMethod {
  degrees85('צאת הכוכבים 8.5°'),
  minutes42('42 דקות אחרי השקיעה'),
  minutes50('50 דקות אחרי השקיעה'),
  minutes72('72 דקות (רבנו תם)');

  final String label;
  const HavdalahMethod(this.label);
}

class Zmanim {
  final GeoLocation location;
  Zmanim(this.location);

  static const double _sunriseZenith = 90.833; // כולל שבירה וקוטר השמש, בגובה 0
  tz.Location get _tz => tz.getLocation(location.tzid);

  /// זמן אירוע שמש בדקות UTC מחצות UTC של התאריך, או null כשאין אירוע (קווי רוחב קיצוניים).
  double? _eventUtcMinutes(
    CivilDate date,
    double zenith, {
    required bool rising,
  }) {
    final jd = date.fixed + 1721424.5;
    final lat = location.latitude, lon = location.longitude;
    var est = 720 - 4 * lon;
    for (var i = 0; i < 3; i++) {
      final t = (jd + est / 1440 - 2451545) / 36525;
      final p = _sunPosition(t);
      final cosH = math.cos(_rad(zenith)) /
              (math.cos(_rad(lat)) * math.cos(p.declination)) -
          math.tan(_rad(lat)) * math.tan(p.declination);
      if (cosH < -1 || cosH > 1) return null;
      final h = _deg(math.acos(cosH));
      est = rising
          ? 720 - 4 * (lon + h) - p.eqTime
          : 720 - 4 * (lon - h) - p.eqTime;
    }
    return est;
  }

  tz.TZDateTime? _toLocal(CivilDate date, double? minutesUtc) {
    if (minutesUtc == null) return null;
    final utc = date.toUtcMidnight().add(
          Duration(microseconds: (minutesUtc * 60e6).round()),
        );
    return tz.TZDateTime.from(utc, _tz);
  }

  tz.TZDateTime? sunrise(CivilDate d) =>
      _toLocal(d, _eventUtcMinutes(d, _sunriseZenith, rising: true));
  tz.TZDateTime? sunset(CivilDate d) =>
      _toLocal(d, _eventUtcMinutes(d, _sunriseZenith, rising: false));

  /// השמש X מעלות מתחת לאופק (גאומטרי).
  tz.TZDateTime? sunBelowHorizon(
    CivilDate d,
    double degrees, {
    required bool morning,
  }) =>
      _toLocal(d, _eventUtcMinutes(d, 90 + degrees, rising: morning));

  tz.TZDateTime? alotHashachar(CivilDate d) =>
      sunBelowHorizon(d, 16.1, morning: true);
  tz.TZDateTime? misheyakir(CivilDate d) =>
      sunBelowHorizon(d, 11.5, morning: true);
  tz.TZDateTime? tzeit(CivilDate d) => sunBelowHorizon(d, 8.5, morning: false);

  /// שעה זמנית גר״א: (שקיעה - זריחה) / 12
  Duration? _shaahZmanitGra(CivilDate d) {
    final r = sunrise(d), s = sunset(d);
    if (r == null || s == null) return null;
    return Duration(microseconds: s.difference(r).inMicroseconds ~/ 12);
  }

  /// שעה זמנית מג״א: (צאת 72 - עלות 72) / 12
  Duration? _shaahZmanitMga(CivilDate d) {
    final r = sunrise(d), s = sunset(d);
    if (r == null || s == null) return null;
    final start = r.subtract(const Duration(minutes: 72));
    final end = s.add(const Duration(minutes: 72));
    return Duration(microseconds: end.difference(start).inMicroseconds ~/ 12);
  }

  tz.TZDateTime? _graHours(CivilDate d, double hours) {
    final r = sunrise(d), h = _shaahZmanitGra(d);
    if (r == null || h == null) return null;
    return r.add(Duration(microseconds: (h.inMicroseconds * hours).round()));
  }

  tz.TZDateTime? _mgaHours(CivilDate d, double hours) {
    final r = sunrise(d), h = _shaahZmanitMga(d);
    if (r == null || h == null) return null;
    return r
        .subtract(const Duration(minutes: 72))
        .add(Duration(microseconds: (h.inMicroseconds * hours).round()));
  }

  tz.TZDateTime? sofZmanShmaGra(CivilDate d) => _graHours(d, 3);
  tz.TZDateTime? sofZmanShmaMga(CivilDate d) => _mgaHours(d, 3);
  tz.TZDateTime? sofZmanTfillaGra(CivilDate d) => _graHours(d, 4);
  tz.TZDateTime? sofZmanTfillaMga(CivilDate d) => _mgaHours(d, 4);
  tz.TZDateTime? chatzot(CivilDate d) => _graHours(d, 6);
  tz.TZDateTime? minchaGedola(CivilDate d) => _graHours(d, 6.5);
  tz.TZDateTime? minchaKetana(CivilDate d) => _graHours(d, 9.5);
  tz.TZDateTime? plagHamincha(CivilDate d) => _graHours(d, 10.75);

  /// הדלקת נרות: שקיעה פחות X דקות, מעוגל כלפי מטה לדקה (מוקדם = מחמיר).
  tz.TZDateTime? candleLighting(CivilDate d, int minutesBefore) {
    final s = sunset(d);
    if (s == null) return null;
    return _floorMinute(s.subtract(Duration(minutes: minutesBefore)));
  }

  /// הבדלה / צאת שבת וחג, מעוגל כלפי מעלה לדקה (מאוחר = מחמיר).
  tz.TZDateTime? havdalah(CivilDate d, HavdalahMethod method) {
    tz.TZDateTime? t;
    switch (method) {
      case HavdalahMethod.degrees85:
        t = tzeit(d);
      case HavdalahMethod.minutes42:
        t = sunset(d)?.add(const Duration(minutes: 42));
      case HavdalahMethod.minutes50:
        t = sunset(d)?.add(const Duration(minutes: 50));
      case HavdalahMethod.minutes72:
        t = sunset(d)?.add(const Duration(minutes: 72));
    }
    return t == null ? null : _ceilMinute(t);
  }

  static tz.TZDateTime _floorMinute(tz.TZDateTime t) =>
      tz.TZDateTime(t.location, t.year, t.month, t.day, t.hour, t.minute);

  static tz.TZDateTime _ceilMinute(tz.TZDateTime t) {
    final f = _floorMinute(t);
    return (t.second == 0 && t.millisecond == 0 && t.microsecond == 0)
        ? f
        : f.add(const Duration(minutes: 1));
  }
}

class _SunPos {
  final double declination; // רדיאנים
  final double eqTime; // דקות
  const _SunPos(this.declination, this.eqTime);
}

_SunPos _sunPosition(double t) {
  final l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360;
  final m = 357.52911 + t * (35999.05029 - 0.0001537 * t);
  final e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
  final c = math.sin(_rad(m)) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
      math.sin(_rad(2 * m)) * (0.019993 - 0.000101 * t) +
      math.sin(_rad(3 * m)) * 0.000289;
  final omega = 125.04 - 1934.136 * t;
  final appLong = l0 + c - 0.00569 - 0.00478 * math.sin(_rad(omega));
  final eps0 = 23 +
      (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60;
  final eps = eps0 + 0.00256 * math.cos(_rad(omega));
  final decl = math.asin(math.sin(_rad(eps)) * math.sin(_rad(appLong)));
  final y = math.pow(math.tan(_rad(eps) / 2), 2).toDouble();
  final eq = 4 *
      _deg(
        y * math.sin(2 * _rad(l0)) -
            2 * e * math.sin(_rad(m)) +
            4 * e * y * math.sin(_rad(m)) * math.cos(2 * _rad(l0)) -
            0.5 * y * y * math.sin(4 * _rad(l0)) -
            1.25 * e * e * math.sin(2 * _rad(m)),
      );
  return _SunPos(decl, eq);
}

double _rad(double d) => d * math.pi / 180;
double _deg(double r) => r * 180 / math.pi;

/// יישובים מובנים לבחירה מהירה. כל נקודה אחרת נתמכת בהזנת קואורדינטות.
const builtInLocations = <GeoLocation>[
  GeoLocation(
    name: 'ירושלים',
    latitude: 31.7683,
    longitude: 35.2137,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'תל אביב-יפו',
    latitude: 32.0853,
    longitude: 34.7818,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'חיפה',
    latitude: 32.7940,
    longitude: 34.9896,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'באר שבע',
    latitude: 31.2518,
    longitude: 34.7913,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'בני ברק',
    latitude: 32.0807,
    longitude: 34.8338,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'פתח תקווה',
    latitude: 32.0840,
    longitude: 34.8878,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'אשדוד',
    latitude: 31.8014,
    longitude: 34.6435,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'נתניה',
    latitude: 32.3215,
    longitude: 34.8532,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'צפת',
    latitude: 32.9646,
    longitude: 35.4960,
    tzid: 'Asia/Jerusalem',
  ),
  GeoLocation(
    name: 'אילת',
    latitude: 29.5577,
    longitude: 34.9519,
    tzid: 'Asia/Jerusalem',
  ),
];

/// כותרות של זמני שבת/חג שאפליקציות אחרות כותבות ליומן.
/// האם כותרת היא זמן שבת/חג (גם עם אימוג׳י, ניקוד, מקף עברי או סימני כיוון).
bool isShabbatTitle(String title) {
  if (title.contains('🕯')) return true;
  final clean = title
      .replaceAll(RegExp(r'[\u0591-\u05C7]'), '')
      .replaceAll(RegExp(r'[^\u05D0-\u05EA]+'), ' ');
  return shabbatTitle.hasMatch(clean);
}

/// גם בשם החג: "צאת פסח", "כניסת ראש השנה", "יציאת יום כיפור".
final shabbatTitle = RegExp(
  r'(הדלקת\s*נרות|מוצ\s*ש(?![\u05D0-\u05EA])|מוצש|הבדלה|תחילת\s*צום|סיום\s*צום|סוף\s*צום|'
  r'(מוצאי|כניסת|צאת|יציאת|סיום)\s*(ה?שבת|ה?חג|יום\s*טוב|פסח|סוכות|שבועות|ראש\s*השנה|יום\s*(ה)?כיפורים|יום\s*כיפור|שמחת\s*תורה|שמיני\s*עצרת))',
);
