import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/features/calendar/day_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('מיקום ביום של אירוע רב-יומי', () {
    final e = CalEvent.allDayEvent(
        calendarId: 'c',
        title: 'חופשה',
        start: const CivilDate(2026, 12, 1),
        endExclusive: const CivilDate(2026, 12, 5));
    expect(multiDayPosition(e, const CivilDate(2026, 12, 2)), (2, 4));
    final one = CalEvent.allDayEvent(
        calendarId: 'c', title: 'x', start: const CivilDate(2026, 12, 1));
    expect(multiDayPosition(one, const CivilDate(2026, 12, 1)), isNull);
    final night = CalEvent.timed(
        calendarId: 'c',
        title: 'עד חצות',
        start: DateTime(2026, 12, 1, 20),
        end: DateTime(2026, 12, 2));
    expect(multiDayPosition(night, const CivilDate(2026, 12, 1)), isNull);
  });
}
