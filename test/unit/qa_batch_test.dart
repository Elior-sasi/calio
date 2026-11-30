import 'package:calio/app/services.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/holidays.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/features/calendar/day_items.dart';
import 'package:calio/features/calendar/month_grid.dart';
import 'package:calio/features/settings/dedupe_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ניקוי כפילויות: רק עותק מקומי שיש לו תאום ביומן מבחוץ', () {
    final s = AppServices.inMemory(today: const CivilDate(2026, 11, 29));
    s.repo.saveCalendar(const CalendarInfo(
        id: 'device:x', provider: 'eventkit', displayName: 'אייפון', color: 1));
    DateTime t(int h) => DateTime(2026, 12, 1, h);
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-personal', title: 'רופא', start: t(9), end: t(10)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'device:x', title: 'רופא ', start: t(9), end: t(10)));
    // שעה שונה - לא כפול
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-personal', title: 'קפה', start: t(11), end: t(12)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'device:x', title: 'קפה', start: t(13), end: t(14)));
    // שני אירועים מקומיים זהים בלי עותק מבחוץ - לא נוגעים
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-personal', title: 'ים', start: t(15), end: t(16)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-work', title: 'ים', start: t(15), end: t(16)));
    final d = findLocalDuplicates(s);
    expect(d.map((x) => x.$1.title), ['רופא']);
    expect(d.single.$2.displayName, 'אייפון');
    s.repo.trashEvent(d.single.$1.id);
    expect(findLocalDuplicates(s), isEmpty);
  });

  test('זיהוי יומן חיצוני שמכפיל זמני שבת', () {
    final s = AppServices.inMemory(today: const CivilDate(2026, 11, 29));
    s.repo.saveCalendar(const CalendarInfo(
        id: 'device:bh',
        provider: 'eventkit',
        displayName: 'בין השמשות',
        color: 1));
    s.repo.saveCalendar(const CalendarInfo(
        id: 'device:w', provider: 'eventkit', displayName: 'עבודה', color: 2));
    final now = DateTime.now();
    for (var i = 1; i <= 3; i++) {
      final d = now.add(Duration(days: 7 * i));
      s.repo.saveEvent(CalEvent.timed(
          calendarId: 'device:bh',
          title: '🕯️ הדלקת נרות',
          start: d,
          end: d.add(const Duration(minutes: 10))));
      s.repo.saveEvent(CalEvent.timed(
          calendarId: 'device:w',
          title: 'ישיבה',
          start: d,
          end: d.add(const Duration(hours: 1))));
    }
    final found = findDuplicatingCalendars(s);
    expect(found.map((d) => d.calendar.displayName), ['בין השמשות']);
    expect(found.single.shabbat, 3);
  });

  test('יום הולדת: כותרת קצרה לחלון האירוע', () {
    expect(birthdayPreviewTitle('יום הולדת 27 של נהוראי גניש בלוח השנה העברי'),
        'יום הולדת עברי 27 · נהוראי\u00A0גניש');
    expect(birthdayPreviewTitle('🎂 איתי ברקה (24)'),
        'יום הולדת 24 · איתי\u00A0ברקה');
    expect(birthdayPreviewTitle('🎂 איתי ברקה - יום הולדת עברי (24)'),
        'יום הולדת עברי 24 · איתי\u00A0ברקה');
    expect(birthdayPreviewTitle('יום הולדת 18 של אופק'), 'יום הולדת 18 · אופק');
    expect(birthdayPreviewTitle('פגישה'), 'פגישה');
  });

  test('משימה שנמחקה ב-Calio לא חוזרת בסנכרון', () {
    final s = AppServices.inMemory(today: const CivilDate(2026, 11, 29));
    CalTask task(String id) =>
        CalTask(id: id, title: 'כביסה', updatedAt: DateTime.now().toUtc());
    s.repo.replaceProviderTasks('apple', [task('apple:1'), task('apple:2')]);
    s.repo.trashTask('apple:1');
    final again = s.repo
        .replaceProviderTasks('apple', [task('apple:1'), task('apple:2')]);
    expect(again, ['apple:1']);
    expect(s.repo.tasks().map((t) => t.id), ['apple:2']);
  });

  test('מזהה תזכורת שהשתנה (iCloud): משימה שנמחקה לא חוזרת', () {
    final s = AppServices.inMemory(today: const CivilDate(2026, 11, 29));
    CalTask task(String id) =>
        CalTask(id: id, title: 'כביסה', updatedAt: DateTime.now().toUtc());
    s.repo.replaceProviderTasks('apple', [task('apple:old')]);
    s.repo.trashTask('apple:old');
    s.repo.renameTaskId('apple:old', 'apple:x:ext');
    s.repo.replaceProviderTasks('apple', [task('apple:x:ext')]);
    expect(s.repo.tasks(), isEmpty);
  });

  testWidgets('אימוג׳י בתחילת שם נצמד למילה הראשונה', (tester) async {
    const st = TextStyle(fontSize: 10);
    final lines =
        wrapWordLines('🎤 טארה - סטרונג', st, 1000, TextScaler.noScaling, 3);
    expect(lines.length, 1);
    final narrow =
        wrapWordLines('🎤 טארה סטרונג', st, 40, TextScaler.noScaling, 5);
    expect(narrow.first.contains('טארה'), isTrue);
  });

  testWidgets('נחתך: אין מקף תלוי בסוף השורה האחרונה', (tester) async {
    const st = TextStyle(fontSize: 10);
    final lines = wrapWordLines(
        'שרק-חגיגות 25 שנה!-מדובב', st, 45, TextScaler.noScaling, 2);
    expect(lines.length, 2);
    expect(lines.last.replaceAll(RegExp('[\u200B\u2060]'), ''),
        isNot(endsWith('-')));
  });

  test('חנוכה תמיד "חנוכה", בלי "נר"', () {
    expect(
        chipShortLabel(
            const HolidayItem('חנוכה: נר ד׳', HolidayCategory.major)),
        isNull);
  });
}
