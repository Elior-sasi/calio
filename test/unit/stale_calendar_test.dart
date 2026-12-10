import 'package:calio/app/services.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('יומן שנעלם מהמכשיר עם עותק בסל המחזור - הסנכרון לא נופל', () {
    final s = AppServices.inMemory(today: const CivilDate(2026, 12, 10));
    final repo = s.repo;
    const cal = CalendarInfo(
      id: 'device:X',
      provider: 'device',
      displayName: 'בית',
      color: 0xff3366cc,
    );
    final e = CalEvent(
      id: 'device:e1',
      calendarId: cal.id,
      title: 'בדיקה',
      allDay: true,
      startDate: const CivilDate(2026, 12, 17),
      endDateExclusive: const CivilDate(2026, 12, 18),
      timezone: 'Asia/Jerusalem',
      updatedAt: DateTime.now().toUtc(),
    );
    const from = CivilDate(2026, 12, 1);
    const to = CivilDate(2027, 1, 1);
    repo.replaceProviderWindow('device', [cal], [e], from, to);
    repo.trashRemoteCopy(e);
    // היומן כבר לא במכשיר
    expect(() => repo.replaceProviderWindow('device', [], [], from, to),
        returnsNormally);
    final trashed = repo.trashedEvents();
    expect(trashed.where((x) => x.title == 'בדיקה'), isNotEmpty);
  });
}
