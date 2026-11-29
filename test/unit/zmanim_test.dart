import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/jewish_day_service.dart';
import 'package:calio/domain/holidays.dart';
import 'package:calio/domain/zmanim.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const jerusalem = GeoLocation(
    name: 'ירושלים',
    latitude: 31.7683,
    longitude: 35.2137,
    tzid: 'Asia/Jerusalem');
const telAviv = GeoLocation(
    name: 'תל אביב',
    latitude: 32.0853,
    longitude: 34.7818,
    tzid: 'Asia/Jerusalem');

void expectNear(DateTime? actual, DateTime expected, {int minutes = 1}) {
  expect(actual, isNotNull);
  final diff = actual!.difference(expected).inSeconds.abs();
  expect(diff <= minutes * 60, isTrue,
      reason: 'actual $actual expected $expected');
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test('ירושלים, וישב תשפ״ז: הדלקה 15:54 (40 דק׳), הבדלה 17:14 - Hebcal', () {
    final z = Zmanim(jerusalem);
    final loc = tz.getLocation('Asia/Jerusalem');
    expectNear(z.candleLighting(const CivilDate(2026, 12, 4), 40),
        tz.TZDateTime(loc, 2026, 12, 4, 15, 54));
    expectNear(
        z.havdalah(const CivilDate(2026, 12, 5), HavdalahMethod.degrees85),
        tz.TZDateTime(loc, 2026, 12, 5, 17, 14));
  });

  test(
      'תל אביב, קורח תשפ״ז, שעון קיץ: הדלקה 19:31 (20 דק׳), הבדלה 20:33 - Hebcal',
      () {
    final z = Zmanim(telAviv);
    final loc = tz.getLocation('Asia/Jerusalem');
    final cl = z.candleLighting(const CivilDate(2027, 7, 2), 20)!;
    expectNear(cl, tz.TZDateTime(loc, 2027, 7, 2, 19, 31));
    expect(cl.timeZoneOffset, const Duration(hours: 3));
    expectNear(
        z.havdalah(const CivilDate(2027, 7, 3), HavdalahMethod.degrees85),
        tz.TZDateTime(loc, 2027, 7, 3, 20, 33));
  });

  test('סדר זמני היום הגיוני', () {
    final z = Zmanim(jerusalem);
    const d = CivilDate(2027, 3, 1);
    final seq = [
      z.alotHashachar(d),
      z.misheyakir(d),
      z.sunrise(d),
      z.sofZmanShmaMga(d),
      z.sofZmanShmaGra(d),
      z.sofZmanTfillaGra(d),
      z.chatzot(d),
      z.minchaGedola(d),
      z.minchaKetana(d),
      z.plagHamincha(d),
      z.sunset(d),
      z.tzeit(d),
    ];
    for (var i = 1; i < seq.length; i++) {
      expect(seq[i]!.isAfter(seq[i - 1]!), isTrue, reason: 'index $i');
    }
  });

  test('קו רוחב קיצוני: אין זריחה - מחזיר null ולא ממציא זמן', () {
    const tromso = GeoLocation(
        name: 'Tromsø',
        latitude: 69.6492,
        longitude: 18.9553,
        tzid: 'Europe/Oslo');
    expect(Zmanim(tromso).sunrise(const CivilDate(2026, 12, 21)), isNull);
  });

  test('יישוב קטן לפי קואורדינטות בלבד (מצפה רמון)', () {
    const mr = GeoLocation(
        name: 'מצפה רמון',
        latitude: 30.6100,
        longitude: 34.8015,
        tzid: 'Asia/Jerusalem');
    final s = Zmanim(mr).sunset(const CivilDate(2026, 12, 4));
    expect(s, isNotNull);
    expect(s!.hour, 16);
  });

  group('הדלקה והבדלה סביב חגים', () {
    final svc = JewishDayService();
    List<ShabbatTime> times(CivilDate d) => svc
        .dayInfo(d,
            location: jerusalem,
            candleMinutes: 40,
            havdalah: HavdalahMethod.degrees85,
            categories: HolidayCategory.values.toSet(),
            withTimes: true)
        .times;

    test('צומות: צום גדליה מעלות השחר עד צאת; תשעה באב מהשקיעה של אתמול', () {
      expect(times(const CivilDate(2027, 10, 4)).map((t) => t.kind),
          [ShabbatTimeKind.fastStart, ShabbatTimeKind.fastEnd]);
      expect(times(const CivilDate(2027, 8, 11)).map((t) => t.kind),
          [ShabbatTimeKind.fastStart]);
      expect(times(const CivilDate(2027, 8, 12)).map((t) => t.kind),
          [ShabbatTimeKind.fastEnd]);
    });

    test('שישי רגיל - הדלקה, שבת - הבדלה', () {
      expect(times(const CivilDate(2026, 12, 4)).single.kind,
          ShabbatTimeKind.candleLighting);
      expect(times(const CivilDate(2026, 12, 5)).single.kind,
          ShabbatTimeKind.havdalah);
      expect(times(const CivilDate(2026, 12, 6)), isEmpty);
    });

    test('ראש השנה תשפ״ח (שבת-ראשון): שבת -> הדלקה אחרי צאת, ראשון -> הבדלה',
        () {
      expect(times(const CivilDate(2027, 10, 1)).single.kind,
          ShabbatTimeKind.candleLighting);
      expect(times(const CivilDate(2027, 10, 2)).single.kind,
          ShabbatTimeKind.candleLightingAfter);
      expect(times(const CivilDate(2027, 10, 3)).single.kind,
          ShabbatTimeKind.havdalah);
    });

    test('ערב יום כיפור - הדלקה; מוצאי יום כיפור - הבדלה', () {
      expect(times(const CivilDate(2027, 10, 10)).single.kind,
          ShabbatTimeKind.candleLighting);
      expect(times(const CivilDate(2027, 10, 11)).single.kind,
          ShabbatTimeKind.havdalah);
    });
  });
}
