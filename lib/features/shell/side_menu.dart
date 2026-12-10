import 'package:flutter/material.dart';

import '../../widgets/error_snack.dart';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../app/settings.dart';
import '../../domain/holidays.dart';
import '../../domain/models.dart';
import '../../widgets/brand.dart';
import '../calendar/calendar_edit_sheet.dart';
import '../calendar/move_events_page.dart';
import '../calendar/stickers.dart';
import '../calendar/interesting_calendars_page.dart';
import '../calendar/day_items.dart'
    show isBirthdayCalendar, birthdayColor, calendarName;
import '../calendar/extract_page.dart';
import '../calendar/print_month.dart';

/// תפריט צד מימין: תצוגות (כולל משימות), יומנים, והגדרות למעלה. בלי סרגל תחתון כברירת מחדל.
class SideMenu extends StatelessWidget {
  final int currentTab;
  final ValueChanged<int> onSelectTab;
  const SideMenu({
    super.key,
    required this.currentTab,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Drawer(
      // תקרה אחידה להגדלת הטקסט בתפריט: בגודל רגיל אין שינוי; בטקסט מוגדל
      // כל השמות באותו גודל ונכנסים בשורה אחת
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([services.calendar, services.repo]),
            builder: (context, _) {
              final calendars = services.repo.calendars();
              // שמות של יומנים גלויים שמופיעים יותר מפעם אחת (כפילות)
              final seenNames = <String>{};
              final dupNames = <String>{
                for (final c in calendars)
                  if (c.visible &&
                      c.provider != 'hebcal' &&
                      !_hiddenBirthdays(services, c) &&
                      !seenNames.add(_norm(c)))
                    _norm(c),
              }
                // רק כשאחד מהם מינוי (לוח שמנוי אליו פעמיים) - לא שני יומני
                // "עבודה" נפרדים בחשבונות שונים
                ..removeWhere(
                  (n) => !calendars.any(
                    (c) =>
                        _norm(c) == n &&
                        services.repo.setting('calkind:${c.id}') ==
                            'subscription',
                  ),
                );
              return ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(
                      children: [
                        const Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Row(
                              children: [
                                CalioLogo(size: 36),
                                SizedBox(width: 10),
                                CalioWordmark(fontSize: 24),
                              ],
                            ),
                          ),
                        ),
                        // הגדרות למעלה, כמו בסמסונג
                        // רק גלגל שיניים (כמו בסמסונג); VoiceOver: "הגדרות"
                        IconButton(
                          key: const ValueKey('menu-settings'),
                          tooltip: 'הגדרות',
                          icon: Icon(
                            LucideIcons.settings,
                            size: 26,
                            color: currentTab == 2
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            onSelectTab(2);
                          },
                        ),
                      ],
                    ),
                  ),
                  _SectionTitle('תצוגה'),
                  for (final v in CalendarViewKind.values)
                    _MenuTile(
                      icon: switch (v) {
                        // שבוע ושבועיים: יומן עם שורה אחת / שתי שורות (לא אותו סמל)
                        CalendarViewKind.day => const WeekRowsIcon(rows: -1),
                        CalendarViewKind.threeDays => const WeekRowsIcon(
                            rows: -3,
                          ),
                        CalendarViewKind.week => const WeekRowsIcon(rows: 1),
                        CalendarViewKind.twoWeeks => const WeekRowsIcon(
                            rows: 2,
                          ),
                        _ => Icon(_viewIcon(v)),
                      },
                      label: v.label,
                      selected: currentTab == 0 && services.calendar.view == v,
                      onTap: () {
                        Navigator.of(context).pop();
                        services.calendar.setView(v);
                        services.settings.update((s) => s.lastView = v);
                        onSelectTab(0);
                      },
                    ),
                  // משימות - עוד תצוגה, כמו בסמסונג
                  _MenuTile(
                    icon: const Icon(LucideIcons.listChecks),
                    label: 'משימות',
                    selected: currentTab == 1,
                    badge: services.repo
                        .tasksDueOn(services.calendar.today)
                        .where((t) => !t.done)
                        .length,
                    onTap: () {
                      Navigator.of(context).pop();
                      onSelectTab(1);
                    },
                  ),
                  _MenuTile(
                    icon: const Icon(LucideIcons.fileSearch),
                    label: 'זיהוי אירועים מקובץ',
                    selected: false,
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExtractPage(),
                        ),
                      );
                    },
                  ),
                  _MenuTile(
                    icon: const Icon(LucideIcons.printer),
                    label: 'הדפסה / PDF',
                    selected: false,
                    onTap: () {
                      final d = services.calendar.selected;
                      Navigator.of(context).pop();
                      printMonth(context, d.year, d.month);
                    },
                  ),
                  const Divider(),
                  _SectionTitle('יומנים'),
                  if (soloCalendarId(services) case final solo?)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        16,
                        0,
                        12,
                        4,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'מוצג רק: ${services.repo.calendar(solo)?.displayName ?? ''}',
                              style: TextStyle(color: scheme.primary),
                            ),
                          ),
                          TextButton(
                            key: const ValueKey('solo-off'),
                            onPressed: () => toggleSoloCalendar(services, solo),
                            child: const Text('הצגת הכול'),
                          ),
                        ],
                      ),
                    ),
                  // מקובץ לפי חשבון: כותרת אחת לכל חשבון, ומתחתיה רק שמות היומנים.
                  // הלוח העברי המחושב מופיע בנפרד, ב"לוחות משניים".
                  for (final g in _groups(
                    calendars
                        .where(
                          (c) =>
                              c.provider != 'hebcal' &&
                              c.provider != 'birthdays',
                        )
                        .toList(),
                  ).entries)
                    if (g.value.any((c) => !_hiddenBirthdays(services, c))) ...[
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          20,
                          8,
                          20,
                          0,
                        ),
                        child: Text(
                          // "Google · כתובת" / "Gmail · כתובת" - בלי הכתובת פעמיים
                          {
                            if (g.value.every((c) => c.provider == 'google') &&
                                _isEmail(g.key))
                              'Google',
                            g.key,
                            for (final c in g.value)
                              if (_isEmail(c.displayName)) c.displayName,
                          }.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      // לחיצה ארוכה וגרירה משנה את הסדר (בתוך החשבון)
                      Builder(
                        builder: (context) {
                          // יומן ימי ההולדת של האייפון מוסתר כשימי ההולדת של Calio פעילים
                          final rows = [
                            for (final c in g.value)
                              if (!_hiddenBirthdays(services, c)) c,
                          ];
                          return ReorderableListView(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            proxyDecorator: (child, _, anim) => Material(
                              elevation: 6 * anim.value,
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(12),
                              child: child,
                            ),
                            onReorder: (from, to) =>
                                _reorder(services, rows, from, to),
                            children: [
                              for (final (i, c) in rows.indexed)
                                ReorderableDelayedDragStartListener(
                                  key: ValueKey('calrow-${c.id}'),
                                  index: i,
                                  child: _CalendarRow(
                                    c: c,
                                    name: _rowName(c),
                                    kind: _kindLabel(services, c),
                                    duplicate: c.visible &&
                                        dupNames.contains(_norm(c)),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ListTile(
                    key: const ValueKey('menu-new-calendar'),
                    leading: Icon(LucideIcons.plus, color: scheme.primary),
                    title: Text(
                      'יומן חדש',
                      style: TextStyle(color: scheme.primary),
                    ),
                    onTap: () => showCalendarEditSheet(context, null),
                  ),
                  const Divider(),
                  // לוחות משניים: כל אחד מופעל ומכובה בנפרד (כמו "לוחות חלופיים" בסמסונג)
                  _SectionTitle('לוחות משניים'),
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      services.settings,
                      services.birthdays,
                      services.weather,
                    ]),
                    builder: (context, _) {
                      final st = services.settings;
                      Widget toggle(
                        String label,
                        bool value,
                        ValueChanged<bool> onChanged, {
                        Key? key,
                      }) =>
                          SwitchListTile(
                            key: key,
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            contentPadding: const EdgeInsetsDirectional.only(
                              start: 20,
                              end: 12,
                            ),
                            title: Text(label),
                            value: value,
                            onChanged: onChanged,
                          );
                      return Column(
                        children: [
                          toggle(
                            'תאריך עברי',
                            st.showHebrewDate,
                            (v) => st.update((x) => x.showHebrewDate = v),
                            key: const ValueKey('alt-hebrew-date'),
                          ),
                          toggle(
                            'זמני שבת וחג',
                            st.showShabbatTimes,
                            (v) => st.update((x) => x.showShabbatTimes = v),
                          ),
                          // החגים מקובצים - נפתח בלחיצה
                          ExpansionTile(
                            key: const ValueKey('alt-holidays'),
                            tilePadding: const EdgeInsetsDirectional.only(
                              start: 20,
                              end: 12,
                            ),
                            title: const Text('חגים ומועדים'),
                            subtitle: Text(
                              '${HolidayCategory.values.where((c) => c != HolidayCategory.dafYomi && st.holidayCategories.contains(c)).length} מופעלים',
                            ),
                            children: [
                              for (final c in HolidayCategory.values)
                                if (c != HolidayCategory.dafYomi)
                                  toggle(
                                    c.label,
                                    st.holidayCategories.contains(c),
                                    (v) => st.update(
                                      (x) => v
                                          ? x.holidayCategories.add(c)
                                          : x.holidayCategories.remove(c),
                                    ),
                                    key: ValueKey('alt-${c.name}'),
                                  ),
                            ],
                          ),
                          toggle(
                            HolidayCategory.dafYomi.label,
                            st.holidayCategories.contains(
                              HolidayCategory.dafYomi,
                            ),
                            (v) => st.update(
                              (x) => v
                                  ? x.holidayCategories.add(
                                      HolidayCategory.dafYomi,
                                    )
                                  : x.holidayCategories.remove(
                                      HolidayCategory.dafYomi,
                                    ),
                            ),
                            key: const ValueKey('alt-dafYomi'),
                          ),
                          toggle(
                            'ימי הולדת מאנשי הקשר',
                            services.birthdays.enabled,
                            (v) async {
                              final ok = await services.birthdays.setEnabled(v);
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      services.birthdays.lastError ??
                                          'לא הצלחתי לקרוא את אנשי הקשר',
                                    ),
                                  ),
                                );
                              }
                            },
                            key: const ValueKey('alt-birthdays'),
                          ),
                          toggle(
                            'מזג אוויר (10 ימים)',
                            services.weather.enabled,
                            (v) => services.weather.setEnabled(
                              v,
                              services.settings.location,
                            ),
                            key: const ValueKey('alt-weather'),
                          ),
                          if (services.birthdays.enabled)
                            toggle(
                              'גם יום הולדת עברי',
                              services.birthdays.hebrew,
                              (v) => services.birthdays.setHebrew(v),
                              key: const ValueKey('alt-birthdays-hebrew'),
                            ),
                        ],
                      );
                    },
                  ),
                  // סנכרון עכשיו (כמו בסמסונג): יומני המכשיר, Google ומשימות
                  ListTile(
                    key: const ValueKey('sync-now'),
                    leading: Icon(
                      LucideIcons.refreshCw,
                      color: scheme.onSurfaceVariant,
                    ),
                    title: const Text('סנכרון עכשיו'),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final scope = CalioScope.of(context);
                      Navigator.of(context).pop();
                      messenger.showSnackBar(
                        const SnackBar(content: Text('מסנכרן...')),
                      );
                      try {
                        await Future.wait([
                          if (services.device.connected) services.device.sync(),
                          if (services.google.connected) services.google.sync(),
                          services.tasks.sync(),
                        ]);
                        messenger.hideCurrentSnackBar();
                        messenger.showSnackBar(
                          const SnackBar(content: Text('הסנכרון הסתיים')),
                        );
                      } catch (e) {
                        showErrorSnack(messenger, scope, 'הסנכרון נכשל', e);
                      }
                    },
                  ),
                  ListTile(
                    key: const ValueKey('interesting-calendars'),
                    leading: Icon(
                      LucideIcons.sparkles,
                      color: scheme.onSurfaceVariant,
                    ),
                    title: const Text('יומנים מעניינים'),
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const InterestingCalendarsPage(),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      LucideIcons.slidersHorizontal,
                      color: scheme.onSurfaceVariant,
                    ),
                    title: const Text('העברת אירועים בין יומנים'),
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const MoveEventsPage(),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static bool _hiddenBirthdays(AppServices services, CalendarInfo c) =>
      services.birthdays.enabled &&
      c.id != 'birthdays:contacts' &&
      isBirthdayCalendar(c);

  static String _norm(CalendarInfo c) => calendarName(c).trim().toLowerCase();

  /// תג סוג היומן (לפי EventKit)
  static String? _kindLabel(AppServices s, CalendarInfo c) =>
      switch (s.repo.setting('calkind:${c.id}')) {
        'subscription' => 'מינוי',
        'birthday' => 'ימי הולדת',
        'icloud' => 'iCloud',
        'google' => 'Google',
        'exchange' => 'Exchange',
        'local' => 'באייפון',
        _ => c.provider == 'google' ? 'Google' : null,
      };

  static bool _isEmail(String n) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(n.trim());

  /// יומן שנקרא בשם כתובת המייל (הראשי של Google) - "ראשי"; המייל בכותרת הקבוצה
  static String _rowName(CalendarInfo c) =>
      _isEmail(c.displayName) ? 'ראשי' : calendarName(c);

  /// סדר חדש לקבוצה אחת; שאר היומנים נשארים במקומם.
  static void _reorder(
    AppServices s,
    List<CalendarInfo> rows,
    int from,
    int to,
  ) {
    final moved = [...rows];
    final item = moved.removeAt(from);
    moved.insert(to > from ? to - 1 : to, item);
    final ids = {for (final c in rows) c.id};
    final all = s.repo.calendars()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    var k = 0;
    final order = [for (final c in all) ids.contains(c.id) ? moved[k++] : c];
    for (final (i, c) in order.indexed) {
      if (c.sortOrder != i) s.repo.saveCalendar(c.copyWith(sortOrder: i));
    }
  }

  static Map<String, List<CalendarInfo>> _groups(List<CalendarInfo> all) {
    final out = <String, List<CalendarInfo>>{};
    for (final c in all) {
      final key = c.provider == 'local' || c.provider == 'hebcal'
          ? 'ב-Calio'
          : (c.accountId?.isNotEmpty == true
              ? _accountLabel(c.accountId!)
              : _providerLabel(c.provider));
      (out[key] ??= []).add(c);
    }
    return out;
  }

  /// שמות קבוצות של האייפון באנגלית - בעברית.
  static String _accountLabel(String a) => switch (a) {
        'Other' => 'אחר',
        'Subscribed Calendars' => 'יומנים במינוי',
        'Holidays' => 'חגים',
        'Birthdays' => 'ימי הולדת',
        'On My iPhone' => 'באייפון',
        _ => a,
      };

  static String _providerLabel(String p) => switch (p) {
        'local' => 'מקומי',
        'hebcal' => 'מחושב',
        'google' => 'Google',
        'eventkit' => 'Apple',
        'device' => 'יומן המכשיר',
        _ => p,
      };

  static IconData _viewIcon(CalendarViewKind v) => switch (v) {
        CalendarViewKind.agenda => LucideIcons.list,
        CalendarViewKind.day => LucideIcons.calendar1,
        CalendarViewKind.threeDays => LucideIcons.columns3,
        CalendarViewKind.week => LucideIcons.calendarRange,
        CalendarViewKind.twoWeeks => LucideIcons.calendarRange,
        CalendarViewKind.month => LucideIcons.calendarDays,
        CalendarViewKind.quarter => LucideIcons.columns3,
        CalendarViewKind.year => LucideIcons.grid3x3,
      };
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      );
}

