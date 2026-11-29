import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/ics.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/integrations/google_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('משתתפים מ-Google', () {
    final e = GoogleCalendarService.eventFromGoogle({
      'id': 'a1',
      'summary': 'ישיבה',
      'start': {'dateTime': '2026-12-01T10:00:00+02:00'},
      'end': {'dateTime': '2026-12-01T11:00:00+02:00'},
      'attendees': [
        {'email': 'me@x.com', 'self': true, 'responseStatus': 'declined'},
        {
          'email': 'dana@x.com',
          'displayName': 'דנה',
          'organizer': true,
          'responseStatus': 'accepted'
        },
      ],
    }, 'google:primary')!;
    expect(e.attendees.length, 2);
    expect(e.myResponse, 'declined');
  });

  test('משתתפים נשמרים, ו-ICS כולל הזמנה וחזרה מתקדמת', () {
    final repo = CalioRepository(CalioDatabase.inMemory());
    final e = CalEvent.timed(
      calendarId: 'local-personal',
      title: 'חוג',
      start: DateTime(2026, 12, 1, 17),
      end: DateTime(2026, 12, 1, 18),
    ).copyWith(
        attendees: const [Attendee('dana@x.com', name: 'דנה')],
        rrule: const Recurrence(RepeatFreq.weekly, byDays: {0, 2}).encode());
    repo.saveEvent(e);
    expect(repo.event(e.id)!.attendees.single.email, 'dana@x.com');
    final ics = buildIcs([repo.event(e.id)!]);
    expect(ics, contains('ATTENDEE;CN=דנה'));
    expect(ics, contains('BYDAY=SU,TU'));
  });
}
