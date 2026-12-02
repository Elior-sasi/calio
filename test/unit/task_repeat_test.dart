import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/holidays.dart';
import 'package:calio/domain/quick_add.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/domain/task_repeat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = CivilDate(2026, 11, 29); // ראשון

  group('משפט עם חזרה', () {
    test('כל יום שני ב-20', () {
      final r = QuickAdd.parse('להוציא זבל כל יום שני ב-20', today);
      expect(r.title, 'להוציא זבל');
      expect(r.repeat?.freq, RepeatFreq.weekly);
      expect(r.repeat?.byDays, {1});
      expect(r.date, const CivilDate(2026, 11, 30));
      expect(r.hour, 20);
    });
    test('כל יומיים / כל 3 שבועות / כל חודש / כל יום חול', () {
      final a = QuickAdd.parse('להשקות כל יומיים', today).repeat!;
      expect((a.freq, a.interval), (RepeatFreq.daily, 2));
      final b = QuickAdd.parse('ניקיון כל 3 שבועות', today).repeat!;
      expect((b.freq, b.interval), (RepeatFreq.weekly, 3));
      final c = QuickAdd.parse('חשבון חשמל כל חודש', today).repeat!;
      expect(c.freq, RepeatFreq.monthly);
      final d = QuickAdd.parse('ספורט כל יום חול', today).repeat!;
      expect(d.byDays, {0, 1, 2, 3, 4});
    });
    test('כל שבוע מחר: היום בשבוע לפי התאריך', () {
      final r = QuickAdd.parse('חוג כל שבוע מחר', today);
      expect(r.repeat?.byDays, {1});
      expect(r.date, const CivilDate(2026, 11, 30));
    });
    test('הסימון במשפט מצביע על המילים שזוהו', () {
      const s = 'לקנות חלב מחר ב-10';
      final r = QuickAdd.parse(s, today);
      final words = [for (final (a, b) in r.spans) s.substring(a, b)];
      expect(words, ['מחר', 'ב-10']);
    });
    test('בלי מילות זמן - אין חזרה ואין סימון', () {
      final r = QuickAdd.parse('לקנות חלב', today);
      expect(r.repeat, isNull);
      expect(r.spans, isEmpty);
      expect(r.found, isFalse);
    });
  });

  group('המשימה הבאה', () {
    test('שבועי בב׳ וד׳ - לפי לוח קבוע', () {
      const rep = TaskRepeat(Recurrence(RepeatFreq.weekly, byDays: {1, 3}));
      // ב׳ 30.11 בוצעה בזמן -> ד׳ 2.12
      expect(
          rep.next(
              const CivilDate(2026, 11, 30), const CivilDate(2026, 11, 30)),
          const CivilDate(2026, 12, 2));
    });
    test('בוצעה באיחור - הבאה לא בעבר', () {
      const rep = TaskRepeat(Recurrence(RepeatFreq.daily));
      expect(rep.next(const CivilDate(2026, 11, 20), today), today);
    });
    test('מיום הביצוע: שבועיים אחרי שסיימתי', () {
      const rep = TaskRepeat(Recurrence(RepeatFreq.weekly, interval: 2),
          fromCompletion: true);
      expect(rep.next(const CivilDate(2026, 11, 1), today),
          const CivilDate(2026, 12, 13));
    });
    test('דילוג על שבת', () {
      const rep = TaskRepeat(Recurrence(RepeatFreq.daily), skipHoly: true);
      final cal = HolidayCalendar();
      // ו׳ 4.12 -> הבא שבת 5.12 -> עובר לראשון 6.12
      expect(
          rep.next(const CivilDate(2026, 12, 4), const CivilDate(2026, 12, 4),
              isHoly: cal.isHolyDay),
          const CivilDate(2026, 12, 6));
    });
    test('סיום אחרי N פעמים ובתאריך', () {
      const two = TaskRepeat(Recurrence(RepeatFreq.daily, count: 2));
      final n = two.forNext();
      expect(n.rule.count, 1);
      expect(n.next(today, today), isNull);
      final until =
          TaskRepeat(Recurrence(RepeatFreq.daily, until: today.addDays(1)));
      expect(until.next(today.addDays(1), today.addDays(1)), isNull);
    });
    test('שנתי עברי', () {
      const rep = TaskRepeat(Recurrence(RepeatFreq.hebrewYearly));
      final d =
          const CivilDate(2026, 12, 7); // כ״ז כסלו? כל שנה באותו תאריך עברי
      final n = rep.next(d, d)!;
      expect(HebrewDate.fromCivil(n).day, HebrewDate.fromCivil(d).day);
      expect(HebrewDate.fromCivil(n).month, HebrewDate.fromCivil(d).month);
      expect(n.year, 2027);
    });
    test('נשמר ונטען', () {
      const rep = TaskRepeat(Recurrence(RepeatFreq.weekly, byDays: {1}),
          fromCompletion: true, skipHoly: true);
      final back = TaskRepeat.decode(rep.encode())!;
      expect(back.encode(), rep.encode());
      expect(back.describe(today), 'שבוע אחרי הביצוע · לא בשבת ובחג');
    });
  });

  test('כל שבועיים - תיאור בעברית רגילה', () {
    expect(
        const Recurrence(RepeatFreq.weekly, interval: 2, byDays: {5})
            .describe(const CivilDate(2026, 12, 4)),
        'כל שבועיים ביום שישי');
    expect(
        const Recurrence(RepeatFreq.weekly, interval: 3, byDays: {1})
            .describe(const CivilDate(2026, 12, 7)),
        'כל 3 שבועות ביום שני');
  });
}
