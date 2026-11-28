// צילומי מסך לבדיקה חזותית (לא חלק מהבדיקות הרגילות).
// רץ ב-CI: flutter test --update-goldens test/screenshots ; התמונות עולות כ-artifact.
import 'dart:convert';
import 'dart:io';

import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const today = CivilDate(2026, 11, 28);

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await loader.load();
}

Future<AppServices> _app(WidgetTester tester, {ThemeChoice theme = ThemeChoice.dark, double scale = 1.0,
    NavBarMode nav = NavBarMode.fixed}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final s = AppServices.inMemory(today: today);
  s.repo.setSetting('onboarded', '1');
  s.settings.update((x) {
    x.theme = theme;
    x.textScale = scale;
    x.navBarMode = nav;
  });
  s.repo.saveEvent(CalEvent.timed(
      calendarId: 'local-personal', title: 'פגישה עם דנה', start: DateTime(2026, 11, 28, 10), end: DateTime(2026, 11, 28, 11)));
  s.repo.saveEvent(CalEvent.timed(
      calendarId: 'local-work', title: 'תרגום פרק 5', start: DateTime(2026, 11, 28, 10, 30), end: DateTime(2026, 11, 28, 13)));
  s.repo.saveEvent(CalEvent.allDayEvent(calendarId: 'local-personal', title: 'יום הולדת לאסף', start: const CivilDate(2026, 11, 17))
      .copyWith(sticker: '🎂', rrule: const Recurrence(RepeatFreq.hebrewYearly).encode(), countdown: true));
  s.repo.saveEvent(CalEvent.timed(
      calendarId: 'local-work', title: 'חוג', start: DateTime(2026, 11, 3, 17), end: DateTime(2026, 11, 3, 18))
      .copyWith(rrule: const Recurrence(RepeatFreq.weekly).encode()));
  s.repo.saveTask(CalTask.create('לקנות חלה', due: today));
  await tester.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: CalioApp(services: s)));
  await tester.pumpAndSettle();
  return s;
}

Future<void> _shot(WidgetTester tester, String name) async {
  await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('out/$name.png'));
}

