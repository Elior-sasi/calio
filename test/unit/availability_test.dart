import 'package:calio/domain/availability.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('חלונות פנויים', () {
    final e = CalEvent.timed(
        calendarId: 'x',
        title: 'פגישה',
        start: DateTime(2026, 12, 1, 11),
        end: DateTime(2026, 12, 1, 12, 30));
    final s =
        Availability.freeSlots([e], const CivilDate(2026, 12, 1), days: 1);
    expect(s.length, 2);
    expect(s[0].start, DateTime(2026, 12, 1, 9));
    expect(s[0].end, DateTime(2026, 12, 1, 11));
    expect(s[1].start, DateTime(2026, 12, 1, 12, 30));
    expect(s[1].end, DateTime(2026, 12, 1, 18));
  });
}
