import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/holidays.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('המרת תאריכים', () {
    test('28.11.2026 = י״ח כסלו תשפ״ז (Hebcal)', () {
      final h = HebrewDate.fromCivil(const CivilDate(2026, 11, 28));
      expect(h, const HebrewDate(5787, HebrewMonth.kislev, 18));
      expect(h.format(), 'י״ח כסלו תשפ״ז');
    });

    test('23.3.2027 = י״ד אדר ב׳ תשפ״ז, שנה מעוברת (Hebcal)', () {
      final h = HebrewDate.fromCivil(const CivilDate(2027, 3, 23));
      expect(h, const HebrewDate(5787, HebrewMonth.adar2, 14));
      expect(h.isLeap, isTrue);
      expect(h.monthName, 'אדר ב׳');
    });

    test('ראש השנה תשפ״ח = 2.10.2027', () {
      expect(const HebrewDate(5788, HebrewMonth.tishrei, 1).toCivil(),
          const CivilDate(2027, 10, 2));
    });

    test('הלוך ושוב רציף 1900-2200 ללא פערים', () {
      var d = const CivilDate(1900, 1, 1);
      HebrewDate? prev;
      while (d.year < 2200) {
        final h = HebrewDate.fromCivil(d);
        expect(h.toCivil(), d);
        if (prev != null && h.day != 1) expect(h.day, prev.day + 1);
        prev = h;
        d = d.addDays(1);
      }
    });

    test('אורכי שנים חוקיים', () {
      for (var y = 5600; y < 6000; y++) {
        expect(
            [353, 354, 355, 383, 384, 385], contains(HebrewDate.daysInYear(y)));
      }
    });

    test('ראש השנה אינו חל בימים א׳ ד׳ ו׳ (לא אד״ו ראש)', () {
      for (var y = 5600; y < 6000; y++) {
        final w = CivilDate.fromFixed(HebrewDate.newYear(y)).weekday;
        expect([0, 3, 5], isNot(contains(w)), reason: 'שנה $y');
      }
    });
  });

  group('גימטריה', () {
    test('מספרים', () {
      expect(gematria(1), 'א׳');
      expect(gematria(15), 'ט״ו');
      expect(gematria(16), 'ט״ז');
      expect(gematria(18), 'י״ח');
      expect(gematria(30), 'ל׳');
      expect(gematriaYear(5787), 'תשפ״ז');
      expect(gematriaYear(5788), 'תשפ״ח');
    });
  });

  group('חגים - ישראל 2027 מול Hebcal', () {
    final cal = HolidayCalendar();
    List<String> on(int y, int m, int d) =>
        cal.holidaysOn(CivilDate(y, m, d)).map((h) => h.title).toList();

    test('פורים ותענית אסתר', () {
      expect(on(2027, 3, 22), contains('תענית אסתר'));
      expect(on(2027, 3, 23), contains('פורים'));
      expect(on(2027, 3, 24), contains('שושן פורים'));
    });
    test('פסח', () {
      expect(on(2027, 4, 21), contains('ערב פסח'));
      expect(on(2027, 4, 22), contains('פסח'));
      expect(on(2027, 4, 28), contains('שביעי של פסח'));
    });
    test('מועדים מודרניים', () {
      expect(on(2027, 5, 4), contains('יום השואה'));
      expect(on(2027, 5, 11), contains('יום הזיכרון'));
      expect(on(2027, 5, 12), contains('יום העצמאות'));
      expect(on(2027, 6, 4), contains('יום ירושלים'));
    });
    test('צומות', () {
      expect(on(2027, 7, 22), contains('צום י״ז בתמוז'));
      expect(on(2027, 8, 12), contains('תשעה באב'));
      expect(on(2027, 10, 4), contains('צום גדליה'));
    });
    test('חגי תשרי תשפ״ח', () {
      expect(on(2027, 10, 2), contains('ראש השנה תשפ״ח'));
      expect(on(2027, 10, 11), contains('יום כיפור'));
      expect(on(2027, 10, 16), contains('סוכות'));
      expect(on(2027, 10, 22), contains('הושענא רבה'));
      expect(on(2027, 10, 23), contains('שמיני עצרת ושמחת תורה'));
    });
    test('חנוכה - הנר נדלק בערב התאריך (כמו Hebcal)', () {
      expect(on(2027, 12, 24), contains('חנוכה: נר א׳'));
      expect(on(2027, 12, 30), contains('חנוכה: נר ז׳'));
      expect(on(2027, 12, 31), contains('חנוכה: נר ח׳'));
      expect(on(2028, 1, 1).where((t) => t.startsWith('חנוכה')), isEmpty);
    });
    test('ראש חודש', () {
      expect(on(2027, 5, 7), contains('ראש חודש אייר'));
      expect(on(2027, 5, 8), contains('ראש חודש אייר'));
      expect(on(2027, 3, 9), contains('ראש חודש אדר ב׳'));
    });
    test('ימי שבתון', () {
      expect(cal.isHolyDay(const CivilDate(2027, 10, 11)), isTrue); // יום כיפור
      expect(cal.isHolyDay(const CivilDate(2027, 10, 17)),
          isFalse); // חוה״מ, יום ראשון
      expect(
          cal.isHolyDay(const CivilDate(2027, 10, 16)), isTrue); // סוכות + שבת
    });
  });
}
