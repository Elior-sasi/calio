import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/features/calendar/event_editor.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/domain/task_repeat.dart';
import 'package:calio/features/calendar/checklist_section.dart'
    show readChecklist;
import 'package:calio/features/calendar/pinned_countdown.dart' show setPinned;
import 'package:calio/features/calendar/day_items.dart'
    show itemsForDay, TaskItem, toggleTaskItem, EventItem, showDayItemSheet;
import 'package:calio/widgets/floating_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:calio/features/calendar/calendar_edit_sheet.dart'
    show toggleSoloCalendar;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const today = CivilDate(2026, 11, 28);

Future<AppServices> pumpApp(
  WidgetTester tester, {
  NavBarMode mode = NavBarMode.fixed,
  double textScale = 1.0,
  Size size = const Size(390, 844),
  EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding =
      FakeViewPadding(top: padding.top * 3, bottom: padding.bottom * 3);
  tester.view.viewPadding =
      FakeViewPadding(top: padding.top * 3, bottom: padding.bottom * 3);
  addTearDown(tester.view.reset);
  final services = AppServices.inMemory(today: today);
  services.repo.setSetting('onboarded', '1');
  services.settings.update((s) {
    s.navBarMode = mode;
    s.textScale = textScale;
    // הבדיקות בודקות את הרשימה שמתחת לחודש
    s.monthZoom = 1.0;
  });
  await tester.pumpWidget(CalioApp(services: services));
  await tester.pumpAndSettle();
  return services;
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  testWidgets('שלוש לשוניות בלבד, יומן מימין והגדרות משמאל', (tester) async {
    await pumpApp(tester);
    final nav = find.byType(FloatingCapsuleNav);
    expect(nav, findsOneWidget);
    final cal =
        tester.getCenter(find.descendant(of: nav, matching: find.text('יומן')));
    final tasks = tester
        .getCenter(find.descendant(of: nav, matching: find.text('משימות')));
    final settings = tester
        .getCenter(find.descendant(of: nav, matching: find.text('הגדרות')));
    expect(cal.dx, greaterThan(tasks.dx));
    expect(tasks.dx, greaterThan(settings.dx));
    expect(tester.widget<FloatingCapsuleNav>(nav).destinations.length, 3);
  });

  testWidgets('כפתור הפלוס צף משמאל ואינו בתוך הסרגל', (tester) async {
    await pumpApp(tester);
    final fab = find.byKey(const ValueKey('fab-plus'));
    expect(fab, findsOneWidget);
    expect(tester.getCenter(fab).dx, lessThan(390 / 2));
    expect(find.descendant(of: find.byType(FloatingCapsuleNav), matching: fab),
        findsNothing);
    final fabRect = tester.getRect(fab);
    final navRect = tester.getRect(find.byType(FloatingCapsuleNav));
    expect(fabRect.overlaps(navRect), isFalse);
  });

  testWidgets('גריד חודש: ראשון מימין ושבת משמאל', (tester) async {
    await pumpApp(tester);
    final sun = tester.getCenter(find.byKey(const ValueKey('weekday-0')).first);
    final sat = tester.getCenter(find.byKey(const ValueKey('weekday-6')).first);
    expect(sun.dx, greaterThan(sat.dx));
    // 29.11.2026 הוא יום ראשון - נמצא מימין ל-28.11 (שבת) בשורה הבאה? בודקים בשורה אחת: 22-28.11
    final d22 = tester.getCenter(find.byKey(const ValueKey('day-2026-11-22')));
    final d28 = tester.getCenter(find.byKey(const ValueKey('day-2026-11-28')));
    expect(d22.dy, closeTo(d28.dy, 0.5));
    expect(d22.dx, greaterThan(d28.dx));
  });

  testWidgets('מצב מוסתר לחלוטין: אין סרגל, אין מרווח, ניווט דרך התפריט מימין',
      (tester) async {
    await pumpApp(tester, mode: NavBarMode.hidden);
    expect(find.byType(FloatingCapsuleNav), findsNothing);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.bottomNavigationBar, isNull);
    // הפלוס עדיין קיים
    expect(find.byKey(const ValueKey('fab-plus')), findsOneWidget);
    // התפריט נפתח מימין
    await tester.tap(find.byKey(const ValueKey('menu-button')).first);
    await tester.pumpAndSettle();
    final drawer = find.byType(Drawer);
    expect(drawer, findsOneWidget);
    expect(tester.getRect(drawer).right, closeTo(390, 0.5));
    await tester
        .tap(find.descendant(of: drawer, matching: find.text('משימות')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-quick-add')), findsOneWidget);
    // ומשם חזרה להגדרות דרך התפריט
    await tester
        .tap(find.byKey(const ValueKey('menu-button')).hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-settings')));
    await tester.pumpAndSettle();
    expect(find.text('חשבונות ויומנים'), findsOneWidget);
  });

  testWidgets('שטח תוכן במצב מוסתר גדול משטח התוכן במצב קבוע', (tester) async {
    await pumpApp(tester, mode: NavBarMode.fixed);
    final fixedPad =
        MediaQuery.of(tester.element(find.byKey(const ValueKey('month-pager'))))
            .padding
            .bottom;
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, mode: NavBarMode.hidden);
    final hiddenPad =
        MediaQuery.of(tester.element(find.byKey(const ValueKey('month-pager'))))
            .padding
            .bottom;
    expect(hiddenPad, closeTo(34, 0.5)); // רק ה-safe area של המערכת
    expect(fixedPad, greaterThan(hiddenPad + 40));
  });

  testWidgets('מצב קומפקטי: סמלים בלבד עם שמות נגישים', (tester) async {
    await pumpApp(tester, mode: NavBarMode.compact);
    final nav = find.byType(FloatingCapsuleNav);
    expect(find.descendant(of: nav, matching: find.text('יומן')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^יומן, לשונית 1 מתוך 3')),
        findsOneWidget);
  });

  testWidgets('יצירת אירוע מהפלוס ותצוגתו בחודש ובסדר היום', (tester) async {
    final s = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('fab-plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('arc-event')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('event-title')), 'ארוחת שישי');
    await tester.tap(find.byKey(const ValueKey('save-event')));
    await tester.pumpAndSettle();
    expect(s.repo.eventsInRange(today, today.addDays(1)).single.title,
        'ארוחת שישי');
    expect(find.byType(EventEditorPage), findsNothing, reason: 'העורך נסגר');
    expect(find.text('ארוחת שישי', skipOffstage: false), findsWidgets,
        reason: 'קיים בעץ');
    expect(find.text('ארוחת שישי'), findsWidgets, reason: 'גלוי');
  });

  testWidgets('לחיצה על יום בוחרת אותו בלי לצאת מהחודש', (tester) async {
    final s = await pumpApp(tester);
    s.repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'local-personal',
        title: 'טיול',
        start: const CivilDate(2026, 11, 12)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-2026-11-12')));
    await tester.pumpAndSettle();
    expect(s.calendar.selected, const CivilDate(2026, 11, 12));
    expect(find.byKey(const ValueKey('month-pager')), findsOneWidget);
    expect(
        find.textContaining(
            HebrewDate.fromCivil(const CivilDate(2026, 11, 12))
                .format(withYear: false),
            findRichText: true),
        findsWidgets);
  });

  testWidgets('הגדלת טקסט פי 2 ומסך קטן - ללא שגיאות פריסה', (tester) async {
    await pumpApp(tester,
        textScale: 2.0,
        size: const Size(320, 568),
        padding: const EdgeInsets.only(top: 20));
    for (final m in NavBarMode.values) {
      CalioScopeTestHelper.services(tester)
          .settings
          .update((s) => s.navBarMode = m);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('כל התצוגות נבנות בלי שגיאה', (tester) async {
    final s = await pumpApp(tester);
    for (final v in CalendarViewKind.values) {
      s.calendar.setView(v);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: v.name);
    }
  });

  testWidgets('נגישות: יעדי לחיצה ותוויות', (tester) async {
    await pumpApp(tester);
    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('נגישות בהגדרות ובמשימות', (tester) async {
    await pumpApp(tester);
    final handle = tester.ensureSemantics();
    await tester.tap(find.descendant(
        of: find.byType(FloatingCapsuleNav), matching: find.text('הגדרות')));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.descendant(
        of: find.byType(FloatingCapsuleNav), matching: find.text('משימות')));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('חיפוש בהגדרות מסנן לפי טקסט', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.descendant(
        of: find.byType(FloatingCapsuleNav), matching: find.text('הגדרות')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('settings-search-field')), 'ניגודיות');
    await tester.pumpAndSettle();
    expect(find.text('ניגודיות גבוהה'), findsOneWidget);
    expect(find.text('ערכת נושא'), findsNothing);
    expect(find.text('נגישות'), findsOneWidget); // כותרת הקטע
  });

  testWidgets('כותרת החודש לא נחתכת בטקסט גדול', (tester) async {
    await pumpApp(tester, textScale: 1.6, size: const Size(375, 812));
    // לועזי בשורה אחת ומתחתיו העברי - בלי הקטנה ובלי "..."
    final t = tester.widget<RichText>(
        find.textContaining('נובמבר', findRichText: true).first);
    expect(t.overflow, isNot(TextOverflow.ellipsis));
    expect(t.maxLines, 1);
    expect(find.textContaining('חשוון', findRichText: true), findsWidgets);
  });

  testWidgets('מסך פתיחה בהפעלה ראשונה, ואחרי "המשך" - היומן', (tester) async {
    final services = AppServices.inMemory(today: today);
    await tester.pumpWidget(CalioApp(services: services));
    await tester.pumpAndSettle();
    expect(find.text('יומן עברי, ברור לכל עין'), findsOneWidget);
    expect(find.byType(FloatingCapsuleNav), findsNothing);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('welcome-skip')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('welcome-skip')));
    await tester.pumpAndSettle();
    // ברירת מחדל: בלי סרגל תחתון, ניווט בתפריט הצד
    expect(find.byKey(const ValueKey('month-pager')), findsOneWidget);
    expect(find.byType(FloatingCapsuleNav), findsNothing);
    expect(services.repo.setting('onboarded'), '1');
  });

  testWidgets('פרשת השבוע מוצגת בשבת', (tester) async {
    final s = await pumpApp(tester);
    s.calendar.select(const CivilDate(2026, 12, 5));
    await tester.pumpAndSettle();
    expect(find.text('פרשת וישב'), findsWidgets);
  });

  testWidgets('בהגדרות יש חיבור ליומני המכשיר', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.descendant(
        of: find.byType(FloatingCapsuleNav), matching: find.text('הגדרות')));
    await tester.pumpAndSettle();
    expect(find.text('חשבונות ויומנים'), findsOneWidget);
    await tester.tap(find.text('חשבונות ויומנים'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('device-calendar-tile')), findsOneWidget);
    expect(find.byKey(const ValueKey('device-connect')), findsOneWidget);
  });

  testWidgets('ציר שעות: אירוע עם שעה, אירועים חופפים, ואירוע יום שלם למעלה',
      (tester) async {
    final s = await pumpApp(tester);
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-personal',
        title: 'פגישה א',
        start: DateTime(2026, 11, 28, 9),
        end: DateTime(2026, 11, 28, 10)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-work',
        title: 'פגישה ב',
        start: DateTime(2026, 11, 28, 9, 30),
        end: DateTime(2026, 11, 28, 11)));
    s.repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'local-personal', title: 'חופש', start: today));
    s.calendar.setView(CalendarViewKind.day);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('timeline-scroll')), findsOneWidget);
    expect(find.text('חופש'), findsOneWidget);
    final a = find.textContaining('פגישה א');
    final b = find.textContaining('פגישה ב');
    expect(a, findsOneWidget);
    expect(b, findsOneWidget);
    // חופפים - זה לצד זה, לא אחד על השני
    expect((tester.getCenter(a).dx - tester.getCenter(b).dx).abs(),
        greaterThan(30));
    s.calendar.setView(CalendarViewKind.week);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('חלון אירוע: דחייה למחר, רשימת תיוג והצמדה לראש הלוח',
      (tester) async {
    final s = await pumpApp(tester);
    final ev = CalEvent.timed(
        calendarId: 'local-personal',
        title: 'ארוחה',
        start: DateTime(2026, 11, 28, 15),
        end: DateTime(2026, 11, 28, 16));
    s.repo.saveEvent(ev);
    await tester.pumpAndSettle();
    Future<void> open(CalEvent e) async {
      showDayItemSheet(tester.element(find.byType(Scaffold).first),
          EventItem(e, s.repo.calendar(e.calendarId)));
      await tester.pumpAndSettle();
    }

    // רשימת תיוג
    await open(ev);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('checklist-open')), 150,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byKey(const ValueKey('checklist-open')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('checklist-field')), 'עוגה');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(readChecklist(s.repo, ev).map((x) => x.$1), ['עוגה']);
    // דחייה למחר
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('postpone-day')), -150,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byKey(const ValueKey('postpone-day')));
    await tester.pumpAndSettle();
    final moved = s.repo.event(ev.id)!;
    expect(moved.startUtc!.toLocal(), DateTime(2026, 11, 29, 15));
    // הצמדה: פס "מחר" מתחת לכותרת
    setPinned(s.repo, moved, true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pinned-banner')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('גרירת אירוע בציר השעות מזיזה אותו', (tester) async {
    final s = await pumpApp(tester);
    final ev = CalEvent.timed(
        calendarId: 'local-personal',
        title: 'לגרור',
        start: DateTime(2026, 11, 28, 9),
        end: DateTime(2026, 11, 28, 10));
    s.repo.saveEvent(ev);
    s.calendar.setView(CalendarViewKind.day);
    await tester.pumpAndSettle();
    final block = find.textContaining('לגרור');
    await tester.ensureVisible(block);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(tester.getCenter(block));
    await tester.pump(const Duration(milliseconds: 700));
    // שעה אחת למטה בגובה שעה של הציר
    final hourH = tester.getTopLeft(find.text('11:00')).dy -
        tester.getTopLeft(find.text('10:00')).dy;
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, hourH / 10));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final moved = s.repo.event(ev.id)!;
    expect(moved.startUtc!.toLocal(), DateTime(2026, 11, 28, 10));
    // הבחירה (ידית שינוי משך) נעלמת מעצמה
    await tester.pump(const Duration(seconds: 7));
    expect(moved.endUtc!.toLocal(), DateTime(2026, 11, 28, 11));
  });

  testWidgets('אירוע חוזר נוצר מהעורך', (tester) async {
    final s = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('fab-plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('arc-event')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('event-title')), 'חוג');
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('more-options')), 200,
        scrollable: find
            .ancestor(
                of: find.byKey(const ValueKey('event-title')),
                matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.byKey(const ValueKey('more-options')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('repeat-row')), 200,
        scrollable: find
            .ancestor(
                of: find.byKey(const ValueKey('event-title')),
                matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.byKey(const ValueKey('repeat-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('repeat-weekly')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('סיום').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('סיום').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-event')));
    await tester.pumpAndSettle();
    final occ = s.repo.eventsInRange(today, today.addDays(28));
    expect(occ.length, 4);
    expect(occ.every((o) => o.title == 'חוג'), isTrue);
  });

  testWidgets('לחיצה לא משנה גודל: יום בחודש, לשונית, צ׳יפ', (tester) async {
    await pumpApp(tester);
    final dayNum = find.descendant(
        of: find.byKey(const ValueKey('day-2026-11-12')),
        matching: find.textContaining('12', findRichText: true));
    final before = tester.getRect(dayNum.first);
    await tester.tap(find.byKey(const ValueKey('day-2026-11-12')));
    await tester.pumpAndSettle();
    expect(tester.getRect(dayNum.first), before);

    final navLabel = find.descendant(
        of: find.byType(FloatingCapsuleNav), matching: find.text('משימות'));
    final navBefore = tester.getSize(navLabel);
    await tester.tap(navLabel);
    await tester.pumpAndSettle();
    expect(tester.getSize(navLabel), navBefore);

    await tester.tap(find.descendant(
        of: find.byType(FloatingCapsuleNav), matching: find.text('הגדרות')));
    await tester.pumpAndSettle();
    // ההגדרות מחולקות לדפים - "מראה ותצוגה"
    await tester.tap(find.text('מראה ותצוגה'));
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(ChoiceChip, 'כהה');
    final chipBefore = tester.getSize(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.widgetWithText(ChoiceChip, 'כהה')), chipBefore);
  });

  testWidgets('הפלוס ביומן נפתח לקשת: אירוע או משימה ליום הנבחר',
      (tester) async {
    final s = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('fab-plus')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('arc-event')), findsOneWidget);
    expect(find.byKey(const ValueKey('arc-task')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('arc-task')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('new-task-field')), 'לקנות חלב');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(s.repo.tasks().any((t) => t.title == 'לקנות חלב'), isTrue);
  });

  testWidgets('שורת משימה: משפט עם חזרה, נשארת פתוחה, ו"בוצע" יוצר את הבאה',
      (tester) async {
    final s = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('fab-plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('arc-task')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('new-task-field')),
        'להוציא זבל כל יום שני ב-20');
    await tester.pump();
    expect(find.text('20:00'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('new-task-save')));
    await tester.pumpAndSettle();
    final t = s.repo.tasks().firstWhere((t) => t.title == 'להוציא זבל');
    expect(t.dueDate!.weekday, 1);
    expect(s.repo.taskRepeat(t.id)?.rule.byDays, {1});
    expect(s.repo.setting('taskalert:${t.id}'), '20:00');
    // השורה נשארת פתוחה וריקה למשימה הבאה
    final field =
        tester.widget<TextField>(find.byKey(const ValueKey('new-task-field')));
    expect(field.controller!.text, isEmpty);
    expect(find.textContaining('נוספה: להוציא זבל'), findsOneWidget);
    // בוצע -> נוצרת המשימה של השבוע הבא, עם החזרה והשעה
    await s.tasks.setDone(t, true);
    final open = s.repo
        .tasks(includeCompleted: false)
        .where((x) => x.title == 'להוציא זבל')
        .toList();
    expect(open.length, 1);
    expect(open.first.dueDate, t.dueDate!.addDays(7));
    expect(s.repo.taskRepeat(open.first.id), isNotNull);
    expect(s.repo.setting('taskalert:${open.first.id}'), '20:00');
    // ביטול "בוצע" -> הבאה נמחקת
    await s.tasks
        .setDone(s.repo.tasks().firstWhere((x) => x.id == t.id), false);
    expect(s.repo.tasks().where((x) => x.title == 'להוציא זבל').length, 1);
  });

  testWidgets('משימה חוזרת: מועדים עתידיים ביומן, וסימון מראש', (tester) async {
    final s = await pumpApp(tester);
    final today = s.calendar.today;
    final t = CalTask.create('חשבון חשמל', due: today);
    final id = await s.tasks.create(t);
    s.repo.setTaskRepeat(id, TaskRepeat(Recurrence(RepeatFreq.weekly)));
    final next = today.addDays(7);
    List<TaskItem> on(CivilDate d) =>
        itemsForDay(s, d).whereType<TaskItem>().toList();
    expect(on(today).single.upcoming, isNull);
    expect(on(next).single.upcoming, next);
    expect(on(today.addDays(3)), isEmpty);
    // סימון מראש של המועד הבא
    await toggleTaskItem(s, on(next).single);
    expect(on(next).single.upcoming, isNull);
    expect(on(next).single.task.done, isTrue);
    expect(on(today.addDays(14)).single.upcoming, today.addDays(14));
    // ביצוע המשימה הפתוחה: הבאה מדלגת על המועד ששולם מראש
    await s.tasks.setDone(s.repo.tasks().firstWhere((x) => x.id == id), true);
    final open = s.repo
        .tasks(includeCompleted: false)
        .where((x) => x.title == 'חשבון חשמל')
        .single;
    expect(open.dueDate, today.addDays(14));
    // ביטול הסימון מראש: המועד חוזר להיות עתידי (המשימה הפתוחה כבר אחריו)
    final ahead = on(next).single;
    await toggleTaskItem(s, ahead);
    expect(on(next), isEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('חיפוש "פורים" מוצא את החג מהלוח העברי', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('חיפוש').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'פורים');
    await tester.pumpAndSettle();
    expect(find.text('לא נמצאו תוצאות'), findsNothing);
    expect(find.text('פורים'), findsWidgets);
    // הקשה על החג פותחת את החלון שלו (כמו יום הולדת), לא רק קפיצה ליום
    await tester.tap(find
        .descendant(of: find.byType(ListView), matching: find.text('פורים'))
        .first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('עריכת יומן מהתפריט: שם, מדבקה, ברירת מחדל, ו"רק היומן הזה"',
      (tester) async {
    final s = await pumpApp(tester);
    final cal = s.repo.calendar('local-personal')!;
    await tester.tap(find.byKey(const ValueKey('menu-button')).first);
    await tester.pumpAndSettle();
    final edit = find.byKey(ValueKey('cal-edit-${cal.id}'));
    await tester.scrollUntilVisible(edit, 120,
        scrollable: find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('cal-name')), 'חוגים');
    await tester.tap(find.byKey(const ValueKey('cal-default')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('cal-save')));
    await tester.tap(find.byKey(const ValueKey('cal-save')));
    await tester.pumpAndSettle();
    expect(s.repo.calendar(cal.id)!.displayName, 'חוגים');
    expect(s.settings.defaultCalendarId, cal.id);
    // מדבקת יומן חלה על אירוע בלי מדבקה
    s.repo.setCalendarSticker(cal.id, '⚽');
    final e = CalEvent.allDayEvent(
        calendarId: cal.id,
        title: 'אימון',
        start: const CivilDate(2026, 12, 3));
    expect(s.repo.stickerFor(e), '⚽');
    // רק היומן הזה ובחזרה
    final before = {for (final c in s.repo.calendars()) c.id: c.visible};
    toggleSoloCalendar(s, cal.id);
    await tester.pumpAndSettle();
    for (final c in s.repo.calendars()) {
      if (c.provider == 'hebcal' || c.provider == 'birthdays') continue;
      expect(c.visible, c.id == cal.id, reason: c.id);
    }
    toggleSoloCalendar(s, cal.id);
    await tester.pumpAndSettle();
    for (final c in s.repo.calendars()) {
      expect(c.visible, before[c.id], reason: c.id);
    }
  });
}

class CalioScopeTestHelper {
  static AppServices services(WidgetTester tester) =>
      CalioScope.of(tester.element(find.byType(Scaffold).first));
}
