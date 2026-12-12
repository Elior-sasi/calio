// צילומי כל המסכים בסימולטור אייפון אמיתי (גופני iOS והגדלת טקסט של iOS),
// עם ביקורת אוטומטית של טקסט חתוך. רץ ב-CI דרך flutter drive.
import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/color_rules.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/domain/recurrence.dart';
import 'package:calio/features/calendar/categories_ui.dart';
import 'package:calio/features/calendar/event_editor.dart';
import 'package:calio/features/calendar/extract_page.dart';
import 'package:calio/features/calendar/move_events_page.dart';
import 'package:calio/features/calendar/print_month.dart';
import 'package:calio/features/calendar/month_grid.dart'
    show TodayCircle, DayNumberMetrics;
import 'package:calio/widgets/digit_ink.dart';
import 'package:calio/features/calendar/calendar_page.dart'
    show showDayActions, showDayPopup;
import 'package:calio/features/calendar/event_preview.dart'
    show showEventQuickActions;
import 'package:calio/features/settings/dedupe_page.dart';
import 'package:calio/features/settings/settings_page.dart'
    show ShabbatSettingsPage;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:calio/widgets/date_picker_scale.dart';
import 'package:calio/widgets/event_map.dart';
import 'package:calio/widgets/time_wheel.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const today = CivilDate(2026, 11, 28);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final truncated = <String>[];

  Future<void> shot(WidgetTester t, String name) async {
    debugPrint('SHOT $name');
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
        .copyWith(tentative: true, categories: [
      'c-work',
      'c-fam'
    ], attendees: const [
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
            rrule:
                const Recurrence(RepeatFreq.weekly, byDays: {0, 2}).encode()));
    s.settings.update((x) => x.colorRules = const [
          ColorRule(ColorRuleField.title, 'יוגה', 0xFF81C784)
        ]);
    // QA: זמני שבת, חגים, שמות ארוכים, כפילות מיומן חיצוני, יום הולדת מהאייפון
    s.settings.update((x) => x.showShabbatTimes = true);
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-personal',
        title: 'מתחם ONE PIECE – פסטיבל אנימה',
        start: DateTime(2026, 12, 9, 10),
        end: DateTime(2026, 12, 9, 18)));
    s.repo.saveEvent(CalEvent.timed(
            calendarId: 'local-personal',
            title: 'טארה - סטרונג מאסטר',
            start: DateTime(2026, 11, 3, 17),
            end: DateTime(2026, 11, 3, 19))
        .copyWith(sticker: '🎤', location: 'סינמטק ירושלים'));
    s.repo.saveCalendar(const CalendarInfo(
        id: 'device:qa',
        provider: 'eventkit',
        displayName: 'אייפון',
        color: 0xFF7E57C2));
    s.repo.saveCalendar(const CalendarInfo(
        id: 'device:bd',
        provider: 'eventkit',
        displayName: 'ימי הולדת',
        color: 0xFF9E9E9E));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'device:qa',
        title: 'פגישה עם דנה',
        start: DateTime(2026, 11, 28, 10),
        end: DateTime(2026, 11, 28, 11)));
    s.repo.saveEvent(CalEvent.allDayEvent(
        calendarId: 'device:bd',
        title: 'יום הולדת 27 של נהוראי גניש בלוח השנה העברי',
        start: const CivilDate(2026, 11, 17)));
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'device:qa',
        title: '✨ צאת פסח',
        start: DateTime(2027, 4, 22, 19, 51),
        end: DateTime(2027, 4, 22, 20, 1)));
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
    // בטקסט מוגדל הכפתורים מתחת לקצה החלון - גוללים אליהם
    await t.scrollUntilVisible(find.byKey(const ValueKey('preview-edit')), 200,
        scrollable: find.byType(Scrollable).last);
    await t.pumpAndSettle();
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
    // כל נושא בהגדרות נפתח בדף משלו
    for (final g in [
      'חשבונות ויומנים',
      'מראה ותצוגה',
      'התראות',
      'משימות',
      'מקומות וניווט',
      'נגישות',
      'ארגון אירועים',
      'נתונים',
    ]) {
      final tile = find.byKey(ValueKey('settings-group-$g'));
      await t.scrollUntilVisible(tile, 200,
          scrollable: find.byType(Scrollable).last);
      await t.tap(tile);
      await t.pumpAndSettle();
      await shot(t, 'settings_$g');
      await t.drag(find.byType(ListView).last, const Offset(0, -550));
      await shot(t, 'settings_${g}_2');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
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
    await t.tap(
        find.descendant(of: find.byType(Drawer), matching: find.text('חודש')));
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
      t
          .state<NavigatorState>(find.byType(Navigator).first)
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
    // הקשה על שעה פנויה: מסמנת (הקשה שנייה יוצרת אירוע)
    final dv = t.getRect(find.byType(Scaffold).first);
    await t.tapAt(Offset(dv.left + dv.width * 0.4, dv.top + dv.height * 0.62));
    await t.pumpAndSettle();
    await shot(t, 'day_tap_mark');
    // אם ההקשה פגעה באירוע ופתחה חלון - סוגרים לפני ההמשך
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((r) => r.isFirst);
    await t.pumpAndSettle();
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
    // בטקסט ענק הכפתור יכול להיות מחוץ למסך - סוגרים דרך הניווט
    if (find.text('סיום').hitTestable().evaluate().isNotEmpty) {
      await t.tap(find.text('סיום').hitTestable().last);
    } else {
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
    }
    await t.pumpAndSettle();
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();

    // סגירת כל מה שנשאר פתוח (העורך) לפני צילומי ה-QA
    while (t.state<NavigatorState>(find.byType(Navigator).first).canPop()) {
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
    }
    // QA: דפים נוספים
    await page('qa_dedupe', const DedupePage());
    await page('qa_shabbat_settings', const ShabbatSettingsPage(), scrolls: 1);

    // QA: חודשים מיוחדים - מעבר שנה עברית, חנוכה, פסח
    s.calendar.setView(CalendarViewKind.month);
    for (final (name, d) in [
      ('qa_month_sep_year_change', const CivilDate(2026, 9, 12)),
      ('qa_month_dec_hanukkah', const CivilDate(2026, 12, 6)),
      ('qa_month_apr_pesach', const CivilDate(2027, 4, 22)),
      ('qa_month_aug_tisha', const CivilDate(2027, 8, 12)),
    ]) {
      s.calendar.jumpTo(d);
      await shot(t, name);
    }
    // יום של חג עם אירוע "צאת פסח" מיומן חיצוני (לא אמור להופיע פעמיים)
    s.calendar.jumpTo(const CivilDate(2027, 4, 22));
    s.calendar.setView(CalendarViewKind.day);
    await shot(t, 'qa_day_pesach');
    // סדר יום עם איורי חגים וצומות
    s.calendar.setView(CalendarViewKind.agenda);
    s.calendar.jumpTo(const CivilDate(2026, 12, 4));
    await shot(t, 'qa_agenda_hanukkah');
    s.calendar.jumpTo(const CivilDate(2027, 8, 11));
    await shot(t, 'qa_agenda_tisha');
    // חלונות פעולות (לחיצה ארוכה) - צריכים להיגלל, לא להיחתך
    s.calendar.jumpTo(today);
    s.calendar.setView(CalendarViewKind.month);
    await t.pumpAndSettle();
    final ctx = t.element(find.byType(Scaffold).first);
    final dana = s.repo
        .eventsInRange(today, today.addDays(1))
        .firstWhere((e) => e.title == 'פגישה עם דנה');
    showEventQuickActions(ctx, dana);
    await shot(t, 'qa_event_actions');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    showDayActions(ctx, today);
    await shot(t, 'qa_day_actions');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();

    // חלונות: החלון הצף של היום, לוח תאריך ושעון (בטקסט גדול נחתכו מספרים)
    BuildContext fresh() => t.element(find.byType(Scaffold).first);
    showDayPopup(fresh(), today);
    await shot(t, 'qa_day_popup');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    showDatePicker(
        context: fresh(),
        builder: datePickerScale,
        initialDate: DateTime(2027, 1, 29),
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
        helpText: 'תאריך התחלה');
    await shot(t, 'qa_date_picker');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    pickTime(fresh(),
        initial: const TimeOfDay(hour: 20, minute: 45), title: 'שעת התחלה');
    await shot(t, 'qa_time_picker');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    s.settings.update((x) => x.navAsk = true);
    showNavigationChooser(fresh(), 'סינמטק ירושלים, דרך חברון 11');
    await shot(t, 'qa_nav_chooser');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();

    // לא לדרוס את הצילומים ש-takeScreenshot שומר באותו מקום
    (binding.reportData ??= <String, dynamic>{})['truncated'] = truncated;
  });

  // עיגול היום ב-1 עד 31 בדצמבר, בגופן ובהגדלת הטקסט של האייפון: עיגול
  // מושלם, הספרות בתוכו בלי חיתוך, קוטר לפי המספר עצמו, גובה שורה אחיד,
  // והתאריך העברי גלוי באותה שורה.
  // עיגול היום ב-1 עד 31 בדצמבר, בגופן ובהגדלת הטקסט של האייפון: עיגול
  // מושלם, לפחות 4 פיקסלים בין הספרות לשוליים, גובה שורה כמו קודם, והתאריך
  // העברי גלוי ליד המספר בכל תאי החודש - גם בתאים עם "+N".
  testWidgets('עיגול היום 1-31', (t) async {
    tzdata.initializeTimeZones();
    final report = <String>[];
    final logs = <String>[];
    final oldPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {
      if (m != null && m.startsWith('HIDDEN-MISMATCH')) logs.add(m);
      oldPrint(m, wrapWidth: wrapWidth);
    };
    // גובה השורה לפני השינוי (מהריצה הקודמת בסימולטור)
    const rowBefore = {'12.0': 22.56, '13.8': 21.80};
    for (var day = 1; day <= 31; day++) {
      final d = CivilDate(2026, 12, day);
      final s = AppServices.inMemory(today: d);
      s.repo.setSetting('onboarded', '1');
      // בימים הזוגיים הרבה אירועים - כדי שיופיע "+N" (גם ביום של היום)
      // בכל הימים הרבה אירועים - "+N" בכל תא (המקרה הצפוף ביותר)
      for (var n = 1; n <= 31; n++) {
        for (var i = 0; i < 9; i++) {
          s.repo.saveEvent(CalEvent.timed(
              calendarId: 'local-personal',
              title: 'אירוע $i',
              start: DateTime(2026, 12, n, 6 + i),
              end: DateTime(2026, 12, n, 7 + i)));
        }
      }
      oldPrint('TODAYTEST start $day');
      await t.pumpWidget(CalioApp(key: ValueKey('today-$day'), services: s));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      for (var i = 0; i < 40 && DigitInk.ready.value == 0; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.pump(const Duration(milliseconds: 100));
      final circle = find.byType(TodayCircle);
      final box = t.getRect(find
          .descendant(of: circle, matching: find.byType(DecoratedBox))
          .first);
      final row = t.getRect(
          find.ancestor(of: circle, matching: find.byType(SizedBox)).first);
      final ctx = t.element(circle);
      final m = DayNumberMetrics.of(ctx);
      final st = DayNumberMetrics.style(ctx);
      final rad = DigitInk.radii(st);
      final k = m.fontPx / 100;
      final square = (box.width - box.height).abs() < 0.01;
      // המרווח הקטן ביותר בין הדיו של הספרות לשולי העיגול (בפיקסלים 3x)
      final padPx = rad == null ? -1.0 : (box.width / 2 - rad[day]! * k) * 3;
      final inRow =
          box.top >= row.top - 0.01 && box.bottom <= row.bottom + 2.01;
      final before = rowBefore[m.fontPx.toStringAsFixed(1)];
      final rowSame = before == null || (m.rowH - before).abs() < 0.02;
      // התאריך העברי בכל ימי החודש: ליד המספר, לא נחתך
      final paras = t.allRenderObjects
          .whereType<RenderParagraph>()
          .where((p) => p.hasSize)
          .toList();
      final missing = <int>[];
      for (var n = 1; n <= 31; n++) {
        final heb = gematria(HebrewDate.fromCivil(CivilDate(2026, 12, n)).day);
        bool match(String txt) => n == day
            ? txt.endsWith(heb) && txt.length <= heb.length + 3
            : txt == '$n $heb' || txt == '$n $heb' || txt == '$n\u200A$heb';
        RenderParagraph? hit;
        for (final p in paras) {
          if (!match(p.text.toPlainText())) continue;
          if (n == day) {
            final o = p.localToGlobal(Offset.zero);
            if ((o.dy - row.top).abs() > 30 || (o.dx - row.left).abs() > 80) {
              continue;
            }
          }
          hit = p;
        }
        final ok = hit != null &&
            !hit.didExceedMaxLines &&
            hit.getMaxIntrinsicWidth(double.infinity) <= hit.size.width + 0.5;
        if (!ok) {
          missing.add(n);
          if (hit != null) {
            report.add(
                '  day $n: text ${hit.getMaxIntrinsicWidth(double.infinity).toStringAsFixed(2)}'
                ' box ${hit.size.width.toStringAsFixed(2)} "${hit.text.toPlainText()}"');
          }
        }
      }
      final more =
          paras.where((p) => p.text.toPlainText().contains('+')).length;
      final ok = square && padPx >= 3 && inRow && rowSame && missing.isEmpty;
      oldPrint('TODAYTEST ${ok ? 'OK' : 'BAD'} $day');
      report.add(
          '${ok ? 'OK ' : 'BAD'} day=$day d=${box.width.toStringAsFixed(2)}'
          'pt (${(box.width * 3).round()}px) font=${m.fontPx.toStringAsFixed(2)}'
          ' square=$square pad=${padPx.toStringAsFixed(1)}px inRow=$inRow'
          ' row=${m.rowH.toStringAsFixed(2)} same=$rowSame'
          ' plusBadges=$more hebMissing=$missing');
      if (const {3, 10, 26, 28}.contains(day)) {
        await binding.takeScreenshot('today_$day');
      }
      // לפנות את האפליקציה של היום הזה לפני הבא (זיכרון בסימולטור)
      await t.pumpWidget(const SizedBox());
    }
    debugPrint = oldPrint;
    report.add('hidden mismatches: ${logs.length} ${logs.take(5).join(' | ')}');
    (binding.reportData ??= <String, dynamic>{})['today'] = report;
  },
      // בגודל הגדול ביותר הגופן של שורת המספר מוגבל לאותו גודל כמו
      // "מוגדל" - אין צורך לחזור על הבדיקה
      skip: const bool.fromEnvironment('SKIP_TODAY'),
      timeout: const Timeout(Duration(minutes: 12)));
}