void main() {
  setUpAll(() async {
    tzdata.initializeTimeZones();
    // DejaVu Sans מכיל עברית ולטינית - במקום גופן הבדיקה (ריבועים)
    await _loadFont('Roboto', ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf']);
    await _loadFont('Outfit', ['assets/fonts/Outfit-SemiBold.ttf']);
    // גופני סמלים (Lucide, Material) מתוך FontManifest
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
    for (final f in manifest.cast<Map<String, dynamic>>()) {
      final family = f['family'] as String;
      if (family == 'Outfit' || family == 'Roboto') continue;
      final loader = FontLoader(family);
      for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(a['asset'] as String));
      }
      await loader.load();
    }
  });

  testWidgets('01 חודש כהה', (t) async {
    await _app(t);
    await _shot(t, '01_month_dark');
  });
  testWidgets('02 חודש בהיר', (t) async {
    await _app(t, theme: ThemeChoice.light);
    await _shot(t, '02_month_light');
  });
  testWidgets('03 חודש טקסט 160%', (t) async {
    await _app(t, scale: 1.6);
    await _shot(t, '03_month_large');
  });
  testWidgets('04 ציר שעות', (t) async {
    final s = await _app(t);
    s.calendar.setView(CalendarViewKind.day);
    await t.pumpAndSettle();
    await _shot(t, '04_day');
  });
  testWidgets('05 שבוע', (t) async {
    final s = await _app(t);
    s.calendar.setView(CalendarViewKind.week);
    await t.pumpAndSettle();
    await _shot(t, '05_week');
  });
  testWidgets('06 הגדרות', (t) async {
    await _app(t);
    await t.tap(find.text('הגדרות').last);
    await t.pumpAndSettle();
    await _shot(t, '06_settings');
  });
  testWidgets('07 משימות', (t) async {
    await _app(t);
    await t.tap(find.text('משימות').last);
    await t.pumpAndSettle();
    await _shot(t, '07_tasks');
  });
  testWidgets('08 עורך', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('fab-plus')));
    await t.pumpAndSettle();
    await _shot(t, '08_editor');
  });
  testWidgets('09 תפריט צד', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await _shot(t, '09_drawer');
  });
  testWidgets('10 סרגל מוסתר', (t) async {
    await _app(t, nav: NavBarMode.hidden);
    await _shot(t, '10_hidden_nav');
  });
  testWidgets('11 שבת וחג', (t) async {
    final s = await _app(t);
    s.calendar.jumpTo(const CivilDate(2026, 12, 5));
    await t.pumpAndSettle();
    await _shot(t, '11_shabbat_chanukah');
  });
  testWidgets('12 מסך פתיחה', (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = AppServices.inMemory(today: today);
    await t.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: CalioApp(services: s)));
    await t.pumpAndSettle();
    await _shot(t, '12_welcome');
  });
  testWidgets('13 הגדרות בהיר טקסט גדול', (t) async {
    await _app(t, theme: ThemeChoice.light, scale: 1.6);
    await t.tap(find.text('הגדרות').last);
    await t.pumpAndSettle();
    await _shot(t, '13_settings_light_large');
  });
  testWidgets('14 עורך - תחתית', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('fab-plus')));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).last, const Offset(0, -900));
    await t.pumpAndSettle();
    await _shot(t, '14_editor_bottom');
  });
  testWidgets('15 חיפוש', (t) async {
    await _app(t);
    await t.tap(find.byTooltip('חיפוש').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'פג');
    await t.pumpAndSettle();
    await _shot(t, '15_search');
  });
  testWidgets('16 בורר חודש', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('month-title')));
    await t.pumpAndSettle();
    await _shot(t, '16_month_picker');
  });
  testWidgets('17 שלושה ימים', (t) async {
    final s = await _app(t);
    s.calendar.setView(CalendarViewKind.threeDays);
    await t.pumpAndSettle();
    await _shot(t, '17_three_days');
  });
  testWidgets('18 סדר יום', (t) async {
    final s = await _app(t);
    s.calendar.setView(CalendarViewKind.agenda);
    await t.pumpAndSettle();
    await _shot(t, '18_agenda');
  });
  testWidgets('19 שנה', (t) async {
    final s = await _app(t);
    s.calendar.setView(CalendarViewKind.year);
    await t.pumpAndSettle();
    await _shot(t, '19_year');
  });
  testWidgets('20 ציר שעות טקסט גדול', (t) async {
    final s = await _app(t, scale: 1.6);
    s.calendar.setView(CalendarViewKind.day);
    await t.pumpAndSettle();
    await _shot(t, '20_day_large');
  });
  testWidgets('21 ניהול יומנים', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('ניהול יומנים'), 200, scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)));
    await t.tap(find.text('ניהול יומנים'));
    await t.pumpAndSettle();
    await _shot(t, '21_calendars');
  });
  testWidgets('22 שבועיים בהיר', (t) async {
    final s = await _app(t, theme: ThemeChoice.light);
    s.calendar.setView(CalendarViewKind.twoWeeks);
    await t.pumpAndSettle();
    await _shot(t, '22_two_weeks_light');
  });
  testWidgets('23 עריכת אירוע קיים', (t) async {
    final s = await _app(t);
    s.calendar.setView(CalendarViewKind.agenda);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('פגישה עם דנה').first);
    await t.pumpAndSettle();
    await _shot(t, '23_edit_existing');
  });
  testWidgets('24 משימות טקסט גדול', (t) async {
    await _app(t, scale: 1.8);
    await t.tap(find.text('משימות').last);
    await t.pumpAndSettle();
    await _shot(t, '24_tasks_large');
  });
}
