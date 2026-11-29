import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/ics_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ייבוא הזמנה מהמייל', () {
    const ics =
        'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20261201T080000Z\r\n'
        'DTEND:20261201T090000Z\r\nSUMMARY:פגישה עם\r\n  רון\r\nLOCATION:תל אביב\\, דיזנגוף\r\n'
        'END:VEVENT\r\nBEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20261205\r\nSUMMARY:חופש\r\nEND:VEVENT\r\nEND:VCALENDAR';
    final ev = IcsImport.parse(ics, calendarId: 'local-personal');
    expect(ev.length, 2);
    expect(ev[0].title, 'פגישה עם רון');
    expect(ev[0].location, 'תל אביב, דיזנגוף');
    expect(ev[0].startUtc, DateTime.utc(2026, 12, 1, 8));
    expect(ev[1].allDay, isTrue);
    expect(ev[1].startDate, const CivilDate(2026, 12, 5));
  });
}
