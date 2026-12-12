import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/category_colors.dart';
import '../../app/format.dart';
import '../../app/services.dart';
import '../../app/settings.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../widgets/digit_ink.dart';
import '../../widgets/event_map.dart';
import '../../widgets/event_marks.dart';
import 'day_items.dart';
import 'stickers.dart';
import 'event_actions.dart';

/// מספר השבוע בשנה (שבוע מתחיל ביום ראשון; שבוע 1 = השבוע של 1 בינואר).
int weekOfYear(CivilDate d) {
  final ws = d.addDays(-d.weekday);
  final ref = ws.addDays(6); // השבת של אותו שבוע קובעת את השנה
  final jan1 = CivilDate(ref.year, 1, 1);
  final firstWeek = jan1.addDays(-jan1.weekday);
  return (ws.fixed - firstWeek.fixed) ~/ 7 + 1;
}

/// תחילת השבוע של תאריך (לפי היום הראשון בשבוע מההגדרות; ברירת מחדל ראשון).
CivilDate weekStart(CivilDate d) =>
    d.addDays(-((d.weekday - firstWeekday) % 7));

/// גובה שורת שמות הימים (שורה אחת, כולל ריפוד).
double weekdayHeaderHeight(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(11) * 1.4 + 4;

/// כמה שבועות יש בחודש (4-6) - מוצגים רק הם, כמו בסמסונג.
int weeksInMonth(int year, int month) {
  final first = CivilDate(year, month, 1);
  final days = DateTime.utc(year, month + 1, 0).day;
  return ((first.weekday + days) / 7).ceil();
}

/// גריד שבועות. ראשון מימין ושבת משמאל - נובע מ-Directionality RTL של Row.
final Map<String, List<CalEvent>> _eventsCache = {};

class WeeksGrid extends StatelessWidget {
  final CivilDate firstDay; // תמיד יום ראשון
  final int weeks;
  final int? monthOfInterest; // ימים מחוץ לחודש מעומעמים
  final void Function(CivilDate) onTapDay;
  final void Function(CivilDate) onDoubleTapDay;
  final void Function(CivilDate) onLongPressDay;

  /// null = שורות מתרחבות לגובה הזמין; אחרת גובה קבוע לשורה (טקסט מוגדל).
  final double? rowHeight;

  /// בזמן גרירת גובה החודש: התוכן של כל שורה נבנה ונפרס פעם אחת לפי הגובה
  /// שבתחילת הגרירה - רק גובה השורה זז (חלק, בלי קפיצות של צ׳יפים בכל פיקסל).
  /// כשמשחררים, התוכן נפרס מחדש לגובה הסופי.
  final double? frozenRowHeight;

  static final _frozenRows = <String, Widget>{};

  const WeeksGrid({
    super.key,
    required this.firstDay,
    required this.weeks,
    this.monthOfInterest,
    required this.onTapDay,
    required this.onDoubleTapDay,
    required this.onLongPressDay,
    this.rowHeight,
    this.frozenRowHeight,
  });

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    // מטמון: בגרירת גובה החודש הלוח נבנה מחדש בכל פיקסל - בלי שאילתה למסד
    // הנתונים בכל פעם (רק כשמשהו השתנה)
    final cacheKey =
        '${firstDay.iso}|$weeks|${services.repo.changeCount}|${identityHashCode(services.repo)}';
    final events = _eventsCache[cacheKey] ??= services.repo.eventsInRange(
      firstDay,
      firstDay.addDays(weeks * 7),
    );
    if (_eventsCache.length > 8) {
      _eventsCache.remove(_eventsCache.keys.first);
    }
    final header = Row(
      key: const ValueKey('weekday-header'),
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Semantics(
              label: 'יום ${weekdayNamesHe[weekdayAt(i)]}',
              excludeSemantics: true,
              child: Padding(
                // שורה נמוכה (כמו בסמסונג) - יותר מקום לתאים
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  weekdayLettersHe[weekdayAt(i)],
                  key: ValueKey('weekday-$i'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    final weekNums = services.settings.showWeekNumbers;

    // רשת כמו בסמסונג: רק קו אופקי דק בין שבועות, בלי מסגרת סביב כל תא
    Widget row(int w) {
      final ws = firstDay.addDays(w * 7);
      final dayItems = [
        for (var i = 0; i < 7; i++)
          itemsForDay(services, ws.addDays(i), preloaded: events),
      ];
      // אירועים רב-יומיים: פס אחד רציף לאורך הימים (כמו בסמסונג ובגוגל)
      String key(CalEvent e) =>
          '${e.id}@${e.allDay ? e.startDate!.iso : e.startUtc!.toIso8601String()}';
      final spanItems = <String, EventItem>{};
      final cols = <String, List<int>>{};
      for (var i = 0; i < 7; i++) {
        for (final it in dayItems[i].whereType<EventItem>()) {
          if (multiDayPosition(it.event, ws.addDays(i)) == null) continue;
          final k = key(it.event);
          spanItems.putIfAbsent(k, () => it);
          (cols[k] ??= []).add(i);
        }
      }
      // שורות (lanes): לכל היותר 2; השאר מוצגים כצ׳יפים רגילים
      final laneEnds = <int>[];
      final spans = <(EventItem, int, int, int)>[];
      final order = cols.keys.toList()
        ..sort((a, b) {
          final c = cols[a]!.first.compareTo(cols[b]!.first);
          return c != 0 ? c : cols[b]!.length.compareTo(cols[a]!.length);
        });
      for (final k in order) {
        final c = cols[k]!;
        final from = c.first, to = c.last;
        var lane = laneEnds.indexWhere((end) => end < from);
        if (lane == -1 && laneEnds.length < 2) {
          laneEnds.add(-1);
          lane = laneEnds.length - 1;
        }
        if (lane == -1) continue;
        laneEnds[lane] = to;
        spans.add((spanItems[k]!, from, to, lane));
      }
      final spanKeys = {for (final s in spans) key(s.$1.event)};
      final cellsRow = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: scheme.outline.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
        ),
        child: Row(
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
                      child: Text(
                        '${weekOfYear(firstDay.addDays(w * 7))}',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _DayCell(
                  date: firstDay.addDays(w * 7 + i),
                  items: [
                    for (final it in dayItems[i])
                      if (!(it is EventItem &&
                          spanKeys.contains(key(it.event))))
                        it,
                  ],
                  // רק השורות של פסים שעוברים ביום הזה - יום בלי פס מציג את
                  // האירועים שלו מיד מתחת למספר (לא ממתין לפס של יום אחר)
                  reservedLanes: spans
                      .where((sp) => i >= sp.$2 && i <= sp.$3)
                      .fold(0, (m, sp) => math.max(m, sp.$4 + 1)),
                  spanLanes: {
                    for (final s in spans)
                      if (i >= s.$2 && i <= s.$3) s.$4: s.$1,
                  },
                  spanLabels: [
                    for (final s in spans)
                      if (i >= s.$2 && i <= s.$3)
                        if (multiDayPosition(s.$1.event, ws.addDays(i))
                            case (
                              final a,
                              final n,
                            ))
                          '${s.$1.displayTitle}, יום $a מתוך $n',
                  ],
                  dim: monthOfInterest != null &&
                      firstDay.addDays(w * 7 + i).month != monthOfInterest,
                  onTap: onTapDay,
                  onDoubleTap: onDoubleTapDay,
                  onLongPress: onLongPressDay,
                ),
              ),
          ],
        ),
      );
      if (spans.isEmpty) return cellsRow;
      return Stack(
        children: [
          cellsRow,
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final lead = weekNums ? 18.0 : 0.0;
                    final cellW = (c.maxWidth - lead) / 7;
                    return MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.15,
                      child: ValueListenableBuilder<int>(
                        valueListenable: DigitInk.ready,
                        builder: (context, _, __) {
                          // אותה שורת מספר כמו בתא (גובה = קוטר עיגול היום)
                          final numH = DayNumberMetrics.of(context).rowH;
                          return EventTextScale(
                            child: Builder(
                              builder: (context) {
                                final tp = TextPainter(
                                  text: const TextSpan(
                                    text: 'אב 12',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      fontFamily: chipFont,
                                      letterSpacing: chipLetterSpacing,
                                      fontVariations: chipFontVariations,
                                    ),
                                  ),
                                  strutStyle: chipStrut,
                                  textDirection: TextDirection.rtl,
                                  textScaler: MediaQuery.textScalerOf(context),
                                )..layout();
                                final chipH = tp.height + 1;
                                tp.dispose();
                                return Stack(
                                  children: [
                                    for (final s in spans)
                                      PositionedDirectional(
                                        start: lead + s.$2 * cellW + 1.5,
                                        width: (s.$3 - s.$2 + 1) * cellW - 3,
                                        // כמו בתא: ריפוד עליון 3, המספר, רווח 2 - הפס באותו
                                        // גובה כמו השורה ששמורה לו בתא (בלי רווח מתחתיו)
                                        top: 3 + numH + 2 + s.$4 * chipH,
                                        height: chipH,
                                        child: _Chip(
                                          item: s.$1,
                                          minHeight: chipH,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      );
    }

    // שוליים דקים בצדדים - מסגרת היום הנבחר לא נחתכת בקצה המסך
    // שורה קפואה: אותו אובייקט בכל פריים (לא נבנית ולא נפרסת מחדש)
    Widget frozen(int w) {
      final k = '$cacheKey|$w|${frozenRowHeight!.toStringAsFixed(1)}|'
          '${services.calendar.selected.iso}|${services.calendar.today.iso}|'
          '${MediaQuery.textScalerOf(context).scale(100)}';
      if (!_frozenRows.containsKey(k) && _frozenRows.length > 24) {
        _frozenRows.clear();
      }
      return _frozenRows[k] ??= ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: frozenRowHeight,
          maxHeight: frozenRowHeight,
          child: row(w),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Column(
        children: [
          if (rowHeight == null)
            weekNums
                ? Row(
                    children: [
                      const SizedBox(width: 18),
                      Expanded(child: header),
                    ],
                  )
                : header
          else
            SizedBox(
              height: weekdayHeaderHeight(context),
              child: weekNums
                  ? Row(
                      children: [
                        const SizedBox(width: 18),
                        Expanded(child: header),
                      ],
                    )
                  : header,
            ),
          for (var w = 0; w < weeks; w++)
            if (rowHeight == null && frozenRowHeight != null)
              Expanded(child: frozen(w))
            else if (rowHeight == null)
              Expanded(child: row(w))
            else
              SizedBox(height: rowHeight, child: row(w)),
        ],
      ),
    );
  }
}

/// גופן הצ׳יפים: Assistant - צר יותר מגופן המערכת באותו גודל (כמו
/// הגרסה הצרה בסמסונג), כך שיותר מילים נכנסות שלמות.
const chipFont = 'Assistant';
const chipFontVariations = [FontVariation('wght', 550)];

/// ריווח אותיות מעט צפוף בצ׳יפים: 2-3 פיקסלים יותר לכל שם ("חנוכה ד׳" בשורה אחת)
const chipLetterSpacing = -0.3;

/// שורת מספר היום צמודה לקו העליון (בלי רווח של הגופן העברי מעל המספר).
/// הרווח בין המספר לתאריך העברי: רווח רחב (en space) - קצת יותר מרווח רגיל.
const hebGap = '\u2002';

const dayNumberStrut = StrutStyle(
  fontSize: 12,
  height: 1.0,
  forceStrutHeight: true,
  leadingDistribution: TextLeadingDistribution.even,
);

/// ריווח שורות אחיד וצפוף לצ׳יפים בחודש (גופן עברי של iOS מוסיף רווח גדול).
const chipStrut = StrutStyle(
  fontSize: 10,
  height: 0.9,
  forceStrutHeight: true,
  leadingDistribution: TextLeadingDistribution.even,
);

class _DayCell extends StatelessWidget {
  final CivilDate date;
  final List<DayItem> items;
  final bool dim;
  final void Function(CivilDate) onTap;
  final void Function(CivilDate) onDoubleTap;
  final void Function(CivilDate) onLongPress;

  /// שורות עליונות שמוקצות לפסים של אירועים רב-יומיים (מצוירים מעל השבוע).
  final int reservedLanes;

  /// פס של אירוע רב-יומי שעובר ביום הזה, לפי שורה: הפס עצמו מצויר מעל
  /// השבוע (בלי מגע), וכאן יש לו "ידית" שקופה בכל יום - לחיצה ארוכה עליה
  /// גוררת את האירוע (כמו צ׳יפ רגיל)
  final Map<int, EventItem> spanLanes;

  /// כותרות האירועים הרב-יומיים ביום הזה, לקורא המסך.
  final List<String> spanLabels;

  const _DayCell({
    required this.date,
    required this.items,
    this.reservedLanes = 0,
    this.spanLanes = const {},
    this.spanLabels = const [],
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
  /// המספר והתאריך העברי נכנסים יחד בשורה? (מדידה עם אותם גדלים כמו בתצוגה)
  /// רוחב הרווח + התאריך העברי, באותו גופן וגודל כמו בתא.
  /// רוחב שורת המספר של היום בדיוק כמו בתא: מקום לעיגול + רווח + עברי.
  double _todayRowWidth(BuildContext context, double todayD, double fontPx,
      String heb, String gap, TextScaler scaler) {
    final tp = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: SizedBox(width: todayD, height: fontPx),
          ),
          TextSpan(text: '$gap$heb', style: const TextStyle(fontSize: 9)),
        ],
      ),
      strutStyle: dayNumberStrut,
      textDirection: TextDirection.rtl,
      textScaler: scaler,
      maxLines: 1,
    );
    tp.setPlaceholderDimensions([
      PlaceholderDimensions(
        size: Size(todayD, fontPx),
        alignment: PlaceholderAlignment.middle,
      ),
    ]);
    tp.layout();
    final w = tp.maxIntrinsicWidth;
    tp.dispose();
    return w + 0.5;
  }

  double _hebWidth(BuildContext context, String heb,
      [String gap = hebGap, TextScaler? scaler]) {
    final tp = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context)
            .style
            .merge(const TextStyle(fontSize: 9)),
        text: '$gap$heb',
      ),
      textDirection: TextDirection.rtl,
      textScaler: scaler ?? MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w + 1;
  }

  bool _hebFits(
    BuildContext context,
    double width,
    String day,
    String heb,
    bool today, [
    String gap = hebGap,
  ]) {
    // נמדד בגופן האמיתי של התא (לא ברירת המחדל של TextPainter)
    final base = DefaultTextStyle.of(context).style;
    final tp = TextPainter(
      text: TextSpan(
        style: base,
        children: [
          TextSpan(
            text: day,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          TextSpan(text: '$gap$heb', style: const TextStyle(fontSize: 9)),
        ],
      ),
      textDirection: TextDirection.rtl,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // היום: המספר בעיגול - העיגול רחב מהספרות
    var extra = 0.0;
    if (today) {
      final dayTp = TextPainter(
        text: TextSpan(
          text: day,
          style: base.merge(
            const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),
        textDirection: TextDirection.rtl,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      extra = math.max(0, DayNumberMetrics.of(context).d - dayTp.width);
      dayTp.dispose();
    }
    final fits = tp.width + extra <= width;
    tp.dispose();
    return fits;
  }

  /// גובה צ׳יפ אירוע, נמדד בגופן ובהגדלה של התא.
  static double _chipHeight(TextScaler scaler) {
    final tp = TextPainter(
      text: const TextSpan(
        text: 'אב 12',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          fontFamily: chipFont,
          letterSpacing: chipLetterSpacing,
          fontVariations: chipFontVariations,
        ),
      ),
      strutStyle: chipStrut,
      textDirection: TextDirection.rtl,
      textScaler: scaler,
    )..layout();
    final h = tp.height + 1; // פס דק (כמו בסמסונג) + שוליים 1
    tp.dispose();
    return h;
  }

  /// כמה אירועים נכנסים בגובה [h] (אותו חישוב בשורת המספר ובאזור האירועים).
  int _fitChips(TextScaler scaler, double h) {
    final chipH = _chipHeight(scaler);
    return ((h - reservedLanes * chipH) / chipH).floor().clamp(0, 8).toInt();
  }

  /// רוחב תגית "+N" בשורת המספר.
  double _moreWidth(BuildContext context, int n, double hPad,
      [TextScaler? scaler]) {
    final tp = TextPainter(
      text: TextSpan(
        text: '\u2066+$n\u2069',
        style: DefaultTextStyle.of(context).style.merge(
              const TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
            ),
      ),
      textDirection: TextDirection.rtl,
      textScaler: scaler ?? MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = tp.width + 2 * hPad;
    tp.dispose();
    return w;
  }

  /// אירוע שאפשר להזיז נגרר בלחיצה ארוכה; אחרים מוצגים כרגיל.
  Widget _draggable(
    BuildContext context,
    DayItem i,
    Widget chip, {
    Widget? feedback,
  }) {
    // פריט שאי אפשר להזיז: לחיצה ארוכה מסבירה למה (במקום תפריט היום,
    // שנראה כמו תקלה)
    Widget fixed(String why) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () {
            final m = ScaffoldMessenger.of(context);
            m.hideCurrentSnackBar();
            m.showSnackBar(
              SnackBar(
                  content: Text(why), duration: const Duration(seconds: 3)),
            );
          },
          child: chip,
        );
    if (i is HolidayItem || i is ShabbatItem) {
      return fixed('מועד - התאריך קבוע, אי אפשר להזיז');
    }
    if (i is! EventItem) return chip;
    final cal = CalioScope.of(context).repo.calendar(i.event.calendarId);
    if (isBirthdayCalendar(cal)) {
      return fixed('יום הולדת - התאריך נקבע לפי איש הקשר');
    }
    if (!EventActions.canMoveDays(i.event, cal)) {
      return fixed(
        'היומן "${cal?.displayName ?? ''}" לקריאה בלבד - אי אפשר להזיז',
      );
    }
    return LongPressDraggable<(EventItem, CivilDate)>(
      data: (i, date),
      hapticFeedbackOnStart: true,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 90, child: feedback ?? chip),
      ),
      childWhenDragging:
          feedback != null ? chip : Opacity(opacity: 0.35, child: chip),
      child: chip,
    );
  }

  // כשמדידת הדיו של הספרות מסתיימת - שורת המספר מתעדכנת בכל התאים יחד
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: DigitInk.ready,
        builder: (c, _, __) => _build(c),
      );

  Widget _build(BuildContext context) {
    // גובה שורת המספר (בהגדלה המוגבלת שלה, 1.15) - ל"+N" שעולה אליה
    final numRowH = DayNumberMetrics.of(
      context,
      scaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
    ).rowH;
    final services = CalioScope.of(context);
    final cal = services.calendar;
    final scheme = Theme.of(context).colorScheme;
    final selected = cal.selected == date;
    final isToday = cal.today == date;
    final heb = HebrewDate.fromCivil(date);
    final showHeb = services.settings.showHebrewDate;
    final fg =
        dim ? scheme.onSurfaceVariant.withValues(alpha: 0.6) : scheme.onSurface;
    final eventCount = items.whereType<EventItem>().length;

    final label = StringBuffer(dayLongHe(date));
    if (showHeb) label.write(', ${heb.format(withYear: false)}');
    if (isToday) label.write(', היום');
    final daySticker = dayStickerOf(services.repo, date);
    if (daySticker != null) {
      label.write(
        ', מדבקה ${splitStickers(daySticker).map(stickerName).join(' ו')}',
      );
    }
    if (eventCount + spanLabels.length > 0) {
      label.write(', ${eventCount + spanLabels.length} אירועים');
    }
    for (final t in spanLabels) {
      label.write(', $t');
    }
    final holidayTitles = items.whereType<HolidayItem>().map((h) => h.title);
    if (holidayTitles.isNotEmpty) label.write(', ${holidayTitles.join(', ')}');

    return Semantics(
      label: label.toString(),
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: () => onTap(date),
      onLongPress: () => onLongPress(date),
      // משימות ביום: סימון "בוצע" גם מ-VoiceOver (תיבת הסימון בתא קטנה מדי)
      customSemanticsActions: {
        for (final t in items.whereType<TaskItem>())
          CustomSemanticsAction(
            label: t.upcoming != null
                ? 'סימון בוצע מראש: ${t.task.title}'
                : t.task.done
                    ? 'ביטול סימון: ${t.task.title}'
                    : 'סימון בוצע: ${t.task.title}',
          ): () => toggleTaskItem(services, t),
      },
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
              // היום: עוד רווח קטן למעלה, כדי שכדור המספר לא יכסה את מסגרת הבחירה
              // לפחות כרוחב המסגרת (1) - שום דבר לא נמרח על מסגרת הבחירה
              padding:
                  // היום והנבחר: רווח ברור בין עיגול המספר למסגרת (לא נוגע בה)
                  EdgeInsetsDirectional.fromSTEB(
                // אותו רווח בכל התאים: המספר של היום באותו גובה כמו
                // של שאר הימים, ושום דבר לא זז בלחיצה
                // 3 מימין ומלמעלה: כדור המספר של היום לא נוגע במסגרת
                // המעוגלת (רדיוס 8 = 3 + רדיוס הכדור 5, פינות מקבילות)
                3,
                3,
                1,
                1,
              ),
              decoration: BoxDecoration(
                // נבחר = רקע צבוע + מסגרת; היום = מסגרת בלבד (ומספר בצבע הדגשה).
                color: selected ? scheme.primary.withValues(alpha: 0.18) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              // המסגרת מצוירת מעל התוכן: אירוע בתחתית התא לא "חותך" את הפינות המעוגלות
              foregroundDecoration: BoxDecoration(
                // רוחב מסגרת קבוע - הבחירה לא משנה את גודל התוכן.
                border: Border.all(
                  color: selected ? scheme.primary : Colors.transparent,
                  // 1 כמו בסמסונג (month_select_mark_stroke = 1dp)
                  width: 1,
                  strokeAlign: BorderSide.strokeAlignInside,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              // התוכן נחתך בפינות המעוגלות של התא (לא בפינה ישרה מעבר למסגרת)
              // רדיוס קונצנטרי למסגרת: 8 פחות הריפוד (3) = 5. רדיוס 7 בתוך הריפוד
              // חתך את עיגול היום (רדיוס 6) בפינה - "קו שטוח" למעלה
              child: LayoutBuilder(builder: (context, oc) {
                // כמה אירועים לא נכנסים ("+N") - ידוע כבר בשורת המספר, כדי
                // שהתאריך העברי והתגית יסתדרו בה יחד (לא אחד מעל השני)
                final clamped = MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.15);
                final ef = services.settings.eventTextSize;
                final chipScaler = ef == 1.0
                    ? clamped
                    : TextScaler.linear(clamped.scale(10) / 10 * ef);
                final int hiddenN = oc.maxHeight.isFinite
                    ? items.length -
                        math.min(
                            items.length,
                            _fitChips(
                                chipScaler,
                                oc.maxHeight -
                                    numRowH -
                                    2 -
                                    (daySticker != null
                                        ? 4 +
                                            (splitStickers(daySticker).length >
                                                    1
                                                ? 22
                                                : 24)
                                        : 0)))
                    : 0;
                // היום: עיגול רחב + עברי + "+N" לא נכנסים בשורה - "+N" יורד
                // לשורה האחרונה בתא (רק בתא של היום), והעברי נשאר ליד העיגול
                final moreDown = isToday &&
                    showHeb &&
                    hiddenN > 0 &&
                    oc.maxWidth.isFinite &&
                    _todayRowWidth(
                              context,
                              DayNumberMetrics.of(context, scaler: clamped)
                                  .dFor(date.day),
                              clamped.scale(12),
                              gematria(heb.day),
                              '\u200A',
                              clamped,
                            ) +
                            _moreWidth(context, hiddenN, 0, clamped) +
                            1 >
                        oc.maxWidth;
                final hiddenRow = moreDown ? 0 : hiddenN;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // מספר ותאריך עברי בשורה אחת, קטנים ומוגבלים בהגדלה (עד פי 1.35)
                      // - יותר מקום לאירועים. התאריך המלא מוקרא בקורא המסך.
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.15,
                        // טקסט אחד: המספר מימין והתאריך העברי אחריו. אם אין מקום -
                        // נחתך התאריך העברי (משמאל), המספר תמיד שלם.
                        // הבדיקה אם יש מקום - לפי הרוחב האמיתי של התא
                        child: LayoutBuilder(
                          builder: (context, hc) {
                            final m = DayNumberMetrics.of(context);
                            // היום: הקוטר לפי המספר עצמו; התאריך העברי תמיד
                            // באותה שורה - אם צפוף, הרווח לפניו צר יותר
                            final todayD = m.dFor(date.day);
                            final hebText = gematria(heb.day);
                            // "+N" בקצה השורה: המקום שלו נשמר, והתאריך העברי
                            // נשאר ליד המספר. כשצפוף - קודם רווח צר לפני
                            // העברי, ואז ריפוד צר יותר בתגית.
                            var gap = hebGap;
                            const morePad = 0.0;
                            var moreGap = 2.0;
                            double reserve() => hiddenRow > 0
                                ? _moreWidth(context, hiddenRow, morePad) +
                                    moreGap
                                : 0;
                            bool fits() => isToday
                                ? _todayRowWidth(
                                          context,
                                          todayD,
                                          m.fontPx,
                                          hebText,
                                          gap,
                                          MediaQuery.textScalerOf(context),
                                        ) +
                                        reserve() <=
                                    hc.maxWidth
                                : _hebFits(
                                    context,
                                    hc.maxWidth - reserve(),
                                    '${date.day}',
                                    hebText,
                                    false,
                                    gap,
                                  );
                            var hebOk = !showHeb || fits();
                            if (showHeb && !hebOk) {
                              gap = '\u2009';
                              hebOk = fits();
                            }
                            // עדיין צפוף (היום, מספר רחב ו"+N"): רווח שערה -
                            // שולי העיגול כבר מפרידים בין המספר לעברי
                            if (showHeb && !hebOk) {
                              gap = '\u200A';
                              moreGap = 1;
                              hebOk = fits();
                            }
                            return SizedBox(
                              height: m.rowH,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  PositionedDirectional(
                                    start: 0,
                                    end: reserve(),
                                    top: m.textTop,
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          // היום: המספר בתוך מלבן מעוגל (כמו בסמסונג), לא מסגרת סביב התא
                                          if (isToday)
                                            WidgetSpan(
                                              alignment:
                                                  PlaceholderAlignment.middle,
                                              // מקום שמור; העיגול מצויר מעל השורה (Stack)
                                              // - בתוך הטקסט הוא נחתך לגובה השורה
                                              child: SizedBox(
                                                width: todayD,
                                                height: m.fontPx,
                                              ),
                                            )
                                          else
                                            TextSpan(
                                              text: '${date.day}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: fg,
                                              ),
                                            ),
                                          // היום - תמיד; בשאר הימים - כשנכנס
                                          if (showHeb && (isToday || hebOk))
                                            TextSpan(
                                              text: '$gap${gematria(heb.day)}',
                                              style: TextStyle(
                                                fontSize: 9,
                                                color: isToday
                                                    ? scheme.primary
                                                    : scheme.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                      maxLines: 1,
                                      strutStyle: dayNumberStrut,
                                      // היום: לא נשבר לשורה שנייה (שם הוא מוסתר) -
                                      // התאריך העברי נשאר בשורה; בשאר הימים -
                                      // שורה ראשונה בלבד, תחילת הטקסט תמיד נראית
                                      softWrap: !isToday,
                                      overflow: TextOverflow.clip,
                                      textDirection: TextDirection.rtl,
                                    ),
                                  ),
                                  if (isToday)
                                    PositionedDirectional(
                                      start: 0,
                                      top: 0,
                                      child: TodayCircle(
                                        day: date.day,
                                        diameter: todayD,
                                        color: scheme.primary,
                                        textColor: scheme.onPrimary,
                                      ),
                                    ),
                                  // "+N" בקצה השורה, במקום ששמור לו
                                  if (hiddenRow > 0)
                                    PositionedDirectional(
                                      end: 1,
                                      // כמו קודם: נקודה מתחת לראש השורה
                                      top: 1,
                                      height: m.rowH,
                                      // תגית נפרדת, כדי ש"+1" לא ייקרא יחד עם המספר ("+128")
                                      // בלי רקע (בחירת אליאור) - כך העברי
                                      // נכנס לידו גם בטקסט מוגדל
                                      child: Center(
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: morePad,
                                          ),
                                          child: Text(
                                            '\u2066+$hiddenRow\u2069',
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      // רווח שווה מעל ומתחת לכדור המספר של היום (לא צמוד לאירוע הראשון)
                      const SizedBox(height: 2),
                      Expanded(
                        // צ׳יפים מוגבלים לפי 1.15 בהגדלת טקסט: יותר אירועים נכנסים בתא,
                        // והפרטים המלאים בגודל מלא בסדר היום שמתחת ללוח.
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.15,
                          child: EventTextScale(
                            child: LayoutBuilder(
                              builder: (context, c) {
                                // גובה צ׳יפ נמדד בפועל (גופן המערכת וגודל הטקסט), לא הערכה.
                                final scaler = MediaQuery.textScalerOf(context);
                                final chipH = _chipHeight(scaler);
                                final fit = _fitChips(scaler, c.maxHeight);
                                // כל השורות לאירועים; "+N" ליד מספר היום (לא תופס שורה).
                                // "+N" שירד לשורה האחרונה (היום, צפוף) תופס שורה
                                final take = math.min(items.length,
                                    moreDown ? math.max(0, fit - 1) : fit);
                                final visible = items.take(take).toList();
                                final hidden = items.length - visible.length;
                                assert(() {
                                  if (!moreDown && hidden != hiddenN) {
                                    debugPrint(
                                        'HIDDEN-MISMATCH ${date.iso} $hidden $hiddenN');
                                  }
                                  return true;
                                }());
                                // מקום פנוי בתא מנוצל לשם האירוע: כל השורות הפנויות (עד 8)
                                // השורות הפנויות מחולקות לפי הצורך: אירוע עם שם ארוך מקבל
                                // יותר, ולא כל אירוע אותו מספר (כמו בסמסונג).
                                final lineStyle =
                                    DefaultTextStyle.of(context).style.merge(
                                          const TextStyle(
                                            fontSize: 10,
                                            height: 1.15,
                                            fontWeight: FontWeight.w500,
                                            fontFamily: chipFont,
                                            letterSpacing: chipLetterSpacing,
                                            fontVariations: chipFontVariations,
                                          ),
                                        );
                                int need(DayItem i) {
                                  final t = chipLabel(i);
                                  final n = i is ShabbatItem
                                      ? wrapWordLines(
                                          i.time.title,
                                          lineStyle,
                                          c.maxWidth - 3,
                                          scaler,
                                          7,
                                        ).length
                                      : wrapWordLines(
                                          keepWordsWhole(t),
                                          lineStyle,
                                          c.maxWidth - 3,
                                          scaler,
                                          8,
                                        ).length;
                                  final hasDetail = i is ShabbatItem ||
                                      (i is EventItem &&
                                          !isBirthdayCalendar(i.calendar) &&
                                          (!i.event.allDay ||
                                              (i.event.location
                                                      ?.trim()
                                                      .isNotEmpty ??
                                                  false)));
                                  return (n + (hasDetail ? 1 : 0)).clamp(1, 8);
                                }

                                final alloc = {for (final i in visible) i: 1};
                                // בחירה בהגדרות: שורה אחת לכל אירוע (כמו בסמסונג, ברירת מחדל)
                                // או שם מלא בכמה שורות כשיש מקום בתא
                                // שורה אחת - אלא אם הלוח מורחב ויש מקום
                                // (6 שורות ומעלה בתא): אז השם המלא
                                if ((!CalioScope.of(context)
                                            .settings
                                            .monthOneLine ||
                                        fit >= 6) &&
                                    hidden == 0 &&
                                    visible.isNotEmpty) {
                                  final needs = {
                                    for (final i in visible) i: need(i),
                                  };
                                  var spare = fit - visible.length;
                                  var gave = true;
                                  while (spare > 0 && gave) {
                                    gave = false;
                                    for (final i in visible) {
                                      if (spare == 0) break;
                                      if (alloc[i]! < needs[i]!) {
                                        alloc[i] = alloc[i]! + 1;
                                        spare--;
                                        gave = true;
                                      }
                                    }
                                  }
                                }

                                // חג ששמו לא נכנס בשורה אחת ואין לו קיצור טבעי
                                // ("תענית אסתר", "הושענא רבה"): שתי שורות כשיש מקום
                                // בתא - במקום שם חתוך
                                if (hidden == 0) {
                                  var spare = fit -
                                      alloc.values.fold(0, (a, b) => a + b);
                                  bool oneLine(String t) {
                                    final tp = TextPainter(
                                      text: TextSpan(text: t, style: lineStyle),
                                      textDirection: TextDirection.rtl,
                                      textScaler: scaler,
                                      maxLines: 1,
                                    )..layout();
                                    final ok = tp.width <= c.maxWidth - 4;
                                    tp.dispose();
                                    return ok;
                                  }

                                  for (final i in visible) {
                                    if (spare <= 0) break;
                                    if (i is! HolidayItem || alloc[i] != 1)
                                      continue;
                                    final labels = [
                                      chipLabel(i),
                                      ...chipShortLabels(i),
                                    ];
                                    if (labels.any(oneLine)) continue;
                                    alloc[i] = 2;
                                    spare--;
                                  }
                                }

                                return Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    if (moreDown && hidden > 0)
                                      PositionedDirectional(
                                        end: 1,
                                        bottom: 0,
                                        height: chipH,
                                        child: Center(
                                          child: Text(
                                            '\u2066+$hidden\u2069',
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    Positioned.fill(
                                      child: SingleChildScrollView(
                                        physics:
                                            const NeverScrollableScrollPhysics(),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            for (var l = 0;
                                                l < reservedLanes;
                                                l++)
                                              if (spanLanes[l] case final sp?)
                                                _draggable(
                                                  context,
                                                  sp,
                                                  // שקוף אבל נוגע: הפס
                                                  // המצויר מעליו בלי מגע
                                                  ColoredBox(
                                                    color: Colors.transparent,
                                                    child: SizedBox(
                                                      height: chipH,
                                                    ),
                                                  ),
                                                  feedback: _Chip(
                                                    item: sp,
                                                    minHeight: chipH,
                                                  ),
                                                )
                                              else
                                                SizedBox(height: chipH),
                                            for (final i in visible)
                                              _draggable(
                                                context,
                                                i,
                                                _Chip(
                                                  item: i,
                                                  minHeight: chipH,
                                                  lines: alloc[i] ?? 1,
                                                  suffix: null,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      // מדבקות היום בתחתית התא (כמו בסמסונג): 24, ושתיים - 22 כל אחת
                      if (daySticker != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 1, bottom: 3),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final e in splitStickers(daySticker))
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 0.5,
                                  ),
                                  child: StickerImage(
                                    e,
                                    size: splitStickers(daySticker).length > 1
                                        ? 22
                                        : 24,
                                    semantic: false,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// כותרת קצרה לתא החודש (הכותרת המלאה מוקראת ומוצגת בסדר היום).
/// תווית חלופית קצרה כשהרגילה לא נכנסת בתא (במקום לחתוך באמצע מילה).
String? chipShortLabel(DayItem item) {
  final l = chipShortLabels(item);
  return l.isEmpty ? null : l.last;
}

/// חלופות קצרות, מהארוכה לקצרה - נבחרת הראשונה שנכנסת בתא (במקום שם שנחתך
/// באמצע: "עשרה" במקום "עשרה בטבת").
List<String> chipShortLabels(DayItem item) {
  if (item case HolidayItem(:final title)) {
    if (title.startsWith('ראש חודש ')) return const ['ר״ח'];
    if (title.startsWith('ספירת העומר: יום ')) return [title.substring(17)];
    if (title.startsWith('ראש השנה ב')) return const ['ר״ה ב׳', 'ר״ה'];
    if (title.startsWith('ראש השנה')) return const ['ראש השנה', 'ר״ה'];
    // חול המועד: "סוכות ב׳ (חוה״מ)" -> "סוכות ב׳" -> "חוה״מ"
    if (RegExp(r'^(סוכות|פסח) .+ \(חוה״מ\)$').firstMatch(title) case final m?) {
      return [title.substring(0, title.indexOf(' (')), 'חוה״מ', m[1]!];
    }
    return switch (title) {
      'עשרה בטבת' => const ['י׳ בטבת', 'צום'],
      'צום גדליה' => const ['גדליה', 'צום'],
      'צום י״ז בתמוז' => const ['י״ז בתמוז', 'י״ז תמוז', 'צום'],
      'תשעה באב' => const ['ט׳ באב', 'ט״ב'],
      'ערב תשעה באב' => const ['ערב ט׳ באב', 'ערב ט״ב'],
      'יום כיפור' => const ['כיפור', 'יוה״כ'],
      'ערב יום כיפור' => const ['ערב כיפור', 'ערב יוה״כ'],
      'ערב ראש השנה' => const ['ערב ר״ה'],
      'שמיני עצרת ושמחת תורה' => const ['שמחת תורה', 'שמח״ת'],
      'שביעי של פסח' => const ['שביעי פסח', 'ש״פ'],
      'שושן פורים' => const ['שושן'],
      'יום הזיכרון' => const ['זיכרון'],
      'יום העצמאות' => const ['עצמאות'],
      'יום השואה' => const ['שואה'],
      'יום ירושלים' => const ['י׳ ירושלים', 'ירושלים'],
      'ל״ג בעומר' => const ['ל״ג'],
      'חג הסיגד' => const ['סיגד'],
      'ט״ו בשבט' => const ['ט״ו'],
      'ט״ו באב' => const ['ט״ו'],
      _ => const [],
    };
  }
  return const [];
}

String chipLabel(DayItem item) {
  // יום הולדת: שם קצר בלי 🎂 - העוגה מצוירת כסמל בתוך הצ׳יפ (כמו בגוגל)
  if (item is EventItem && isBirthdayCalendar(item.calendar)) {
    return shortBirthdayTitle(item.event.title).replaceAll('🎂', '').trim();
  }
  // בחודש ובשבוע: בלי מדבקה ובלי אימוג׳י בתחילת השם - כל המקום לשם.
  // המדבקה מופיעה בתצוגת היום, בסדר היום ובחלון האירוע.
  if (item is EventItem) {
    final t = item.displayTitle;
    final m = RegExp(r'^[^\p{L}\p{N}]+\s+', unicode: true).firstMatch(t);
    return m != null && m.end < t.length ? t.substring(m.end) : t;
  }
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

/// מונע שבירת שורה באמצע מילה עברית עם גרש/גרשיים/מקף ("החבר׳ה", "ר״ח",
/// "מר-חשוון"): מוסיף מצמיד מילים (U+2060) משני צידי הסימן.
String keepWordsWhole(String s) => s.replaceAllMapped(
      RegExp(r"""(?<=\S)([׳״'"\-־])(?=\S)"""),
      (m) => '\u2060${m[1]}\u2060',
    );

/// שבירת טקסט לשורות בין מילים (כמו [WordWrapText]) - גם למדידה מראש.
List<String> wrapWordLines(
  String text,
  TextStyle base,
  double maxW,
  TextScaler scaler,
  int maxLines,
) {
  double width(String t, TextStyle st) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: st),
      textDirection: TextDirection.rtl,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  final words = <String>[];
  String? lead; // אימוג׳י/סמל בתחילת הכותרת - נצמד למילה הראשונה, לא שורה משלו
  for (final w in keepWordsWhole(text).split(RegExp(r'\s+'))) {
    if (w.isEmpty) continue;
    if (words.isEmpty && !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(w)) {
      lead = lead == null ? w : '$lead\u00A0$w';
      continue;
    }
    if (lead != null) {
      words.add('$lead\u00A0$w');
      lead = null;
      continue;
    }
    // סימן פיסוק בודד ("-", "·") נצמד למילה שלפניו - לא שורה משלו
    if (words.isNotEmpty &&
        !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(w)) {
      words[words.length - 1] = '${words.last}\u00A0$w';
    } else {
      words.add(w);
    }
  }
  if (lead != null) words.add(lead);
  // אות סידורית ("א׳", "ה׳") לא נשארת לבד בשורה: נצמדת למילה שלפניה
  // ("אדר א׳", "חנוכה ה׳") - אם שתיהן יחד נכנסות ברוחב
  for (var k = words.length - 1; k > 0; k--) {
    if (!RegExp('^[\u05D0-\u05EA]\u2060?[׳\']\$').hasMatch(words[k])) continue;
    final joined = '${words[k - 1]}\u00A0${words[k]}';
    if (!maxW.isFinite || width(joined, base) <= maxW) {
      words[k - 1] = joined;
      words.removeAt(k);
    }
  }
  // גודל אחיד תמיד (כמו בסמסונג): לא מכווצים. מילה שרחבה מהשורה נשברת
  // כמו בספר (למטה), לא נחתכת.
  final st = base;
  // מילה עם מקף שלא נכנסת בשורה ("שנה!-מדובב"): נשברת אחרי המקף, כמו
  // בשורת מילים רגילה. אם היא נכנסת - נשארת שלמה.
  final pieces = <String>[];
  final hyphen = RegExp('\u2060([\\-־])\u2060');
  for (final w in words) {
    if (!maxW.isFinite || !hyphen.hasMatch(w) || width(w, st) <= maxW) {
      pieces.add(w);
      continue;
    }
    // החלק שמסתיים במקף מסומן ברווח באורך אפס - מתחברים בלי רווח
    var last = 0;
    for (final m in hyphen.allMatches(w)) {
      pieces.add('${w.substring(last, m.start)}${m[1]}\u200B');
      last = m.end;
    }
    if (last < w.length) pieces.add(w.substring(last));
  }
  // מילה שרחבה מהשורה כולה: נשברת כמו בספר - בלי הקטנה ובלי חיתוך.
  // קודם אחרי אות שימוש ("ל־" / "הרפתקה") אם השאר נכנס בשורה; אחרת במקום
  // הרחוק ביותר שנכנס, עם מקף ("התכת־" / "בויות"). לפחות 2 אותיות בכל צד.
  if (maxW.isFinite) {
    final broken = <String>[];
    bool isLetter(int c) =>
        (c >= 0x05D0 && c <= 0x05EA) ||
        (c >= 0x41 && c <= 0x5A) ||
        (c >= 0x61 && c <= 0x7A) ||
        (c >= 0x30 && c <= 0x39);
    for (final w in pieces) {
      // רק מילה של אותיות: לא צירוף של סמל/אימוג׳י ומילה ("🎤 טארה") או
      // מילה עם סימן פיסוק מוצמד - אלה נשארים כמו שהיו
      if (w.endsWith('\u200B') ||
          w.contains('\u00A0') ||
          w.isEmpty ||
          !isLetter(w.codeUnitAt(0)) ||
          width(w, st) <= maxW) {
        broken.add(w);
        continue;
      }
      var rest = w;
      var first = true;
      while (width(rest, st) > maxW) {
        String? head;
        if (first &&
            rest.length > 3 &&
            'לבהומשכ'.contains(rest[0]) &&
            isLetter(rest.codeUnitAt(1)) &&
            width(rest.substring(1), st) <= maxW) {
          head = rest.substring(0, 1);
        } else {
          for (var k = rest.length - 2; k >= 2; k--) {
            // רק בין שתי אותיות (לא לפני גרש/גרשיים, לא באמצע אימוג׳י)
            if (!isLetter(rest.codeUnitAt(k - 1)) ||
                !isLetter(rest.codeUnitAt(k))) {
              continue;
            }
            if (width('${rest.substring(0, k)}-', st) <= maxW) {
              head = rest.substring(0, k);
              break;
            }
          }
        }
        first = false;
        if (head == null) break; // אין נקודת שבירה סבירה - נשאר כמו שהוא
        // עברית: מקף עברי (־); אנגלית ומספרים: מקף רגיל
        final latin = !RegExp('[\u05D0-\u05EA]').hasMatch(head);
        broken.add('$head${latin ? '-' : '־'}\u200B');
        rest = rest.substring(head.length);
      }
      broken.add(rest);
    }
    pieces
      ..clear()
      ..addAll(broken);
  }
  var truncated = false;
  final lines = <String>[];
  var cur = '';
  for (final w in pieces) {
    final next =
        cur.isEmpty ? w : (cur.endsWith('\u200B') ? '$cur$w' : '$cur $w');
    if (cur.isEmpty || width(next, st) <= maxW) {
      cur = next;
    } else {
      lines.add(cur);
      cur = w;
      if (lines.length == maxLines) {
        truncated = true;
        break;
      }
    }
  }
  if (cur.isNotEmpty && lines.length < maxLines) lines.add(cur);
  // נחתך: השורה האחרונה שמוצגת לא נגמרת במקף תלוי ("שנה!-" -> "שנה!")
  if (truncated && lines.isNotEmpty) {
    lines[lines.length - 1] = lines.last.replaceFirst(
      RegExp('[\\-־][\u200B\u2060]*\$'),
      '',
    );
  }
  return lines.take(maxLines).toList();
}

/// טקסט שנשבר רק בין מילים, אף פעם לא באמצע מילה (Flutter שובר מילה ארוכה
/// מרוחב השורה לפי אותיות - "מתקש/ר"). מילה שלא נכנסת נחתכת בקצה, בגודל
/// הרגיל (כמו בסמסונג).
class WordWrapText extends StatelessWidget {
  final String text;
  final int maxLines;
  final TextStyle style;
  final StrutStyle strut;
  const WordWrapText({
    super.key,
    required this.text,
    required this.maxLines,
    required this.style,
    this.strut = chipStrut,
  });

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final base = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(
      builder: (context, c) {
        final st = base;
        final lines = wrapWordLines(text, base, c.maxWidth, scaler, maxLines);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in lines.take(maxLines))
              // חיתוך בסוף בלבד: softWrap ושורה אחת - מילה ארוכה נשברת אחרי
              // האותיות שנכנסות ורק השורה הראשונה מוצגת (תחילת המילה תמיד נראית)
              Text(
                l,
                maxLines: 1,
                softWrap: true,
                overflow: TextOverflow.clip,
                strutStyle: strut,
                style: st,
              ),
          ],
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  final DayItem item;
  final double minHeight;
  final String? suffix;
  final int lines;
  const _Chip({
    required this.item,
    required this.minHeight,
    this.suffix,
    this.lines = 1,
  });

  /// פרטים לשורה נוספת כשיש מקום: שעה ומיקום לאירוע, סוג הזמן לשבת.
  String? _detail(BuildContext context) {
    switch (item) {
      case ShabbatItem(:final time):
        return time.title;
      case EventItem(:final event, :final calendar):
        if (isBirthdayCalendar(calendar)) return null;
        final loc = event.location?.trim() ?? '';
        final parts = [
          if (!event.allDay) hhmm(event.startUtc!.toLocal()),
          if (loc.isNotEmpty)
            placeDisplay(CalioScope.of(context).settings, loc),
        ];
        // בלי "·": בשבירת שורה הוא נראה בתחילת השורה
        return parts.isEmpty ? null : parts.join(' ');
      default:
        return null;
    }
  }

  /// התווית המלאה אם נכנסת, אחרת החלופה הקצרה (אם יש).
  String _fit(BuildContext context, double width) {
    final full = chipLabel(item);
    final shorts = chipShortLabels(item);
    if (shorts.isEmpty) return full;
    final style = DefaultTextStyle.of(context).style.merge(
          const TextStyle(
            fontSize: 10,
            height: 1.15,
            fontWeight: FontWeight.w500,
            fontFamily: chipFont,
            letterSpacing: chipLetterSpacing,
            fontVariations: chipFontVariations,
          ),
        );
    // אותו סגנון כמו בתצוגה (כולל גופן ברירת המחדל), כדי שהמדידה תהיה מדויקת.
    // בלי מרווח ביטחון: "ר״ח כסלו" מוצג כשבאמת נכנס (כמו "חג הסיגד")
    bool fits(String t) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: style),
        textDirection: TextDirection.rtl,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final ok = tp.width <= (width - 1) * lines;
      tp.dispose();
      return ok;
    }

    for (final t in [full, ...shorts]) {
      if (fits(t)) return t;
    }
    return shorts.last;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // צ׳יפים מלאים בצבע עם טקסט כהה (ניגודיות 4.5:1 לפחות לכל צבעי הפלטה).
    final Color bg = switch (item) {
      EventItem e => tunedColor(
          e.color,
          CalioScope.of(context).settings.colorIntensity,
        ),
      HolidayItem h => CategoryColors.holiday(h.category),
      ShabbatItem s => CategoryColors.shabbat(s.time.kind),
      TaskItem _ => scheme.surfaceContainerHighest,
    };
    // סגנון "פס צבע" (כמו בסמסונג): טקסט רגיל ופס צבע דק בתחילת האירוע
    final stripe =
        CalioScope.of(context).settings.chipStyle == ChipStyle.stripe &&
            item is! TaskItem;
    final Color fg =
        item is TaskItem || stripe ? scheme.onSurface : CategoryColors.chipText;
    final scaler = MediaQuery.textScalerOf(context);
    final iconSize = scaler.scale(10);
    final isBirthday =
        item is EventItem && isBirthdayCalendar((item as EventItem).calendar);
    final recurring = item is EventItem &&
        ((item as EventItem).event.seriesId != null ||
            (item as EventItem).event.rrule != null);
    final icon = switch (item) {
      ShabbatItem s => shabbatTimeIcon(s.time.kind, size: iconSize, color: fg),
      // מדבקת אירוע בתוך הפס (כמו בסמסונג, 14)
      EventItem(:final event)
          when CalioScope.of(context).repo.stickerFor(event) != null =>
        StickerImage(
          CalioScope.of(context).repo.stickerFor(event)!,
          size: scaler.scale(13),
          semantic: false,
        ),
      // סמלים קטנים בתוך הצ׳יפ (כמו בגוגל) במקום אימוג׳י בטקסט
      _ when isBirthday => Icon(LucideIcons.cake, size: iconSize, color: fg),
      _ when recurring => Icon(
          LucideIcons.repeat,
          size: iconSize * 0.9,
          color: fg,
        ),
      // משימה: עיגול סימון (כמו באייפון ובסמסונג) - צורה, לא רק צבע
      TaskItem t => Padding(
          padding: EdgeInsets.only(top: iconSize * 0.12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TaskCircle(
                size: iconSize * 0.95,
                done: t.done,
                color: scheme.primary,
              ),
              // מועד עתידי של משימה חוזרת: ↻ קטן ליד העיגול
              if (t.upcoming != null)
                Icon(LucideIcons.repeat, size: iconSize * 0.8, color: fg),
            ],
          ),
        ),
      _ => null,
    };
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      margin: const EdgeInsets.only(bottom: 1),
      padding: const EdgeInsets.symmetric(horizontal: 1),
      // משימה: בלי מילוי, עם עיגול סימון קטן לפני השם; "בוצע" מסמנים
      // ברשימת היום (העיגול קטן מדי ללחיצה מדויקת)
      decoration: BoxDecoration(
        color: stripe || item is TaskItem ? null : bg,
        borderRadius: BorderRadius.circular(2),
      ),
      clipBehavior: Clip.hardEdge,
      child: LayoutBuilder(
        // פס הצבע והסמלים בגובה השורה הראשונה, לא באמצע צ׳יפ של כמה שורות
        builder: (context, c) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (stripe)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 2),
                child: item is EventItem && (item as EventItem).event.tentative
                    ? DashedBar(color: bg, width: 3, height: minHeight - 2)
                    : Container(
                        width: 3,
                        height: minHeight - 2,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
              ),
            if (!stripe &&
                item is EventItem &&
                (item as EventItem).event.tentative)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 2),
                child: DashedBar(color: fg, width: 2, height: minHeight - 2),
              ),
            // סמל רק כשיש מקום גם לשעה/לשם (עיגול המשימה - תמיד)
            if (icon != null &&
                (item is TaskItem || c.maxWidth >= scaler.scale(10) * 4.6)) ...[
              icon,
              const SizedBox(width: 1),
            ],
            Expanded(
              child: item is ShabbatItem
                  // שעה תמיד שלמה: מוקטנת מעט במקום להיחתך
                  // כמו אירוע: קודם השם ("הדלקת נרות"), השעה בשורה אחרונה
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (lines >= 2)
                          WordWrapText(
                            text: _detail(context) ?? '',
                            maxLines: lines - 1,
                            style: const TextStyle(
                              fontSize: 10,
                              height: 1.15,
                              fontWeight: FontWeight.w500,
                              fontFamily: chipFont,
                              letterSpacing: chipLetterSpacing,
                              fontVariations: chipFontVariations,
                            ).copyWith(color: fg),
                          ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            chipLabel(item),
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 10,
                              height: 1.15,
                              fontWeight: FontWeight.w500,
                              fontFamily: chipFont,
                              letterSpacing: chipLetterSpacing,
                              fontVariations: chipFontVariations,
                            ).copyWith(color: fg),
                          ),
                        ),
                      ],
                    )
                  : LayoutBuilder(
                      builder: (context, tc) {
                        final style = const TextStyle(
                          fontSize: 10,
                          height: 1.15,
                          fontWeight: FontWeight.w500,
                          fontFamily: chipFont,
                          letterSpacing: chipLetterSpacing,
                          fontVariations: chipFontVariations,
                        ).copyWith(
                          color: fg,
                          decoration:
                              item is TaskItem && (item as TaskItem).done
                                  ? TextDecoration.lineThrough
                                  : null,
                        );
                        final avail = c.maxWidth -
                            (suffix == null ? 0 : scaler.scale(10) * 2.2);
                        final label = _fit(context, avail);
                        // חג בשורה אחת שהשם שלו לא נכנס (התא מלא, אין מקום
                        // לשורה שנייה): אותיות קטנות במעט, עד 10% - השם המלא
                        // במקום שם חתוך
                        if (item is HolidayItem && lines == 1) {
                          final tp = TextPainter(
                            text: TextSpan(
                              text: label,
                              style: DefaultTextStyle.of(context)
                                  .style
                                  .merge(style),
                            ),
                            textDirection: TextDirection.rtl,
                            textScaler: scaler,
                            maxLines: 1,
                          )..layout();
                          final w = tp.width;
                          tp.dispose();
                          if (w > avail - 1) {
                            final k = (avail - 1) / w;
                            if (k >= 0.9) {
                              return Text(
                                label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.clip,
                                style: style.copyWith(fontSize: 10 * k - 0.05),
                              );
                            }
                          }
                        }
                        // כשנשאר מקום: שורת פרטים (שעה / מיקום)
                        final detail = lines >= 2 ? _detail(context) : null;
                        final used = detail == null
                            ? lines
                            : wrapWordLines(
                                label,
                                DefaultTextStyle.of(context).style.merge(style),
                                tc.maxWidth,
                                scaler,
                                lines,
                              ).length;
                        final title = WordWrapText(
                          text: label,
                          maxLines: used,
                          style: style,
                        );
                        if (detail == null || used >= lines) return title;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            title,
                            WordWrapText(
                              text: detail,
                              maxLines: lines - used,
                              style: style.copyWith(
                                fontWeight: FontWeight.w500,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            if (item case EventItem(:final event)
                when event.categories.isNotEmpty && c.maxWidth >= 44)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 1),
                child: CategoryDots(
                  colors: [
                    for (final k in categoriesOf(CalioScope.of(context), event))
                      Color(k.color),
                  ],
                  size: 5,
                  outline: fg,
                ),
              ),
            if (suffix != null)
              Flexible(
                child: Text(
                  suffix!,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// מידות שורת מספר היום - אחידות בכל התאים, כולל היום והיום המסומן.
/// כל המספרים באותו גופן, גודל (12 כפול הגדלת הטקסט) ומשקל. העיגול של היום הוא
/// רקע בלבד: הקוטר נקבע לפי הספרות (המספר הדו-ספרתי הרחב ביותר וגובה הספרות),
/// ולא הספרות לפי העיגול. גובה השורה = הקוטר, וכל המספרים ממוקמים כך שמרכז
/// הדיו שלהם במרכז השורה - אותו קו בכל התאים.
class DayNumberMetrics {
  final double fontPx; // גודל הגופן בפועל
  final double d; // קוטר עיגול היום
  final double rowH; // גובה שורת המספר
  final double textTop; // ראש שורת הטקסט (strut) בתוך השורה
  final double glyphTop; // ראש תיבת הטקסט (בלי strut) לציור בעיגול
  final Map<int, Rect>? ink; // דיו בגודל 100
  const DayNumberMetrics._(
    this.fontPx,
    this.d,
    this.rowH,
    this.textTop,
    this.glyphTop,
    this.ink,
    this.circleTop,
    this.dFit,
    this.diam,
  );

  /// קוטר העיגול לפי המספר המוצג בפועל (לא לפי הרחב בחודש): חד-ספרתי -
  /// 1.21 מהגופן (כ-50 פיקסלים בטקסט מוגדל באייפון), דו-ספרתי - המינימום
  /// שמכיל את הדיו של הספרות עם מרווח מזערי. [d] - הגדול שבהם (גובה השורה).
  final Map<int, double> diam;
  double dFor(int day) => diam[day] ?? d;
  final double circleTop; // ראש העיגול בתוך שורת המספר

  /// הקוטר הקטן ביותר שעוד מכיל את המספר הרחב - כשהתאריך העברי לא נכנס
  final double dFit;

  /// הסגנון של כל מספרי הימים (בלי גודל - נקבע לפי [fontPx]).
  static TextStyle style(BuildContext context, {Color? color}) =>
      DefaultTextStyle.of(context).style.merge(
            TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              height: 1.0,
              color: color,
            ),
          );

  static final _cache = <String, DayNumberMetrics>{};

  static DayNumberMetrics of(BuildContext context, {TextScaler? scaler}) {
    final st = style(context);
    DigitInk.measure(st);
    final ink = DigitInk.all(st);
    final fontPx = (scaler ?? MediaQuery.textScalerOf(context)).scale(12);
    final key = '${st.fontFamily}|${st.fontWeight}|$fontPx|${ink != null}';
    final hit = _cache[key];
    if (hit != null) return hit;
    final k = fontPx / 100;
    // ללא מדידה עדיין: ספרה ~0.72 מהגופן, דו-ספרתי ~1.24
    final maxH =
        ink == null ? 72.0 : ink.values.map((r) => r.height).reduce(math.max);
    final maxW =
        ink == null ? 124.0 : ink.values.map((r) => r.width).reduce(math.max);
    // מרווח בינוני (אפשרות ב): הספרות עד 50% מהקוטר בגובה, והמספר הרחב
    // עם 30% מהגופן מכל צד. בטקסט מוגדל המרווח קטן (עד 15% ו-60%), כדי
    // שהתאריך העברי ייכנס לידו בשורה - הספרות עצמן לא קטנות.
    final t = ((fontPx / 12 - 1) / 0.15).clamp(0.0, 1.0);
    // שורת המספר (גובה וקו בסיס) - כמו קודם, כדי ששאר התא לא יזוז
    final dWide = math.max(
      maxH * k / (0.5 + 0.1 * t),
      maxW * k + fontPx * (0.6 - 0.3 * t),
    );
    // הקוטר עצמו - נפרד מגודל הגופן: העיגול הקטן ביותר שמכיל את הדיו האמיתי
    // של המספר הרחב ביותר (1-31, כולל דו-ספרתיים) סביב המרכז שלו, ועוד
    // מרווח פנימי מינימלי (6% מהגופן מכל צד, לפחות חצי נקודה)
    final rad = DigitInk.radii(st);
    final cyAll = ink == null
        ? 0.0
        : ink.values.map((r) => r.center.dy).reduce((a, b) => a + b) /
            ink.length;
    // מרווח פנימי סביב הדיו: לפחות 4 פיקסלים (4/3 נקודה במסך 3x) מכל
    // נקודה של הספרות, גם בפינות של "28". [padRow] - המרווח הקודם, שלפיו
    // נקבע גובה השורה (הגובה לא משתנה).
    const pad = 4 / 3;
    final padRow = math.max(0.5, fontPx * 0.04);
    final diam = <int, double>{};
    var dRowOld = 0.0;
    for (var day = 1; day <= 31; day++) {
      final r = ink?[day];
      // רדיוס הדיו סביב נקודת המרכוז (המרכז האופקי של המספר, והגובה הממוצע)
      final inkR = rad == null || r == null
          ? math.sqrt(
              math.pow((day < 10 ? maxW * 0.55 : maxW) / 2, 2) +
                  math.pow(maxH / 2, 2),
            )
          : rad[day]! + (r.center.dy - cyAll).abs();
      final fit = 2 * (inkR * k + pad);
      diam[day] = day < 10 ? math.max(fontPx * 1.21, fit) : fit;
      final fitOld = 2 * (inkR * k + padRow);
      dRowOld = math.max(
          dRowOld, day < 10 ? math.max(fontPx * 1.21, fitOld) : fitOld);
    }
    final d = diam.values.reduce(math.max);
    final plain = TextPainter(
      text: TextSpan(
        text: '28',
        style: st.copyWith(fontSize: fontPx),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final strut = TextPainter(
      text: TextSpan(
        text: '28',
        style: st.copyWith(fontSize: fontPx),
      ),
      strutStyle: StrutStyle(
        fontSize: fontPx,
        height: 1.0,
        forceStrutHeight: true,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final b0 = plain.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final b1 = strut.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final lineH = strut.height;
    plain.dispose();
    strut.dispose();
    // מרכז הדיו (ממוצע 1-31) ביחס לראש תיבת הטקסט בלי strut
    final cy = ink == null
        ? b0 - fontPx * 0.36
        : ink.values.map((r) => r.center.dy).reduce((a, b) => a + b) /
            ink.length *
            k;
    // השורה נשארת בגובה הקודם (dWide) - שאר עיצוב התא לא זז; העיגול הקטן
    // ממורכז באותו מרכז
    // (אם העיגול גדול מהשורה - השורה גדלה אליו, אחרת הוא נחתך)
    // גובה השורה - לפי הקוטר הקודם (לא משתנה). מרכז הספרות יורד מעט
    // (חצי מתוספת המרווח) כדי שהעיגול הגדול לא ייחתך למעלה; הוא נכנס
    // לרווח של 2 נקודות שמתחת לשורה, לא לאירועים.
    final dRow0 = math.max(dWide, dRowOld);
    final rowGlyphTop0 = dRow0 / 2 - cy;
    final rowH = math.max(dRow0, rowGlyphTop0 + b0 - b1 + lineH);
    final cRow = math.max(dRow0, d) / 2;
    final rowGlyphTop = cRow - cy;
    final textTop = rowGlyphTop + b0 - b1; // אותו baseline כמו בעיגול
    final circleTop = cRow - d / 2;
    return _cache[key] = DayNumberMetrics._(
      fontPx,
      d,
      rowH,
      textTop,
      rowGlyphTop - circleTop,
      ink,
      circleTop,
      d,
      diam,
    );
  }
}

/// עיגול היום: רקע בקוטר [DayNumberMetrics.d], והמספר באותו גופן, גודל ומשקל
/// כמו בשאר התאים - על אותו baseline, ממורכז אופקית לפי הדיו שלו.
class TodayCircle extends StatelessWidget {
  final int day;
  final Color color;
  final Color textColor;

  /// קוטר קטן מ-[DayNumberMetrics.d] (עד dFit), באותו מרכז - הספרה לא זזה.
  final double? diameter;
  const TodayCircle({
    super.key,
    required this.day,
    required this.color,
    required this.textColor,
    this.diameter,
  });

  @override
  Widget build(BuildContext context) {
    final m = DayNumberMetrics.of(context);
    final style = DayNumberMetrics.style(
      context,
      color: textColor,
    ).copyWith(fontSize: m.fontPx);
    final dd = diameter ?? m.dFor(day);
    final shift = (m.d - dd) / 2;
    return Padding(
      padding: EdgeInsets.only(top: m.circleTop + shift),
      child: SizedBox.square(
        dimension: dd,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: CustomPaint(
            painter: _DayDigitPainter(
              '$day',
              style,
              m.glyphTop - shift,
              m.ink?[day] == null
                  ? null
                  : m.ink![day]!.center.dx * m.fontPx / 100,
            ),
          ),
        ),
      ),
    );
  }
}

class _DayDigitPainter extends CustomPainter {
  final String text;
  final TextStyle style;
  final double top;
  final double? inkCx; // מרכז הדיו האופקי, ביחס לתחילת הטקסט
  _DayDigitPainter(this.text, this.style, this.top, this.inkCx);

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    tp.paint(canvas, Offset(size.width / 2 - (inkCx ?? tp.width / 2), top));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_DayDigitPainter o) =>
      o.text != text || o.style != style || o.top != top || o.inkCx != inkCx;
}

/// עיגול הסימון של משימה (כמו באייפון ובסמסונג): ריק - פתוחה, מלא עם ✓ - בוצעה.
class TaskCircle extends StatelessWidget {
  final double size;
  final bool done;
  final Color color;
  const TaskCircle({
    super.key,
    required this.size,
    required this.done,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? color : null,
          border: Border.all(color: color, width: size < 12 ? 1.2 : 1.5),
        ),
        child: done
            ? Icon(
                LucideIcons.check,
                size: size * 0.72,
                color: ThemeData.estimateBrightnessForColor(color) ==
                        Brightness.dark
                    ? Colors.white
                    : Colors.black,
              )
            : null,
      );
}
