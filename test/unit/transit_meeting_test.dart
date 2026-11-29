import 'package:calio/app/settings.dart';
import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/integrations/links.dart';
import 'package:calio/integrations/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  test('זיהוי קישור פגישה', () {
    expect(findMeetingUrl('בבית https://us02web.zoom.us/j/123?pwd=x שלום'),
        'https://us02web.zoom.us/j/123?pwd=x');
    expect(findMeetingUrl('meet https://meet.google.com/abc-defg-hij'),
        'https://meet.google.com/abc-defg-hij');
    expect(findMeetingUrl('רחוב הרצל 1'), isNull);
    expect(meetingServiceName('https://meet.google.com/x'), 'Google Meet');
    final e = CalEvent.timed(
        calendarId: 'c',
        title: 'ש',
        start: DateTime(2026, 12, 1, 10),
        end: DateTime(2026, 12, 1, 11),
        description: 'https://zoom.us/j/9');
    expect(e.joinUrl, 'https://zoom.us/j/9');
    expect(e.copyWith(meetingUrl: createMeetMarker).joinUrl,
        'https://zoom.us/j/9');
  });

  test('שמירת קישור וזמן נסיעה במסד', () {
    final repo = CalioRepository(CalioDatabase.inMemory());
    final e = CalEvent.timed(
            calendarId: 'local-personal',
            title: 'פגישה',
            start: DateTime(2026, 12, 1, 10),
            end: DateTime(2026, 12, 1, 11))
        .copyWith(meetingUrl: 'https://meet.google.com/a', travelMinutes: 30);
    repo.saveEvent(e);
    final back = repo.event(e.id)!;
    expect(back.meetingUrl, 'https://meet.google.com/a');
    expect(back.travelMinutes, 30);
  });

  test('התראת יציאה לפי זמן נסיעה ומרווח', () {
    tzdata.initializeTimeZones();
    final repo = CalioRepository(CalioDatabase.inMemory());
    final settings = AppSettings(repo)
      ..taskReminders = false
      ..candleReminder = 0
      ..leaveMargin = 5
      ..transitEnabled = true;
    final sched = ReminderScheduler(repo,
        today: () => const CivilDate(2026, 12, 1), settings: settings);
    repo.saveEvent(CalEvent.timed(
            calendarId: 'local-personal',
            title: 'רופא',
            location: 'תל אביב',
            start: DateTime(2026, 12, 1, 16),
            end: DateTime(2026, 12, 1, 17))
        .copyWith(travelMinutes: 40));
    final plan = sched.plan(DateTime(2026, 12, 1, 8));
    final leave = plan.where((n) => n.title.startsWith('זמן לצאת')).toList();
    expect(leave.length, 1);
    expect(leave.first.at, DateTime(2026, 12, 1, 15, 15));
    settings.transitEnabled = false;
    expect(
        sched
            .plan(DateTime(2026, 12, 1, 8))
            .where((n) => n.title.startsWith('זמן לצאת')),
        isEmpty);
  });

  test('קישורי ניווט', () {
    expect(Links.navigationUri('הרצל 1', NavApp.waze).host, 'waze.com');
    expect(
        Links.navigationUri('x', NavApp.googleMaps)
            .queryParameters['travelmode'],
        'transit');
    expect(Links.navigationUri('x', NavApp.moovit).scheme, 'moovit');
  });
}
