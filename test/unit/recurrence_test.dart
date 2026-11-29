import 'package:calio/app/settings.dart';
import 'package:calio/data/database.dart';
import 'package:calio/domain/jewish_day_service.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/integrations/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('קידוד ופענוח', () {
    const r = Recurrence(RepeatFreq.weekly,
        interval: 2, until: CivilDate(2027, 1, 1));
    final d = Recurrence.decode(r.encode())!;
    expect(d.freq, RepeatFreq.weekly);
    expect(d.interval, 2);
    expect(d.until, const CivilDate(2027, 1, 1));
  });

  test('שבועי בטווח, עם חריגה ועד תאריך', () {
    const r = Recurrence(RepeatFreq.weekly, until: CivilDate(2026, 12, 31));
    final occ = r.occurrences(const CivilDate(2026, 12, 1),
        const CivilDate(2026, 12, 1), const CivilDate(2027, 2, 1),
        exceptions: {const CivilDate(2026, 12, 15)}).toList();
    expect(occ, [
      const CivilDate(2026, 12, 1),
      const CivilDate(2026, 12, 8),
      const CivilDate(2026, 12, 22),
      const CivilDate(2026, 12, 29)
    ]);
  });

  test('חודשי מדלג על חודש בלי 31', () {
    const r = Recurrence(RepeatFreq.monthly, count: 4);
    final occ = r
        .occurrences(const CivilDate(2027, 1, 31), const CivilDate(2027, 1, 1),
            const CivilDate(2028, 1, 1))
        .toList();
    expect(occ, [
      const CivilDate(2027, 1, 31),
      const CivilDate(2027, 3, 31),
      const CivilDate(2027, 5, 31),
      const CivilDate(2027, 7, 31)
    ]);
  });

  test('יום הולדת עברי: י״ח כסלו בכל שנה', () {
    const r = Recurrence(RepeatFreq.hebrewYearly);
    final occ = r
        .occurrences(const CivilDate(2026, 11, 28), const CivilDate(2027, 1, 1),
            const CivilDate(2030, 1, 1))
        .toList();
    expect(occ.length, 3);
    for (final d in occ) {
      final h = HebrewDate.fromCivil(d);
      expect((h.month, h.day), (HebrewMonth.kislev, 18));
    }
  });

  test('אדר בשנה פשוטה -> אדר ב׳ בשנה מעוברת', () {
    final orig = const HebrewDate(5786, HebrewMonth.adar, 14); // תשפ״ו פשוטה
    expect(HebrewDate.isLeapYear(5786), isFalse);
    expect(hebrewAnniversary(orig, 5787).month, HebrewMonth.adar2);
  });

  test('מאגר: פריסת סדרה, דילוג על מופע, סיום סדרה', () {
    final repo = CalioRepository(CalioDatabase.inMemory());
    final e = CalEvent.timed(
      calendarId: 'local-personal',
      title: 'חוג',
      start: DateTime(2026, 12, 1, 17),
      end: DateTime(2026, 12, 1, 18),
    ).copyWith(
        rrule: const Recurrence(RepeatFreq.weekly).encode(), reminders: [30]);
    repo.saveEvent(e);
    final dec = repo.eventsInRange(
        const CivilDate(2026, 12, 1), const CivilDate(2027, 1, 1));
    expect(dec.length, 5);
    expect(
        dec.every(
            (o) => o.seriesId == e.id && o.startUtc!.toLocal().hour == 17),
        isTrue);
    expect(dec.first.reminders, [30]);
    repo.skipOccurrence(e.id, const CivilDate(2026, 12, 8));
    expect(
        repo
            .eventsInRange(
                const CivilDate(2026, 12, 1), const CivilDate(2027, 1, 1))
            .length,
        4);
    repo.endSeriesBefore(e.id, const CivilDate(2026, 12, 22));
    expect(
        repo
            .eventsInRange(
                const CivilDate(2026, 12, 1), const CivilDate(2027, 1, 1))
            .length,
        2);
    expect(() => repo.saveEvent(dec.first), throwsArgumentError);
  });

  test('תזכורות: רק עתידיות, ממוינות, עד מקסימום', () {
    final now = DateTime(2026, 12, 1, 12);
    final a = CalEvent.timed(
            calendarId: 'x',
            title: 'א',
            start: DateTime(2026, 12, 1, 14),
            end: DateTime(2026, 12, 1, 15))
        .copyWith(reminders: [10, 180]);
    final b = CalEvent.allDayEvent(
            calendarId: 'x', title: 'ב', start: const CivilDate(2026, 12, 2))
        .copyWith(reminders: [0]);
    final up = ReminderScheduler.upcoming([a, b], now);
    expect(up.map((r) => r.at).toList(),
        [DateTime(2026, 12, 1, 13, 50), DateTime(2026, 12, 2, 9)]);
    expect(ReminderScheduler.upcoming([a, b], now, max: 1).length, 1);
  });

  test('תכנון התראות: משימה, הדלקת נרות, תקציר, השתקה בשבת', () {
    tzdata.initializeTimeZones();
    final repo = CalioRepository(CalioDatabase.inMemory());
    final settings = AppSettings(repo)
      ..candleReminder = 60
      ..dailySummaryHour = 7
      ..muteOnShabbat = true;
    final jewish = JewishDayService();
    final sched = ReminderScheduler(repo,
        today: () => const CivilDate(2026, 12, 3),
        settings: settings,
        dayInfo: (d) => jewish.dayInfo(d,
            location: settings.location,
            candleMinutes: settings.candleMinutes,
            havdalah: settings.havdalahMethod,
            categories: const {},
            withTimes: true));
    repo.saveTask(CalTask.create('משימה', due: const CivilDate(2026, 12, 4)));
    // אירוע בשבת בצהריים עם תזכורת - צריך להיות מושתק
    repo.saveEvent(CalEvent.timed(
            calendarId: 'local-personal',
            title: 'בשבת',
            start: DateTime(2026, 12, 5, 12),
            end: DateTime(2026, 12, 5, 13))
        .copyWith(reminders: [0]));
    final plan = sched.plan(DateTime(2026, 12, 3, 8));
    expect(plan.any((n) => n.title == 'משימה: משימה'), isTrue);
    expect(plan.any((n) => n.title.startsWith('הדלקת נרות בעוד 60')), isTrue);
    expect(plan.where((n) => n.title == 'היום ב-Calio').length, greaterThan(5));
    expect(plan.any((n) => n.title == 'בשבת'), isFalse);
    // תקציר של שבת מושתק
    expect(
        plan.any((n) =>
            n.title == 'היום ב-Calio' && n.at == DateTime(2026, 12, 5, 7)),
        isFalse);
  });

  group('חזרות מתקדמות', () {
    const s = CivilDate(2026, 12, 1); // יום שלישי
    test('שבועי בימים נבחרים', () {
      const r = Recurrence(RepeatFreq.weekly, byDays: {0, 2});
      final d = r.occurrences(s, s, const CivilDate(2026, 12, 15)).toList();
      expect(d, const [
        CivilDate(2026, 12, 1),
        CivilDate(2026, 12, 6),
        CivilDate(2026, 12, 8),
        CivilDate(2026, 12, 13),
      ]);
      expect(Recurrence.decode(r.encode())!.byDays, {0, 2});
    });
    test('יום שלישי הראשון / האחרון / היום האחרון בחודש', () {
      Recurrence m(MonthlyMode x) =>
          Recurrence(RepeatFreq.monthly, monthlyMode: x);
      expect(
          m(MonthlyMode.nthWeekday)
              .occurrences(s, s, const CivilDate(2027, 2, 1))
              .toList(),
          const [CivilDate(2026, 12, 1), CivilDate(2027, 1, 5)]);
      expect(
          m(MonthlyMode.lastWeekday)
              .occurrences(s, s, const CivilDate(2027, 2, 1))
              .toList(),
          const [CivilDate(2026, 12, 29), CivilDate(2027, 1, 26)]);
      expect(
          m(MonthlyMode.lastDay)
              .occurrences(s, s, const CivilDate(2027, 3, 1))
              .toList(),
          const [
            CivilDate(2026, 12, 31),
            CivilDate(2027, 1, 31),
            CivilDate(2027, 2, 28)
          ]);
    });
    test('רק בחודשים מסוימים', () {
      const r = Recurrence(RepeatFreq.monthly, months: {1, 3});
      expect(r.occurrences(s, s, const CivilDate(2027, 4, 1)).toList(),
          const [CivilDate(2027, 1, 1), CivilDate(2027, 3, 1)]);
    });
  });
}
