import 'package:flutter/material.dart';

import '../../app/category_colors.dart';
import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/jewish_day_service.dart';
import '../../widgets/brand.dart';
import '../../widgets/event_marks.dart';
import 'day_items.dart';
import 'event_actions.dart';

/// מספר השבוע בשנה (שבוע מתחיל ביום ראשון; שבוע 1 = השבוע של 1 בינואר).
int weekOfYear(CivilDate d) {
  final ws = d.addDays(-d.weekday);
  final ref = ws.addDays(6); // השבת של אותו שבוע קובעת את השנה
  final jan1 = CivilDate(ref.year, 1, 1);
  final firstWeek = jan1.addDays(-jan1.weekday);
  return (ws.fixed - firstWeek.fixed) ~/ 7 + 1;
}

/// תחילת השבוע (יום ראשון) של תאריך.
CivilDate weekStart(CivilDate d) => d.addDays(-d.weekday);

/// גובה שורת שמות הימים (שורה אחת, כולל ריפוד).
double weekdayHeaderHeight(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(13) * 1.4 + 12;

/// גריד שבועות. ראשון מימין ושבת משמאל - נובע מ-Directionality RTL של Row.
class WeeksGrid extends StatelessWidget {
  final CivilDate firstDay; // תמיד יום ראשון
  final int weeks;
  final int? monthOfInterest; // ימים מחוץ לחודש מעומעמים
  final void Function(CivilDate) onTapDay;
  final void Function(CivilDate) onDoubleTapDay;
  final void Function(CivilDate) onLongPressDay;

  /// null = שורות מתרחבות לגובה הזמין; אחרת גובה קבוע לשורה (טקסט מוגדל).
  final double? rowHeight;

  const WeeksGrid({
    super.key,
    required this.firstDay,
    required this.weeks,
    this.monthOfInterest,
    required this.onTapDay,
    required this.onDoubleTapDay,
    required this.onLongPressDay,
    this.rowHeight,
  });

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final events =
        services.repo.eventsInRange(firstDay, firstDay.addDays(weeks * 7));
    final header = Row(
      key: const ValueKey('weekday-header'),
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Semantics(
              label: 'יום ${weekdayNamesHe[i]}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  weekdayLettersHe[i],
                  key: ValueKey('weekday-$i'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: i == 6
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFFFF8A80)
                              : const Color(0xFFD32F2F))
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );

    final weekNums = services.settings.showWeekNumbers;
    Widget row(int w) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (weekNums)
              SizedBox(
                width: 18,
                child: Semantics(
                  label: 'שבוע ${weekOfYear(firstDay.addDays(w * 7))}',
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('${weekOfYear(firstDay.addDays(w * 7))}',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant)),
                    ),
                  ),
                ),
              ),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _DayCell(
                  date: firstDay.addDays(w * 7 + i),
                  items: itemsForDay(services, firstDay.addDays(w * 7 + i),
                      preloaded: events, includeTasks: false),
                  dim: monthOfInterest != null &&
                      firstDay.addDays(w * 7 + i).month != monthOfInterest,
                  onTap: onTapDay,
                  onDoubleTap: onDoubleTapDay,
                  onLongPress: onLongPressDay,
                ),
              ),
          ],
        );

    return Column(
      children: [
        if (rowHeight == null)
          weekNums
              ? Row(children: [
                  const SizedBox(width: 18),
                  Expanded(child: header)
                ])
              : header
        else
          SizedBox(
              height: weekdayHeaderHeight(context),
              child: weekNums
                  ? Row(children: [
                      const SizedBox(width: 18),
                      Expanded(child: header)
                    ])
                  : header),
        for (var w = 0; w < weeks; w++)
          if (rowHeight == null)
            Expanded(child: row(w))
          else
            SizedBox(height: rowHeight, child: row(w)),
      ],
    );
  }
}