class _MenuTile extends StatelessWidget {
  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// מספר קטן בתג (כמו בסמסונג), למשל משימות להיום שלא בוצעו
  final int badge;
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Semantics(
        selected: selected,
        child: ListTile(
          leading: icon,
          title:
              // שורה אחת: שם ארוך מוקטן מעט רק אם לא נכנס (לא נשבר לשתי שורות)
              FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          selected: selected,
          selectedColor: scheme.primary,
          selectedTileColor: scheme.primary.withValues(alpha: 0.14),
          shape: const StadiumBorder(),
          // מקום שמור לסימון - אין קפיצה של הטקסט בבחירה
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badge > 0)
                Semantics(
                  label: '$badge להיום',
                  excludeSemantics: true,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 22,
                      minHeight: 22,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    margin: const EdgeInsetsDirectional.only(end: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      '$badge',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              SizedBox(
                width: 24,
                child: selected
                    ? Icon(
                        LucideIcons.check,
                        color: scheme.primary,
                        semanticLabel: 'נבחר',
                      )
                    : null,
              ),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

/// סמל יומן אחיד לתצוגות: ריבוע (יום), 3 עמודות, פס (שבוע), 2 פסים (שבועיים).
class WeekRowsIcon extends StatelessWidget {
  final int rows;
  const WeekRowsIcon({super.key, required this.rows});
  @override
  Widget build(BuildContext context) {
    final t = IconTheme.of(context);
    final size = t.size ?? 24;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _WeekRowsPainter(
            rows,
            t.color ?? DefaultTextStyle.of(context).style.color!,
          ),
        ),
      ),
    );
  }
}

class _WeekRowsPainter extends CustomPainter {
  final int rows;
  final Color color;
  _WeekRowsPainter(this.rows, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.scale(k);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromLTRBR(3, 5, 21, 21, const Radius.circular(2)),
      line,
    );
    canvas.drawLine(const Offset(3, 10), const Offset(21, 10), line);
    canvas.drawLine(const Offset(8, 3), const Offset(8, 7), line);
    canvas.drawLine(const Offset(16, 3), const Offset(16, 7), line);
    final fill = Paint()..color = color;
    // 1/2 = פסים (שבוע/שבועיים), -1 = ריבוע אחד (יום), -3 = שלוש עמודות
    final bars = switch (rows) {
      -1 => [const Rect.fromLTWH(6, 12.5, 5, 5)],
      -3 => [
          const Rect.fromLTWH(5.5, 12.5, 3.4, 6),
          const Rect.fromLTWH(10.3, 12.5, 3.4, 6),
          const Rect.fromLTWH(15.1, 12.5, 3.4, 6),
        ],
      1 => [const Rect.fromLTWH(5.5, 13, 13, 3)],
      _ => [
          const Rect.fromLTWH(5.5, 12, 13, 2.6),
          const Rect.fromLTWH(5.5, 16, 13, 2.6),
        ],
    };
    for (final r in bars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(.6)),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(_WeekRowsPainter o) => o.rows != rows || o.color != color;
}

/// שורת יומן בתפריט: צבע, מדבקה, שם (★ ליומן ברירת המחדל), ✎ ומתג.
class _CalendarRow extends StatelessWidget {
  final CalendarInfo c;
  final String name;
  final String? kind;
  final bool duplicate;
  const _CalendarRow({
    required this.c,
    required this.name,
    required this.kind,
    required this.duplicate,
  });

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final sticker = services.repo.calendarSticker(c.id);
    final isDefault = services.settings.defaultCalendarId == c.id;
    final solo = soloCalendarId(services) == c.id;
    void toggle() =>
        services.repo.saveCalendar(c.copyWith(visible: !c.visible));
    return Semantics(
      // המקור (iCloud / Google) כבר לא מוצג בתגית - נשאר בהקראה
      label: [
        name,
        if (kind != null) kind!,
        if (isDefault) 'יומן ברירת המחדל',
        'צבע ${colorName(c.color)}',
        if (solo) 'מוצג רק היומן הזה',
      ].join(', '),
      toggled: c.visible,
      excludeSemantics: true,
      onTap: toggle,
      customSemanticsActions: {
        CustomSemanticsAction(label: 'עריכת $name'): () =>
            showCalendarEditSheet(context, c),
        CustomSemanticsAction(
          label: solo ? 'הצגת כל היומנים' : 'רק היומן הזה',
        ): () => toggleSoloCalendar(services, c.id),
      },
      child: InkWell(
        onTap: toggle,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 20, end: 4),
          child: Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: Color(isBirthdayCalendar(c) ? birthdayColor : c.color),
                  shape: BoxShape.circle,
                ),
              ),
              if (sticker != null) ...[
                const SizedBox(width: 8),
                StickerImage(sticker, size: 22, semantic: false),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: name),
                            if (isDefault)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 6,
                                  ),
                                  child: Icon(
                                    LucideIcons.star,
                                    size: 16,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // אותו יומן מופעל פעמיים (למשל מינוי ב-iCloud וגם ב-Google)
                      if (duplicate)
                        Text(
                          'אותו יומן מופעל פעמיים - האירועים כפולים',
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xFFF2C14E)
                                    : const Color(0xFF8A5A00),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('cal-edit-${c.id}'),
                tooltip: 'עריכת $name',
                icon: Icon(LucideIcons.pencil, color: scheme.primary, size: 20),
                onPressed: () => showCalendarEditSheet(context, c),
              ),
              Switch(value: c.visible, onChanged: (_) => toggle()),
            ],
          ),
        ),
      ),
    );
  }
}
