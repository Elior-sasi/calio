import 'package:calio/integrations/google_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const me = 'me@gmail.com';
  final since = DateTime.utc(2026, 12, 1, 10).millisecondsSinceEpoch;
  Map<String, dynamic> ev(
          {String by = 'dana@gmail.com',
          String? name,
          String created = '2026-12-01T11:00:00Z',
          bool invited = false}) =>
      {
        'creator': {'email': by, if (name != null) 'displayName': name},
        'created': created,
        if (invited)
          'attendees': [
            {'email': me, 'self': true}
          ],
      };

  test('someone else added to a shared calendar', () {
    expect(
        GoogleCalendarService.addedByOther(ev(name: 'דנה'), me, since,
            writable: true),
        'דנה');
    expect(GoogleCalendarService.addedByOther(ev(), me, since, writable: true),
        'dana');
  });
  test('ignored: mine, old, invitation, read-only, first sync', () {
    expect(
        GoogleCalendarService.addedByOther(ev(by: 'Me@gmail.com'), me, since,
            writable: true),
        isNull);
    expect(
        GoogleCalendarService.addedByOther(
            ev(created: '2026-12-01T09:00:00Z'), me, since,
            writable: true),
        isNull);
    expect(
        GoogleCalendarService.addedByOther(ev(invited: true), me, since,
            writable: true),
        isNull);
    expect(GoogleCalendarService.addedByOther(ev(), me, since, writable: false),
        isNull);
    expect(GoogleCalendarService.addedByOther(ev(), me, null, writable: true),
        isNull);
  });
}