/// ריווח שורות אחיד וצפוף לצ׳יפים בחודש (גופן עברי של iOS מוסיף רווח גדול).
const chipStrut = StrutStyle(
    fontSize: 10,
    height: 1.05,
    forceStrutHeight: true,
    leadingDistribution: TextLeadingDistribution.even);

class _DayCell extends StatelessWidget {
  final CivilDate date;
  final List<DayItem> items;
  final bool dim;
  final void Function(CivilDate) onTap;
  final void Function(CivilDate) onDoubleTap;
  final void Function(CivilDate) onLongPress;

  const _DayCell({
    required this.date,
    required this.items,
    required this.dim,
    required this.onTap,
    required this.onDoubleTap,
    required this.onLongPress,
  });

  // הקשה מיידית בוחרת את היום (בלי השהיית double-tap); הקשה שנייה על אותו יום
  // תוך 350ms פותחת תצוגת יום.
  static CivilDate? _lastTapDate;
  static DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _handleTap() {
    final now = DateTime.now();
    final isDouble = _lastTapDate == date &&
        now.difference(_lastTapAt) < const Duration(milliseconds: 350);
    _lastTapDate = date;
    _lastTapAt = now;
    if (isDouble) {
      onDoubleTap(date);
    } else {
      onTap(date);
    }
  }

  /// התאריך העברי מוצג בכל התאים או באף אחד: נבדק על המקרה הרחב ביותר ("28 כ״ח").
  bool _hebFits(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width / 7) - 10;
    final tp = TextPainter(
      text: const TextSpan(children: [
        TextSpan(
            text: '28',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        TextSpan(text: ' כ״ח', style: TextStyle(fontSize: 9)),
      ]),
      textDirection: TextDirection.rtl,
      textScaler: MediaQuery.textScalerOf(context)
          .clamp(minScaleFactor: 1.0, maxScaleFactor: 1.15),
      maxLines: 1,
    )..layout();
    final fits = tp.width <= width;
    tp.dispose();
    return fits;
  }

