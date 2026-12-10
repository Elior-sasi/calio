import 'package:flutter/rendering.dart';
// צילומי מסך לבדיקה חזותית (לא חלק מהבדיקות הרגילות).
// רץ ב-CI: flutter test --update-goldens test/screenshots ; התמונות עולות כ-artifact.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/features/calendar/month_grid.dart'
    show TodayCircle, DayNumberMetrics;
import 'package:calio/widgets/date_picker_scale.dart';
import 'package:calio/widgets/digit_ink.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const today = CivilDate(2026, 11, 28);

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync())
      loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await loader.load();
}

Future<AppServices> _app(WidgetTester tester,
    {ThemeChoice theme = ThemeChoice.dark,
    double scale = 1.0,
    NavBarMode nav = NavBarMode.fixed,
    CivilDate todayDate = today}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final s = AppServices.inMemory(today: todayDate);
  s.repo.setSetting('onboarded', '1');
  s.settings.update((x) {
    x.theme = theme;
    x.textScale = scale;
    x.navBarMode = nav;
  });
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
  s.repo.saveEvent(CalEvent.allDayEvent(
          calendarId: 'local-personal',
          title: 'יום הולדת לאסף',
          start: const CivilDate(2026, 11, 17))
      .copyWith(
          sticker: '🎂',
          rrule: const Recurrence(RepeatFreq.hebrewYearly).encode(),
          countdown: true));
  s.repo.saveEvent(CalEvent.timed(
          calendarId: 'local-work',
          title: 'חוג',
          start: DateTime(2026, 11, 3, 17),
          end: DateTime(2026, 11, 3, 18))
      .copyWith(rrule: const Recurrence(RepeatFreq.weekly).encode()));
  s.repo.saveTask(CalTask.create('לקנות חלה', due: today));
  await tester.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'), child: CalioApp(services: s)));
  await tester.pumpAndSettle();
  return s;
}

final _truncated = <String>[];

Future<void> _shot(WidgetTester tester, String name) async {
  await expectLater(
      find.byKey(const ValueKey('shot')), matchesGoldenFile('out/$name.png'));
  // ביקורת אוטומטית: כל טקסט שנחתך (חרג משורות או רחב מהמקום שלו)
  for (final r in tester.allRenderObjects.whereType<RenderParagraph>()) {
    if (!r.hasSize || r.size.width < 1) continue;
    final text = r.text.toPlainText().replaceAll('\n', ' ');
    if (text.trim().isEmpty) continue;
    final exceeded = r.didExceedMaxLines;
    final wide = !r.softWrap &&
        r.getMaxIntrinsicWidth(double.infinity) > r.size.width + 1;
    if (exceeded || wide)
      _truncated.add('$name\t${exceeded ? 'שורות' : 'רוחב'}\t$text');
  }
}

