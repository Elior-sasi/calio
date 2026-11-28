import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/ics.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ICS: אירוע עם שעה, יום שלם, חזרה, תזכורת ותווים מיוחדים', () {
    final a = CalEvent.timed(
      id: 'a',
      calendarId: 'local-personal',
      title: 'פגישה, חשובה; מאוד',
      start: DateTime.utc(2026, 12, 1, 8),
      end: DateTime.utc(2026, 12, 1, 9),
      location: 'תל אביב',
    ).copyWith(
        rrule: const Recurrence(RepeatFreq.weekly, until: CivilDate(2027, 1, 1))
            .encode(),
        reminders: [30]);
    final b = CalEvent.allDayEvent(
        id: 'b',
        calendarId: 'local-personal',
        title: 'חופש',
        start: const CivilDate(2026, 12, 3));
    final ics = buildIcs([a, b], now: DateTime.utc(2026, 11, 28));
    expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
    expect(ics, contains('DTSTART:20261201T080000Z'));
    expect(ics, contains(r'SUMMARY:פגישה\, חשובה\; מאוד'));
    expect(ics, contains('RRULE:FREQ=WEEKLY;UNTIL=20270101'));
    expect(ics, contains('TRIGGER:-PT30M'));
    expect(ics, contains('DTSTART;VALUE=DATE:20261203'));
    expect(ics, contains('DTEND;VALUE=DATE:20261204'));
    for (final line in ics.split('\r\n')) {
      expect(line.codeUnits.length <= 75 * 2, isTrue);
    }
  });

  test('טקסט לשיתוף', () {
    final e = CalEvent.allDayEvent(
            id: 'x',
            calendarId: 'c',
            title: 'טיול',
            start: const CivilDate(2026, 12, 3),
            location: 'גליל')
        .copyWith(sticker: '🚗');
    final t = shareText(e, (d) => '${d.day}.${d.month}', (t) => '');
    expect(t, '📅 🚗 טיול\n3.12\n📍 גליל');
  });
}