  /// אירוע שאפשר להזיז נגרר בלחיצה ארוכה; אחרים מוצגים כרגיל.
  Widget _draggable(BuildContext context, DayItem i, Widget chip) {
    if (i is! EventItem) return chip;
    final cal = CalioScope.of(context).repo.calendar(i.event.calendarId);
    if (!EventActions.canMoveDays(i.event, cal)) return chip;
    return LongPressDraggable<(EventItem, CivilDate)>(
      data: (i, date),
      hapticFeedbackOnStart: true,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 90, child: chip),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: chip),
      child: chip,
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cal = services.calendar;
    final scheme = Theme.of(context).colorScheme;
    final selected = cal.selected == date;
    final isToday = cal.today == date;
    final heb = HebrewDate.fromCivil(date);
    final showHeb = services.settings.showHebrewDate;
    // שבת וחג באדום (כמו בלוח שנה ישראלי ובסמסונג)
    final holy = date.weekday == 6 ||
        ((services.settings.showHebrewDate ||
                services.settings.showShabbatTimes) &&
            services.jewish.holidays.isHolyDay(date));
    final red = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFF8A80)
        : const Color(0xFFD32F2F);
    final fgBase = holy ? red : scheme.onSurface;
    final fg = dim ? fgBase.withValues(alpha: 0.55) : fgBase;
    final eventCount = items.whereType<EventItem>().length;

    final label = StringBuffer(dayLongHe(date));
    if (showHeb) label.write(', ${heb.format(withYear: false)}');
    if (isToday) label.write(', היום');
    if (eventCount > 0) label.write(', $eventCount אירועים');
    final holidayTitles = items.whereType<HolidayItem>().map((h) => h.title);
    if (holidayTitles.isNotEmpty) label.write(', ${holidayTitles.join(', ')}');

    return Semantics(
      label: label.toString(),
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: () => onTap(date),
      onLongPress: () => onLongPress(date),
      child: GestureDetector(
          key: ValueKey('day-${date.iso}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _handleTap(),
          onLongPress: () => onLongPress(date),
          child: DragTarget<(EventItem, CivilDate)>(
            // גרירת אירוע מיום ליום (לחיצה ארוכה על האירוע)
            onWillAcceptWithDetails: (d) => d.data.$2 != date,
            onAcceptWithDetails: (d) {
              final (item, from) = d.data;
              final days = Duration(days: date.fixed - from.fixed);
              EventActions.shift(context, item.event, start: days, end: days);
            },
            builder: (context, candidates, _) => DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: candidates.isNotEmpty
                    ? scheme.primary.withValues(alpha: 0.25)
                    : null,
              ),
              child: Container(
                margin: const EdgeInsets.all(1),
                padding: const EdgeInsets.fromLTRB(2, 3, 2, 2),
                decoration: BoxDecoration(
                  // נבחר = רקע צבוע + מסגרת; היום = מסגרת בלבד (ומספר בצבע הדגשה).
                  color:
                      selected ? scheme.primary.withValues(alpha: 0.18) : null,
                  // רוחב מסגרת קבוע - הבחירה לא משנה את גודל התוכן.
                  border: Border.all(
                    color: selected || isToday
                        ? scheme.primary
                        : scheme.outline.withValues(alpha: 0.15),
                    width: 1.5,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRect(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // מספר ותאריך עברי בשורה אחת, קטנים ומוגבלים בהגדלה (עד פי 1.35)
                      // - יותר מקום לאירועים. התאריך המלא מוקרא בקורא המסך.
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.15,
                        // טקסט אחד: המספר מימין והתאריך העברי אחריו. אם אין מקום -
                        // נחתך התאריך העברי (משמאל), המספר תמיד שלם.
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: '${date.day}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: isToday ? scheme.primary : fg,
                              ),
                            ),
                            if (showHeb && _hebFits(context))
                              TextSpan(
                                text: ' ${gematria(heb.day)}',
                                style: TextStyle(
                                    fontSize: 9,
                                    color: isToday
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant),
                              ),
                          ]),
                          maxLines: 1,
                          softWrap:
                              true, // שורה ראשונה בלבד - תחילת הטקסט תמיד נראית (RTL)
                          overflow: TextOverflow.clip,
                          textDirection: TextDirection.rtl,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Expanded(
                          // צ׳יפים מוגבלים לפי 1.15 בהגדלת טקסט: יותר אירועים נכנסים בתא,
                          // והפרטים המלאים בגודל מלא בסדר היום שמתחת ללוח.
                          child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.15,
                              child: EventTextScale(
                                child: LayoutBuilder(builder: (context, c) {
                                  // גובה צ׳יפ נמדד בפועל (גופן המערכת וגודל הטקסט), לא הערכה.
                                  final scaler =
                                      MediaQuery.textScalerOf(context);
                                  final tp = TextPainter(
                                    text: const TextSpan(
                                        text: 'אב 12',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600)),
                                    strutStyle: chipStrut,
                                    textDirection: TextDirection.rtl,
                                    textScaler: scaler,
                                  )..layout();
                                  final chipH = tp.height +
                                      1; // פס דק (כמו בסמסונג) + שוליים 1
                                  tp.dispose();
                                  final fit =
                                      (c.maxHeight / chipH).floor().clamp(0, 8);
                                  // אם לא הכול נכנס: שורה אחרונה למונה "+N"; בתא צר מאוד - המונה בפינה.
                                  final overflow = items.length > fit;
                                  // כשיש יותר מדי: שורה אחרונה היא "+N" נפרד (לא בתוך צ׳יפ);
                                  // רק בתא שנכנס בו צ׳יפ אחד המונה מצטרף לצ׳יפ.
                                  final take = !overflow
                                      ? items.length
                                      : (fit >= 2 ? fit - 1 : 1);
                                  final visible = items.take(take).toList();
                                  final hidden = items.length - visible.length;
                                  // מקום פנוי בתא מנוצל לשם האירוע: עד 3 שורות לכל צ׳יפ
                                  final lines = hidden > 0 || visible.isEmpty
                                      ? 1
                                      : (fit ~/ visible.length).clamp(1, 3);

                                  return Stack(
                                    children: [
                                      Positioned.fill(
                                        child: SingleChildScrollView(
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              for (final i in visible)
                                                _draggable(
                                                    context,
                                                    i,
                                                    _Chip(
                                                        item: i,
                                                        minHeight: chipH,
                                                        lines: lines,
                                                        suffix: hidden > 0 &&
                                                                fit < 2 &&
                                                                i ==
                                                                    visible.last
                                                            ? ' \u2066+$hidden\u2069'
                                                            : null)),
                                              if (hidden > 0 && fit >= 2)
                                                Container(
                                                  height: chipH - 1,
                                                  padding: const EdgeInsets
                                                      .symmetric(horizontal: 3),
                                                  // צבע ניטרלי משלו - לא נראה כמו אירוע
                                                  decoration: BoxDecoration(
                                                      color: scheme
                                                          .surfaceContainerHighest,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              2)),
                                                  child: Align(
                                                    alignment:
                                                        AlignmentDirectional
                                                            .centerStart,
                                                    child: Text(
                                                      '\u2066+$hidden\u2069 עוד',
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                          fontSize: 10,
                                                          height: 1.15,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: scheme
                                                              .onSurfaceVariant),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                }),
                              ))),
                    ],
                  ),
                ),
              ),
            ),
          )),
    );
  }
}

