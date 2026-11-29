// צילומי כל המסכים בסימולטור אייפון אמיתי (גופני iOS והגדלת טקסט של iOS),
// עם ביקורת אוטומטית של טקסט חתוך. רץ ב-CI דרך flutter drive.
import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/color_rules.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/features/calendar/availability_page.dart';
import 'package:calio/features/calendar/categories_ui.dart';
import 'package:calio/features/calendar/event_editor.dart';
import 'package:calio/features/calendar/extract_page.dart';
import 'package:calio/features/calendar/move_events_page.dart';
import 'package:calio/features/calendar/print_month.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const today = CivilDate(2026, 11, 28);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final truncated = <String>[];

  Future<void> shot(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    await binding.takeScreenshot(name);
    for (final r in t.allRenderObjects.whereType<RenderParagraph>()) {
      if (!r.hasSize || r.size.width < 1) continue;
      // רק מה שעל המסך (לא מסכים שמתחת)
      final box = r.localToGlobal(Offset.zero);
      if (box.dy < 0 || box.dy > 2000) continue;
      final text = r.text.toPlainText().replaceAll('\n', ' ').trim();
      if (text.isEmpty) continue;
      final wide = !r.softWrap &&
          r.getMaxIntrinsicWidth(double.infinity) > r.size.width + 1;
      if (r.didExceedMaxLines || wide) truncated.add('$name\t$text');
    }
  }

  testWidgets('כל המסכים', (t) async {
    tzdata.initializeTimeZones();
    final s = AppServices.inMemory(today: today);
    s.repo.setSetting('onboarded', '1');
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-personal',
        title: 'פגישה עם דנה',
        start: DateTime(2026, 11, 28, 10),
        end: DateTime(2026, 11, 28, 11)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-work',
        title: 'תרגום פרק 5',
        start: DateTime(2026, 11, 28, 10, 30),
        end: DateTime(2026, 11, 28, 13)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-work',
        title: 'National Day long English title',
        start: DateTime(2026, 11, 27, 9),
        end: DateTime(2026, 11, 27, 10)));
    s.repo.saveEvent(CalEvent.allDayEvent(
            calendarId: 'local-personal',
            title: 'יום הולדת לאסף',
            start: const CivilDate(2026, 11, 17))
        .copyWith(
            sticker: '🎂',
            rrule: const Recurrence(RepeatFreq.hebrewYearly).encode(),
            countdown: true));
    s.repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'local-personal',
        title: 'יער פרא - הקרנה',
        start: const CivilDate(2026, 11, 26)));
    s.repo.saveTask(CalTask.create('לקנות חלה', due: today));
    // תכונות חדשות: קטגוריות, לא ודאי, פרטי, משתתפים, צביעה לפי תנאים
    s.repo.saveCategory(
        const EventCategory(id: 'c-work', name: 'עבודה', color: 0xFF419CF5));
    s.repo.saveCategory(
        const EventCategory(id: 'c-fam', name: 'משפחה', color: 0xFFE57373));
    s.repo.saveEvent(CalEvent.timed(
            calendarId: 'local-personal',
            title: 'פגישה עם רוי',
            start: DateTime(2026, 11, 28, 14),
            end: DateTime(2026, 11, 28, 16))
        .copyWith(
            tentative: true,
            categories: ['c-work', 'c-fam'],
            attendees: const [
              Attendee('roy@example.com', name: 'רוי', status: 'accepted'),
              Attendee('dana@example.com', name: 'דנה'),
            ]));
    s.repo.saveEvent(CalEvent.timed(
            calendarId: 'local-personal',
            title: 'תור לרופא',
            start: DateTime(2026, 11, 28, 17),
            end: DateTime(2026, 11, 28, 18))
        .copyWith(isPrivate: true));
    s.repo.saveEvent(CalEvent.timed(
            calendarId: 'local-work',
            title: 'חוג יוגה',
            start: DateTime(2026, 11, 24, 19),
            end: DateTime(2026, 11, 24, 20))
        .copyWith(
            rrule: const Recurrence(RepeatFreq.weekly, byDays: {0, 2})
                .encode()));
    s.settings.update((x) => x.colorRules = const [
          ColorRule(ColorRuleField.title, 'יוגה', 0xFF81C784)
        ]);
    await t.pumpWidget(CalioApp(services: s));
    await t.pumpAndSettle();

    for (final v in CalendarViewKind.values) {
      s.calendar.setView(v);
      await shot(t, 'view_${v.name}');
    }
    s.calendar.setView(CalendarViewKind.month);
    await t.pumpAndSettle();

    // עורך אירוע קיים, עמוד אחר עמוד
    s.calendar.setView(CalendarViewKind.agenda);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('פגישה עם דנה').first);
    await shot(t, 'preview');
    await t.tap(find.byKey(const ValueKey('preview-edit')));
    await shot(t, 'editor_1');
    for (var i = 2; i <= 5; i++) {
      await t.drag(find.byType(ListView).last, const Offset(0, -500));
      await shot(t, 'editor_$i');
    }
    await t.tap(find.byTooltip('סגירה'));
    await t.pumpAndSettle();

    // תפריט צד
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await shot(t, 'drawer_1');
    for (var i = 2; i <= 4; i++) {
      await t.drag(
          find
              .descendant(
                  of: find.byType(Drawer), matching: find.byType(Scrollable))
              .first,
          const Offset(0, -500));
      await shot(t, 'drawer_$i');
    }
    // הגדרות
    await t.drag(
        find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first,
        const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('menu-settings')));
    await shot(t, 'settings_1');
    for (var i = 2; i <= 10; i++) {
      await t.drag(find.byType(ListView).last, const Offset(0, -550));
      await shot(t, 'settings_$i');
    }
    // משימות
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byType(Drawer), matching: find.text('משימות')));
    await shot(t, 'tasks');
    // חזרה ליומן: חיפוש ובורר חודש
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byType(Drawer), matching: find.text('חודש')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('month-title')));
    await shot(t, 'month_picker');
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('חיפוש').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'פג');
    await shot(t, 'search');

    // מסכים חדשים
    Future<void> page(String name, Widget w, {int scrolls = 0}) async {
      t.state<NavigatorState>(find.byType(Navigator).first)
          .push(MaterialPageRoute<void>(builder: (_) => w));
      await t.pump(const Duration(milliseconds: 600));
      await shot(t, name);
      for (var i = 2; i <= scrolls + 1; i++) {
        await t.drag(find.byType(ListView).last, const Offset(0, -500));
        await shot(t, '${name}_$i');
      }
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
    }

    await page(
        'new_extract',
        const ExtractPage(
            initialText:
                '[28/11/2026, 21:03] דנה: יום הולדת לנועה 5.12 ב-17:00\n'
                'מקום: הגן של סבתא, רעננה\n'
                '[28/11/2026, 21:04] דנה: ולא לשכוח להביא עוגה'));
    await page('new_availability', const AvailabilityPage());
    await page('new_categories', const CategoriesPage());
    await page('new_color_rules', const ColorRulesPage());
    await page('new_move_events', const MoveEventsPage());
    await page('new_print', const PrintPage(initial: today), scrolls: 2);
    await page('new_editor_collapsed', const EventEditorPage());
    final roy = s.repo
        .eventsInRange(today, today.addDays(1))
        .firstWhere((e) => e.title == 'פגישה עם רוי');
    await page('new_editor_roy', EventEditorPage(existing: roy), scrolls: 4);
    final yoga = s.repo
        .eventsInRange(today, today.addDays(7))
        .firstWhere((e) => e.title == 'חוג יוגה');
    await page('new_editor_repeat', EventEditorPage(existing: yoga),
        scrolls: 2);
    // סגירת החיפוש שנשאר פתוח
    while (t.state<NavigatorState>(find.byType(Navigator).first).canPop()) {
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
    }
    s.calendar.select(today);
    s.calendar.setView(CalendarViewKind.day);
    await shot(t, 'new_day_view');
    s.calendar.setView(CalendarViewKind.agenda);
    await shot(t, 'new_agenda');
    // גיליון החזרה (שורה קומפקטית כמו בסמסונג)
    t.state<NavigatorState>(find.byType(Navigator).first).push(
        MaterialPageRoute<void>(
            builder: (_) => EventEditorPage(existing: yoga)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const ValueKey('repeat-row')), 300,
        scrollable: find.byType(Scrollable).last);
    await t.tap(find.byKey(const ValueKey('repeat-row')));
    await t.pumpAndSettle();
    await shot(t, 'new_repeat_sheet');
    await t.tap(find.text('סיום').last);
    await t.pumpAndSettle();
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();

    // לא לדרוס את הצילומים ש-takeScreenshot שומר באותו מקום
    (binding.reportData ??= <String, dynamic>{})['truncated'] = truncated;
  });
}
