import 'package:calio/domain/models.dart';
import 'package:calio/integrations/live_activity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('האירוע הבא למסך הנעילה', () {
    final now = DateTime(2026, 12, 1, 10);
    CalEvent ev(String t, int h, int dur) => CalEvent.timed(
        calendarId: 'x',
        title: t,
        start: DateTime(2026, 12, 1, h),
        end: DateTime(2026, 12, 1, h).add(Duration(minutes: dur)));
    expect(
        LiveActivityService.nextEvent(
                [ev('מאוחר', 15, 60), ev('קרוב', 12, 30)], now)!
            .title,
        'קרוב');
    expect(LiveActivityService.nextEvent([ev('עכשיו', 9, 120)], now)!.title,
        'עכשיו');
    expect(LiveActivityService.nextEvent([ev('רחוק', 14, 60)], now), isNull);
  });
}