/// כותרת קצרה לתא החודש (הכותרת המלאה מוקראת ומוצגת בסדר היום).
/// תווית חלופית קצרה כשהרגילה לא נכנסת בתא (במקום לחתוך באמצע מילה).
String? chipShortLabel(DayItem item) {
  // אירוע עם מדבקה: קודם השם, המדבקה רק אם יש מקום
  if (item case EventItem(:final event) when event.sticker != null) {
    return event.title;
  }
  // כותרת שמתחילה באימוג׳י (למשל מאפליקציה אחרת): בלי האימוג׳י כשאין מקום
  if (item case EventItem(:final event)) {
    final m =
        RegExp(r'^[^\p{L}\p{N}]+\s+', unicode: true).firstMatch(event.title);
    if (m != null && m.end < event.title.length) {
      return event.title.substring(m.end);
    }
  }
  if (item case HolidayItem(:final title)) {
    if (title.startsWith('ראש חודש ')) return 'ר״ח';
    if (title.startsWith('חנוכה: נר ')) return 'נר ${title.substring(10)}';
    if (title.startsWith('ספירת העומר: יום ')) return title.substring(17);
  }
  return null;
}

String chipLabel(DayItem item) {
  switch (item) {
    case HolidayItem(:final title):
      if (title.startsWith('ראש חודש ')) return 'ר״ח ${title.substring(9)}';
      if (title.startsWith('חנוכה: נר ')) return 'חנוכה ${title.substring(10)}';
      if (title.startsWith('פרשת ')) return title.substring(5);
      if (title.startsWith('ספירת העומר: יום '))
        return 'עומר ${title.substring(17)}';
      if (title.startsWith('דף יומי: ')) return title.substring(9);
      return title;
    case ShabbatItem(:final time):
      return hhmm(time.time);
    default:
      return itemTitle(item);
  }
}

class _Chip extends StatelessWidget {
  final DayItem item;
  final double minHeight;
  final String? suffix;
  final int lines;
  const _Chip(
      {required this.item,
      required this.minHeight,
      this.suffix,
      this.lines = 1});

