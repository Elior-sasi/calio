// צילומי כל המסכים בסימולטור אייפון אמיתי (גופני iOS והגדלת טקסט של iOS),
// עם ביקורת אוטומטית של טקסט חתוך. רץ ב-CI דרך flutter drive.
import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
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

    // לא לדרוס את הצילומים ש-takeScreenshot שומר באותו מקום
    (binding.reportData ??= <String, dynamic>{})['truncated'] = truncated;
  });
}
