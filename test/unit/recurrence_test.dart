import 'package:calio/data/database.dart';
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
}