  /// התווית המלאה אם נכנסת, אחרת החלופה הקצרה (אם יש).
  String _fit(BuildContext context, double width) {
    final full = chipLabel(item);
    final short = chipShortLabel(item);
    if (short == null) return full;
    final tp = TextPainter(
      // אותו סגנון כמו בתצוגה (כולל גופן ברירת המחדל), כדי שהמדידה תהיה מדויקת
      text: TextSpan(
          text: full,
          style: DefaultTextStyle.of(context).style.merge(const TextStyle(
              fontSize: 10, height: 1.15, fontWeight: FontWeight.w600))),
      textDirection: TextDirection.rtl,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = tp.width <= (width - 1) * lines * 0.9;
    tp.dispose();
    return fits ? full : short;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // צ׳יפים מלאים בצבע עם טקסט כהה (ניגודיות 4.5:1 לפחות לכל צבעי הפלטה).
    final Color bg = switch (item) {
      EventItem e =>
        tunedColor(e.color, CalioScope.of(context).settings.colorIntensity),
      HolidayItem h => CategoryColors.holiday(h.category),
      ShabbatItem s => CategoryColors.shabbat(s.time.kind),
      TaskItem _ => scheme.surfaceContainerHighest,
    };
    final Color fg =
        item is TaskItem ? scheme.onSurface : CategoryColors.chipText;
    final scaler = MediaQuery.textScalerOf(context);
    final icon = switch (item) {
      ShabbatItem s => s.time.kind == ShabbatTimeKind.havdalah
          ? HavdalahStarsIcon(size: scaler.scale(10), color: fg)
          : ShabbatCandlesIcon(size: scaler.scale(10), color: fg),
      _ => null,
    };
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      margin: const EdgeInsets.only(bottom: 1),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(2)),
      clipBehavior: Clip.hardEdge,
      child: LayoutBuilder(
          builder: (context, c) => Row(
                children: [
                  if (item case EventItem(:final event) when event.tentative)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 2),
                      child:
                          DashedBar(color: fg, width: 2, height: minHeight - 2),
                    ),
                  // סמל רק כשיש מקום גם לשעה המלאה
                  if (icon != null && c.maxWidth >= scaler.scale(10) * 4.6) ...[
                    icon,
                    const SizedBox(width: 1)
                  ],
                  Expanded(
                    child: item is ShabbatItem
                        // שעה תמיד שלמה: מוקטנת מעט במקום להיחתך
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(chipLabel(item),
                                maxLines: 1,
                                style: const TextStyle(
                                        fontSize: 10,
                                        height: 1.15,
                                        fontWeight: FontWeight.w600)
                                    .copyWith(color: fg)),
                          )
                        : Text(
                            _fit(
                                context,
                                c.maxWidth -
                                    (suffix == null
                                        ? 0
                                        : scaler.scale(10) * 2.2)),
                            // שורה אחת לכל צ׳יפ - גובה צפוי, בלי צ׳יפ חתוך בתחתית התא
                            // כמה שורות שיש מקום בתא; תחילת הטקסט תמיד נראית (RTL)
                            softWrap: true,
                            maxLines: lines,
                            // ריווח שורות צפוף - בלי רווח גדול בשבירת שורה
                            strutStyle: chipStrut,
                            overflow: TextOverflow.clip,
                            textAlign: TextAlign.start,
                            style: const TextStyle(
                                    fontSize: 10,
                                    height: 1.15,
                                    fontWeight: FontWeight.w600)
                                .copyWith(color: fg),
                          ),
                  ),
                  if (item case EventItem(:final event)
                      when event.categories.isNotEmpty && c.maxWidth >= 44)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 1),
                      child: CategoryDots(colors: [
                        for (final k
                            in categoriesOf(CalioScope.of(context), event))
                          Color(k.color)
                      ], size: 5, outline: fg),
                    ),
                  if (suffix != null)
                    Flexible(
                      child: Text(suffix!,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                              fontSize: 10,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              color: fg)),
                    ),
                ],
              )),
    );
  }
}