void main() {
  tearDownAll(() {
    File('test/screenshots/out/truncated.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync(_truncated.join('\n'));
  });
  setUpAll(() async {
    tzdata.initializeTimeZones();
    // DejaVu Sans מכיל עברית ולטינית - במקום גופן הבדיקה (ריבועים)
    await _loadFont('Roboto', [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
    ]);
    await _loadFont('Outfit', ['assets/fonts/Outfit-SemiBold.ttf']);
    // גופני סמלים (Lucide, Material) מתוך FontManifest
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<dynamic>;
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
    await t.tap(find.byKey(const ValueKey('arc-event')));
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
    await t.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: CalioApp(services: s)));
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
    await t.tap(find.byKey(const ValueKey('arc-event')));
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
    await t.scrollUntilVisible(
        find.byKey(const ValueKey('cal-edit-local-personal')), 200,
        scrollable: find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first);
    await t.tap(find.byKey(const ValueKey('cal-edit-local-personal')));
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
    await _shot(t, '23_preview');
    await t.tap(find.byKey(const ValueKey('preview-edit')));
    await t.pumpAndSettle();
    await _shot(t, '23_edit_existing');
  });
  testWidgets('24 משימות טקסט גדול', (t) async {
    await _app(t, scale: 1.8);
    await t.tap(find.text('משימות').last);
    await t.pumpAndSettle();
    await _shot(t, '24_tasks_large');
  });

  // ===== טקסט גדול (פי 1.8) - כל המסכים, לאיתור טקסט נחתך =====
  Future<AppServices> big(WidgetTester t) async {
    final s = await _app(t, scale: 1.8, nav: NavBarMode.hidden);
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-work',
        title: 'National Day long English title',
        start: DateTime(2026, 11, 27, 9),
        end: DateTime(2026, 11, 27, 10)));
    s.repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'local-personal',
        title: 'יער פרא - הקרנה',
        start: const CivilDate(2026, 11, 26)));
    await t.pumpAndSettle();
    return s;
  }

  for (final v in [
    CalendarViewKind.month,
    CalendarViewKind.week,
    CalendarViewKind.threeDays,
    CalendarViewKind.day,
    CalendarViewKind.agenda,
    CalendarViewKind.year,
    CalendarViewKind.twoWeeks
  ]) {
    testWidgets('L ${v.name}', (t) async {
      final s = await big(t);
      s.calendar.setView(v);
      await t.pumpAndSettle();
      await _shot(t, 'L_${v.name}');
    });
  }
  testWidgets('L editor', (t) async {
    final s = await big(t);
    s.calendar.setView(CalendarViewKind.agenda);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('פגישה עם דנה').first);
    await t.pumpAndSettle();
    await _shot(t, 'L_preview');
    await t.tap(find.byKey(const ValueKey('preview-edit')));
    await t.pumpAndSettle();
    await _shot(t, 'L_editor_1');
    for (var i = 2; i <= 5; i++) {
      await t.drag(find.byType(ListView).last, const Offset(0, -600));
      await t.pumpAndSettle();
      await _shot(t, 'L_editor_$i');
    }
  });
  testWidgets('L drawer', (t) async {
    await big(t);
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await _shot(t, 'L_drawer_1');
    await t.drag(
        find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first,
        const Offset(0, -700));
    await t.pumpAndSettle();
    await _shot(t, 'L_drawer_2');
  });
  testWidgets('L settings', (t) async {
    await big(t);
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('menu-settings')));
    await t.pumpAndSettle();
    await _shot(t, 'L_settings_1');
    for (var i = 2; i <= 9; i++) {
      await t.drag(find.byType(ListView).last, const Offset(0, -650));
      await t.pumpAndSettle();
      await _shot(t, 'L_settings_$i');
    }
  });
  testWidgets('L tasks', (t) async {
    await big(t);
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byType(Drawer), matching: find.text('משימות')));
    await t.pumpAndSettle();
    await _shot(t, 'L_tasks');
  });
  testWidgets('L search', (t) async {
    await big(t);
    await t.tap(find.byTooltip('חיפוש').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'פג');
    await t.pumpAndSettle();
    await _shot(t, 'L_search');
  });
  testWidgets('L month picker', (t) async {
    await big(t);
    await t.tap(find.byKey(const ValueKey('month-title')));
    await t.pumpAndSettle();
    await _shot(t, 'L_month_picker');
  });
  testWidgets('L calendars', (t) async {
    await big(t);
    await t.tap(find.byKey(const ValueKey('menu-button')).first);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
        find.byKey(const ValueKey('cal-edit-local-personal')), 200,
        scrollable: find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first);
    await t.tap(find.byKey(const ValueKey('cal-edit-local-personal')));
    await t.pumpAndSettle();
    await _shot(t, 'L_calendars');
  });
  testWidgets('L welcome', (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = AppServices.inMemory(today: today);
    s.settings.update((x) => x.textScale = 1.8);
    await t.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'), child: CalioApp(services: s)));
    await t.pumpAndSettle();
    await _shot(t, 'L_welcome');
  });

  // עיגול היום: עיגול מושלם (רוחב = גובה), כל ההיקף בתוך התא (לא נחתך
  // במסגרת ובפינה המעוגלת), לכל הספרות 1-31 ובכמה גדלי טקסט.
  testWidgets('25 עיגול היום - כל הימים וגדלים', (t) async {
    for (final scale in [1.0, 1.6, 2.0]) {
      for (var day = 1; day <= 31; day++) {
        await _app(t, scale: scale, todayDate: CivilDate(2026, 12, day));
        final circle = find.byType(TodayCircle);
        expect(circle, findsOneWidget, reason: 'day $day scale $scale');
        // מדידת הדיו האמיתית (פעם אחת), ואז בדיקה: גודל אחיד, גובה עד 70%,
        // כל מספר בתוך העיגול, ומרכז הדיו במרכז העיגול
        final cctx = t.element(circle);
        final style = DayNumberMetrics.style(cctx);
        if (DigitInk.all(style) == null) {
          await t.runAsync(() => DigitInk.measure(style, force: true));
          await t.pump();
        }
        final m = DayNumberMetrics.of(cctx);
        expect(m.ink, isNotNull, reason: 'ink not measured');
        // העיגול עצמו (בלי הריווח העליון שממרכז אותו בשורה)
        final r = t.getRect(find
            .descendant(of: circle, matching: find.byType(DecoratedBox))
            .first);
        // אותו גודל גופן כמו כל מספרי הימים (12 כפול הגדלת הטקסט), והעיגול
        // לפי הספרות: הרחב ביותר עם מרווח, גובה הספרות עד 60%
        expect(
            m.fontPx, closeTo(MediaQuery.textScalerOf(cctx).scale(12), 0.01));
        expect((r.width - m.dFor(day)).abs() < 0.01, isTrue,
            reason: "diameter by the shown number, day $day");
        final k = m.fontPx / 100;
        // כל הדיו של המספר (גם דו-ספרתי) בתוך העיגול, עם מרווח
        final rad = DigitInk.radii(DayNumberMetrics.style(cctx))!;
        expect(rad[day]! * k <= r.width / 2 - 0.4, isTrue,
            reason: 'digits outside circle, day $day');
        if (day == 28) {
          // ignore: avoid_print
          print(
              'TODAYINK day=$day d=${r.width.toStringAsFixed(1)} fs=${m.fontPx} '
              'row=${m.rowH.toStringAsFixed(1)}');
        }
        expect((r.width - r.height).abs() < 0.01, isTrue,
            reason: 'not 1:1 day $day scale $scale: $r');
        final clip =
            find.ancestor(of: circle, matching: find.byType(ClipRRect)).first;
        final cr = t.getRect(clip);
        // החיתוך של תוכן התא (בתוך הריפוד): העיגול כולו בתוכו, גם בפינות
        final inner =
            RRect.fromRectAndRadius(cr.inflate(0.01), const Radius.circular(5));
        for (var k = 0; k < 72; k++) {
          final a = k * 3.14159265 * 2 / 72;
          final p = r.center +
              Offset(r.width / 2 * 0.99 * math.cos(a),
                  r.height / 2 * 0.99 * math.sin(a));
          expect(inner.contains(p), isTrue,
              reason:
                  'clipped at angle $k day $day scale $scale: circle $r cell $cr');
        }
        if (scale == 1.0 && (day == 1 || day == 28) ||
            scale == 2.0 && (day == 10 || day == 31)) {
          await _shot(t, '25_today_${day}_x${scale.toStringAsFixed(1)}');
        }
      }
    }
  });

  testWidgets('26 קשת ההוספה', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('fab-plus')));
    await t.pumpAndSettle();
    await _shot(t, '26_arc');
  });
  testWidgets('26 קשת ההוספה בהיר טקסט ענק', (t) async {
    await _app(t, theme: ThemeChoice.light, scale: 2.0);
    await t.tap(find.byKey(const ValueKey('fab-plus')));
    await t.pumpAndSettle();
    await _shot(t, '26_arc_light_xl');
  });
  testWidgets('26 משימה חדשה מהיומן', (t) async {
    await _app(t);
    await t.tap(find.byKey(const ValueKey('fab-plus')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('arc-task')));
    await t.pumpAndSettle();
    await _shot(t, '26_new_task');
  });

  // לוח בחירת התאריך בטקסט ענק: שום מספר יום לא נשבר לשתי שורות ("2" במקום 28)
  // והכותרת לא נקטעת. מדפיס לכל תקרה אם היא נכנסת, ובודק את התקרה בקוד.
  testWidgets('27 לוח תאריך בטקסט ענק', (t) async {
    await _app(t, scale: 2.0);
    final ctx = t.element(find.byType(Navigator).first);
    List<String> problems() {
      final out = <String>[];
      for (final e in find
          .descendant(of: find.byType(Dialog), matching: find.byType(RichText))
          .evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        final text = p.text.toPlainText();
        if (text.trim().isEmpty) continue;
        if (p.didExceedMaxLines) out.add('cut:$text');
        if (RegExp(r'^\d+$').hasMatch(text.trim()) &&
            {
                  for (final b in p.getBoxesForSelection(
                      TextSelection(baseOffset: 0, extentOffset: text.length)))
                    b.top.round()
                }.length >
                1) out.add('wrap:$text');
      }
      return out;
    }

    Future<List<String>> open(TransitionBuilder b) async {
      showDatePicker(
          context: ctx,
          initialDate: DateTime(2027, 1, 28),
          firstDate: DateTime(1900),
          lastDate: DateTime(2200),
          helpText: 'תאריך סיום',
          builder: b);
      await t.pumpAndSettle();
      final r = problems();
      Navigator.of(ctx).pop();
      await t.pumpAndSettle();
      return r;
    }

    for (final k in [2.0, 1.8, 1.7, 1.6, 1.5, 1.4, 1.3]) {
      final r = await open((c, child) =>
          MediaQuery.withClampedTextScaling(maxScaleFactor: k, child: child!));
      // ignore: avoid_print
      print('DATEPICKER k=$k ${r.isEmpty ? 'OK' : r.take(6).join(' | ')}');
    }
    showDatePicker(
        context: ctx,
        initialDate: DateTime(2027, 1, 28),
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
        helpText: 'תאריך סיום',
        builder: datePickerScale);
    await t.pumpAndSettle();
    await _shot(t, '27_date_picker_xl');
    expect(problems(), isEmpty);
  });

  // עיגול היום מוגדל פי 5 - לראות את הספרה מול העיגול (1-31)
  testWidgets('25b עיגול היום מוגדל', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 520));
    late BuildContext c;
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(64 / 12)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: RepaintBoundary(
            key: const ValueKey('shot'),
            child: Material(
              color: const Color(0xFF151827),
              child: Builder(builder: (ctx) {
                c = ctx;
                return Padding(
                  padding: const EdgeInsets.all(8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (var d = 1; d <= 31; d++)
                      TodayCircle(
                          day: d,
                          color: const Color(0xFF8E87F0),
                          textColor: const Color(0xFF151827)),
                  ]),
                );
              }),
            ),
          ),
        ),
      ),
    ));
    final style =
        DayNumberMetrics.style(t.element(find.byType(TodayCircle).first));
    await t.runAsync(() => DigitInk.measure(style, force: true));
    await t.pump();
    expect(c.mounted, isTrue);
    await _shot(t, '25b_today_circles');
    await t.binding.setSurfaceSize(null);
  });
}
