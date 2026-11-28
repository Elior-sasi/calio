import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late CalioDatabase db;
  late CalioRepository repo;

  setUp(() {
    db = CalioDatabase.inMemory();
    repo = CalioRepository(db);
  });
  tearDown(() => db.close());

  test('מיגרציה ראשונית יוצרת יומני ברירת מחדל וגרסת סכמה', () {
    expect(db.userVersion, CalioDatabase.schemaVersion);
    expect(repo.calendars().map((c) => c.id),
        containsAll(['local-personal', 'local-work', 'hebcal']));
    expect(repo.calendar('hebcal')!.writable, isFalse);
    // מיגרציה חוזרת אינה הרסנית
    db.migrate();
    expect(repo.calendars().length, 3);
  });

  test('אירוע עם שעה: שמירה, טווח, עדכון ורביזיה', () {
    final e = CalEvent.timed(
      calendarId: 'local-personal',
      title: 'פגישה',
      start: DateTime(2026, 12, 1, 10),
      end: DateTime(2026, 12, 1, 11),
    );
    repo.saveEvent(e);
    expect(
        repo
            .eventsInRange(
                const CivilDate(2026, 12, 1), const CivilDate(2026, 12, 2))
            .single
            .title,
        'פגישה');
    expect(
        repo.eventsInRange(
            const CivilDate(2026, 12, 2), const CivilDate(2026, 12, 3)),
        isEmpty);
    final updated = e.copyWith(title: 'פגישה חשובה');
    repo.saveEvent(updated);
    final got = repo.event(e.id)!;
    expect(got.title, 'פגישה חשובה');
    expect(got.revision, 2);
  });

  test('אירוע יום שלם נשמר כתאריך אזרחי, endDate בלעדי', () {
    final e = CalEvent.allDayEvent(
      calendarId: 'local-work',
      title: 'כנס',
      start: const CivilDate(2027, 3, 26),
      endExclusive: const CivilDate(2027, 3, 28),
    );
    repo.saveEvent(e);
    final got = repo.event(e.id)!;
    expect(got.startDate, const CivilDate(2027, 3, 26));
    expect(got.startUtc, isNull);
    expect(got.occursOn(const CivilDate(2027, 3, 27)), isTrue);
    expect(got.occursOn(const CivilDate(2027, 3, 28)), isFalse);
    expect(
        repo
            .eventsInRange(
                const CivilDate(2027, 3, 27), const CivilDate(2027, 3, 28))
            .length,
        1);
    expect(
        repo.eventsInRange(
            const CivilDate(2027, 3, 28), const CivilDate(2027, 3, 29)),
        isEmpty);
  });

  test('ולידציה: כותרת ריקה וטווח הפוך נדחים', () {
    expect(
      () => repo.saveEvent(CalEvent.timed(
          calendarId: 'local-personal',
          title: '  ',
          start: DateTime(2026, 1, 1, 10),
          end: DateTime(2026, 1, 1, 11))),
      throwsArgumentError,
    );
    expect(
      () => repo.saveEvent(CalEvent.timed(
          calendarId: 'local-personal',
          title: 'x',
          start: DateTime(2026, 1, 1, 11),
          end: DateTime(2026, 1, 1, 10))),
      throwsArgumentError,
    );
  });

  test('סל מחזור: מחיקה, שחזור וניקוי אחרי 30 יום', () {
    final e = CalEvent.allDayEvent(
        calendarId: 'local-personal',
        title: 'א',
        start: const CivilDate(2026, 12, 1));
    repo.saveEvent(e);
    repo.trashEvent(e.id);
    expect(
        repo.eventsInRange(
            const CivilDate(2026, 12, 1), const CivilDate(2026, 12, 2)),
        isEmpty);
    expect(repo.trashedEvents().single.id, e.id);
    repo.restoreEvent(e.id);
    expect(repo.trashedEvents(), isEmpty);
    repo.trashEvent(e.id);
    expect(
        repo.purgeTrash(now: DateTime.now().add(const Duration(days: 10))), 0);
    expect(
        repo.purgeTrash(now: DateTime.now().add(const Duration(days: 31))), 1);
    expect(repo.event(e.id), isNull);
  });

  test('יומן מוסתר אינו מופיע בטווח, נתוניו נשמרים', () {
    final e = CalEvent.allDayEvent(
        calendarId: 'local-work',
        title: 'ב',
        start: const CivilDate(2026, 12, 1));
    repo.saveEvent(e);
    repo.saveCalendar(repo.calendar('local-work')!.copyWith(visible: false));
    expect(
        repo.eventsInRange(
            const CivilDate(2026, 12, 1), const CivilDate(2026, 12, 2)),
        isEmpty);
    expect(
        repo
            .eventsInRange(
                const CivilDate(2026, 12, 1), const CivilDate(2026, 12, 2),
                includeHidden: true)
            .length,
        1);
  });

  test('חיפוש בכל היומנים, כולל תווים מיוחדים', () {
    repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'local-personal',
        title: 'יום הולדת לאסף',
        start: const CivilDate(2026, 12, 3),
        location: 'בית'));
    repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'local-work',
        title: '100% דיון',
        start: const CivilDate(2026, 12, 4)));
    expect(repo.searchEvents('הולדת').length, 1);
    expect(repo.searchEvents('בית').length, 1);
    expect(repo.searchEvents('100%').length, 1);
    expect(repo.searchEvents('_'), isEmpty);
  });

  test('משימות: השלמה, דחייה למחר, העברת משימות באיחור', () {
    const today = CivilDate(2026, 11, 28);
    final t = CalTask.create('לקנות חלה', due: today);
    repo.saveTask(t);
    repo.setTaskDone(repo.tasks().single, true);
    expect(repo.tasks().single.done, isTrue);
    expect(repo.tasks(includeCompleted: false), isEmpty);
    repo.setTaskDone(repo.tasks().single, false);
    repo.postponeTask(repo.tasks().single, today);
    expect(repo.tasks().single.dueDate, const CivilDate(2026, 11, 29));

    repo.saveTask(CalTask.create('ישנה', due: const CivilDate(2026, 11, 20)));
    final done =
        CalTask.create('ישנה שהושלמה', due: const CivilDate(2026, 11, 20));
    repo.saveTask(done.copyWith(completedAt: DateTime.now().toUtc()));
    expect(repo.rollOverOverdueTasks(today), 1);
    expect(repo.tasksDueOn(today).single.title, 'ישנה');
  });

  test('יומן שינויים נרשם', () {
    final before = repo.changeLogCount();
    repo.saveTask(CalTask.create('x'));
    expect(repo.changeLogCount(), before + 1);
  });

  test('הגדרות נשמרות', () {
    repo.setSetting('k', 'v1');
    repo.setSetting('k', 'v2');
    expect(repo.setting('k'), 'v2');
  });
}
