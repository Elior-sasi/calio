import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app.dart';
import '../../app/category_colors.dart';
import '../../app/format.dart';
import '../../app/services.dart';
import '../../widgets/event_marks.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../widgets/event_map.dart';
import '../shell/home_shell.dart';
import 'day_items.dart';
import 'stickers.dart';
import 'event_actions.dart';
import 'event_editor.dart';
import 'event_preview.dart';
import 'month_grid.dart';

/// תצוגת ציר שעות ליום / 3 ימים / שבוע (סעיף 3), כמו ביומן Google:
/// אירועי יום שלם ומועדים למעלה, ואירועים לפי שעה בעמודות. ראשון מימין.
class TimelineView extends StatefulWidget {
  final int days;
  const TimelineView({super.key, required this.days});
  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  final _scroll = ScrollController();
  Timer? _minuteTimer;
  CivilDate? _scrolledFor;

  @override
  void initState() {
    super.initState();
    _minuteTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  double _hourHeight(BuildContext context) =>
      math.max(56, MediaQuery.textScalerOf(context).scale(14) * 4) *
      CalioScope.of(context).settings.timelineZoom;

  // צביטה בשתי אצבעות: גובה השעות (כמו בגוגל)
  final _pointers = <int, Offset>{};
  double? _pinchStart;
  double _zoomStart = 1;

  void _endPointer(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2) _pinchStart = null;
  }

  void _zoomBy(double f) {
    final s = CalioScope.of(context).settings;
    s.update((x) => x.timelineZoom = (x.timelineZoom * f).clamp(0.6, 2.5));
  }

  CivilDate _start(CalendarController cal) =>
      widget.days == 7 ? weekStart(cal.selected) : cal.selected;

  /// בכל מעבר ליום/תקופה: היום - שעה לפני עכשיו; אחרת - ישר לאירוע הראשון
  /// (חצי שעה לפניו); בלי אירועים - 07:00.
  void _scrollToMorning(
    double hourH,
    CivilDate start,
    CivilDate today,
    List<CalEvent> events,
  ) {
    if (_scrolledFor == start) return;
    _scrolledFor = start;
    final end = start.addDays(widget.days);
    final inRange = !today.isBefore(start) && today.isBefore(end);
    double hour;
    if (inRange) {
      hour = math.max(0, DateTime.now().hour - 1).toDouble();
    } else {
      final firsts = [
        for (final e in events)
          if (!e.allDay && e.startUtc != null) e.startUtc!.toLocal(),
      ].where((t) {
        final d = CivilDate.fromDateTime(t);
        return !d.isBefore(start) && d.isBefore(end);
      }).map((t) => t.hour + t.minute / 60);
      hour = firsts.isEmpty
          ? 7
          : math.max(0, firsts.reduce(math.min) - 0.5).toDouble();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(math.min(hour * hourH, _scroll.position.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cal = services.calendar;
    final scheme = Theme.of(context).colorScheme;
    final start = _start(cal);
    final days = [for (var i = 0; i < widget.days; i++) start.addDays(i)];
    final events = services.repo.eventsInRange(
      start,
      start.addDays(widget.days),
    );
    final cals = {for (final c in services.repo.calendars()) c.id: c};
    final hourH = _hourHeight(context);
    // עמודת שעות צרה: התוויות מוגבלות לפי 1.3 בהגדלת טקסט (יותר רוחב לאירועים)
    final labelScaler = MediaQuery.textScalerOf(context)
        .clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3);
    // ריווח מקצה המסך (כמו בסמסונג וגוגל) - השעות לא צמודות לשוליים
    final labelW = labelScaler.scale(11) * 3.1 + 18;
    _scrollToMorning(hourH, start, cal.today, events);

    // פריטי ראש העמודה: אירועי יום שלם + מועדים + משימות
    final top = <CivilDate, List<DayItem>>{};
    final timed = <CivilDate, List<DayItem>>{};
    for (final d in days) {
      final items = itemsForDay(services, d, preloaded: events);
      top[d] = items
          .where(
            (i) =>
                i is HolidayItem ||
                (i is EventItem && i.event.allDay) ||
                i is TaskItem,
          )
          .toList();
      timed[d] = items
          .where((i) => i is ShabbatItem || (i is EventItem && !i.event.allDay))
          .toList();
    }

    void shift(int dir) => cal.jumpTo(cal.selected.addDays(dir * widget.days));

    final header = Row(
      children: [
        SizedBox(
          width: labelW,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: widget.days == 1 ? 'היום הקודם' : 'התקופה הקודמת',
                visualDensity:
                    services.settings.showWeekNumbers && widget.days > 1
                        ? VisualDensity.compact
                        : null,
                icon: const Icon(LucideIcons.chevronRight),
                onPressed: () => shift(-1),
              ),
              // מספר שבוע (הגדרה, כמו בסמסונג) - גם בתצוגת שבוע
              if (services.settings.showWeekNumbers && widget.days > 1)
                Text(
                  'שבוע ${weekOfYear(days.first)}',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        for (final d in days)
          Expanded(
            child: Semantics(
              button: true,
              selected: d == cal.selected,
              label: [
                dayLongHe(d),
                for (final st in splitStickers(dayStickerOf(services.repo, d)))
                  'מדבקה ${stickerName(st)}',
              ].join(', '),
              excludeSemantics: true,
              child: InkWell(
                onTap: () => cal.select(d),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  // יום בודד: שורה אחת קומפקטית (כמו גוגל וסמסונג)
                  child: widget.days == 1
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 1,
                              ),
                              decoration: d == cal.today
                                  ? BoxDecoration(
                                      color: scheme.primary,
                                      borderRadius: BorderRadius.circular(12),
                                    )
                                  : null,
                              child: Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: d == cal.today
                                      ? scheme.onPrimary
                                      : scheme.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                [
                                  weekdayNamesHe[d.weekday],
                                  if (services.settings.showHebrewDate)
                                    hebrewDayMonthHe(d),
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            // מדבקות היום (כמו בסמסונג, 28)
                            for (final st in splitStickers(
                              dayStickerOf(services.repo, d),
                            ))
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 6,
                                ),
                                child: StickerImage(st, size: 28),
                              ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              weekdayLettersHe[d.weekday],
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: d == cal.today
                                  ? BoxDecoration(
                                      color: scheme.primary,
                                      borderRadius: BorderRadius.circular(12),
                                    )
                                  : null,
                              child: Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: d == cal.today
                                      ? scheme.onPrimary
                                      : scheme.onSurface,
                                ),
                              ),
                            ),
                            if (services.settings.showHebrewDate)
                              Text(
                                gematria(HebrewDate.fromCivil(d).day),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            if (splitStickers(dayStickerOf(services.repo, d))
                                case final sts when sts.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final st in sts)
                                    StickerImage(
                                      st,
                                      size: sts.length > 1 ? 14 : 18,
                                      semantic: false,
                                    ),
                                ],
                              ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        SizedBox(
          width: 44,
          child: IconButton(
            tooltip: widget.days == 1 ? 'היום הבא' : 'התקופה הבאה',
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => shift(1),
          ),
        ),
      ],
    );

    final allDayStrip = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: labelW),
        for (final d in days)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final i in top[d]!) _TopChip(item: i, date: d)],
              ),
            ),
          ),
        const SizedBox(width: 44),
      ],
    );

    final grid = SizedBox(
      height: hourH * 24,
      child: LayoutBuilder(
        builder: (context, c) {
          final colW = (c.maxWidth - labelW - 44) / widget.days;
          final now = DateTime.now();
          return Stack(
            children: [
              // קווי שעות (חזקים) וחצאי שעות (חלשים), מתחת לתוכן
              for (var h = 1; h < 24; h++) ...[
                PositionedDirectional(
                  top: h * hourH,
                  start: labelW,
                  end: 44,
                  height: 1,
                  child: ColoredBox(
                    color: scheme.outline.withValues(alpha: 0.45),
                  ),
                ),
              ],
              for (var h = 0; h < 24; h++)
                PositionedDirectional(
                  top: h * hourH + hourH / 2,
                  start: labelW,
                  end: 44,
                  height: 1,
                  child: ColoredBox(
                    color: scheme.outline.withValues(alpha: 0.16),
                  ),
                ),
              // תווית השעה ממורכזת על הקו שלה
              for (var h = 1; h < 24; h++)
                PositionedDirectional(
                  top: h * hourH,
                  start: 10,
                  width: labelW - 14,
                  child: FractionalTranslation(
                    translation: const Offset(0, -0.5),
                    child: Text(
                      '${h.toString().padLeft(2, '0')}:00',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      textScaler: labelScaler,
                      style: TextStyle(
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              // עמודות ימים: לחיצה על משבצת פנויה יוצרת אירוע בשעה הזו
              for (var i = 0; i < days.length; i++)
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  start: labelW + i * colW,
                  width: colW,
                  child: _DayColumn(
                    date: days[i],
                    items: timed[days[i]]!,
                    calendars: cals,
                    hourHeight: hourH,
                    width: colW,
                    isToday: days[i] == cal.today,
                    now: now,
                  ),
                ),
              // השעה עכשיו בעמודת השעות - תווית אדומה עם השעה המדויקת (כמו בסמסונג)
              if (days.contains(cal.today))
                PositionedDirectional(
                  top: (now.hour * 60 + now.minute) / 60 * hourH,
                  start: 4,
                  width: labelW - 6,
                  child: FractionalTranslation(
                    translation: const Offset(0, -0.5),
                    child: Center(
                      child: ExcludeSemantics(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: nowLineColor(context),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          // לא נחתך ("12:4"): מוקטן מעט אם הגופן רחב מהעמודה
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              hhmm(now),
                              maxLines: 1,
                              textScaler: labelScaler,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                                color: CategoryColors.chipText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 250) return;
        shift(v > 0 ? 1 : -1); // RTL: החלקה ימינה = קדימה
      },
      child: Column(
        children: [
          // כותרת הימים מוגבלת בהגדלה (פי 1.3) - יותר מקום לשעות
          MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: header),
          allDayStrip,
          Divider(height: 1, color: scheme.outline.withValues(alpha: 0.3)),
          Expanded(
            child: Semantics(
              // חלופה נגישה לצביטה
              customSemanticsActions: {
                const CustomSemanticsAction(label: 'הגדלת השעות'): () =>
                    _zoomBy(1.25),
                const CustomSemanticsAction(label: 'הקטנת השעות'): () =>
                    _zoomBy(0.8),
              },
              child: Listener(
                onPointerDown: (e) => _pointers[e.pointer] = e.position,
                onPointerMove: (e) {
                  if (!_pointers.containsKey(e.pointer)) return;
                  _pointers[e.pointer] = e.position;
                  if (_pointers.length != 2) return;
                  final pts = _pointers.values.toList();
                  final dist = (pts[0] - pts[1]).distance;
                  final st = CalioScope.of(context).settings;
                  if (_pinchStart == null) {
                    _pinchStart = dist;
                    _zoomStart = st.timelineZoom;
                    return;
                  }
                  final z = (_zoomStart * dist / _pinchStart!).clamp(0.6, 2.5);
                  if ((z - st.timelineZoom).abs() > 0.03) {
                    st.update((x) => x.timelineZoom = z);
                  }
                },
                onPointerUp: _endPointer,
                onPointerCancel: _endPointer,
                child: SingleChildScrollView(
                  key: const ValueKey('timeline-scroll'),
                  controller: _scroll,
                  physics: _pointers.length >= 2
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  padding: EdgeInsets.only(
                    bottom: contentBottomPadding(context),
                  ),
                  child: grid,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopChip extends StatelessWidget {
  final DayItem item;
  final CivilDate date;
  const _TopChip({required this.item, required this.date});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (Color bg, Color fg) = switch (item) {
      EventItem e => (
          tunedColor(e.color, services.settings.colorIntensity),
          CategoryColors.chipText,
        ),
      HolidayItem h => (
          CategoryColors.holiday(h.category),
          CategoryColors.chipText,
        ),
      _ => (scheme.surfaceContainerHighest, scheme.onSurface),
    };
    return Semantics(
      button: item is EventItem || item is TaskItem || item is HolidayItem,
      // משימה: בלי הסימן החזותי - המצב נאמר במילים
      label: item is TaskItem
          ? 'משימה: ${itemTitle(item)}${taskStateLabel(item as TaskItem)}'
          : itemTitle(item),
      hint: item is TaskItem
          ? ((item as TaskItem).upcoming != null
              ? 'הקשה: סימון כבוצעה מראש'
              : (item as TaskItem).task.done
                  ? 'הקשה: ביטול הסימון'
                  : 'הקשה: סימון כבוצעה')
          : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: switch (item) {
          EventItem(:final event) => () => openEvent(context, event),
          TaskItem t => () => toggleTaskItem(services, t),
          HolidayItem() => () => showDayItemSheet(context, item, date: date),
          _ => null,
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          // משימה: עיגול סימון לפני השם (כמו בחודש)
          decoration: BoxDecoration(
            color: item is TaskItem ? null : bg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              if (item case TaskItem t) ...[
                TaskCircle(
                  size: MediaQuery.textScalerOf(context).scale(10),
                  done: t.done,
                  color: scheme.primary,
                ),
                if (t.upcoming != null)
                  Icon(
                    LucideIcons.repeat,
                    size: MediaQuery.textScalerOf(context).scale(9),
                    color: fg,
                  ),
                const SizedBox(width: 3),
              ],
              Expanded(
                child: Text(
                  item is TaskItem ? itemTitle(item) : chipLabel(item),
                  // שורה אחת - בלי שבירת מילה לשתי שורות בעמודה צרה. softWrap כבוי:
                  // אחרת השורה נשברת אחרי המילה הראשונה ושאר השם נעלם
                  // ellipsis: תחילת השם תמיד נראית (חיתוך בלבד הראה את סופו - "נ חלה")
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: fg,
                    fontWeight: FontWeight.w600,
                    decoration: item is TaskItem && (item as TaskItem).done
                        ? TextDecoration.lineThrough
                        : null,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// עמודת יום: אירועים לפי שעה, אירועים חופפים זה לצד זה.
class _DayColumn extends StatelessWidget {
  final CivilDate date;
  final List<DayItem> items;
  final Map<String, CalendarInfo> calendars;
  final double hourHeight;
  final double width;
  final bool isToday;
  final DateTime now;

  const _DayColumn({
    required this.date,
    required this.items,
    required this.calendars,
    required this.hourHeight,
    required this.width,
    required this.isToday,
    required this.now,
  });

  double _y(DateTime t) {
    final dayStart = date.toLocalDateTime();
    final minutes = t.difference(dayStart).inMinutes.clamp(0, 24 * 60);
    return minutes / 60 * hourHeight;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // פריסת חפיפות: קבוצות של אירועים חופפים, כל אחד בעמודה משלו.
    final blocks = <({DayItem item, double top, double bottom})>[];
    // גובה מינימלי: חצי שעה, ולפחות שתי שורות שם בגודל הטקסט הנוכחי
    // (אירוע של 15 דקות לא נחתך לשורה אחת בטקסט מוגדל)
    final minBlock = math.max(
      hourHeight / 2,
      MediaQuery.textScalerOf(context).scale(12) *
              1.2 *
              2 *
              CalioScope.of(context).settings.eventTextSize +
          6,
    );
    for (final i in items) {
      switch (i) {
        case EventItem(:final event):
          final s = event.startUtc!.toLocal(), e = event.endUtc!.toLocal();
          final top = _y(s);
          final bottom = math.max(_y(e), top + minBlock);
          blocks.add((item: i, top: top, bottom: bottom));
        case ShabbatItem(:final time):
          final top = _y(time.time.toLocal());
          blocks.add((item: i, top: top, bottom: top + hourHeight / 2));
        default:
          break;
      }
    }
    blocks.sort((a, b) => a.top.compareTo(b.top));
    final lane = <int>[];
    final laneCount = <int>[];
    final groupOf = <int>[];
    var groupStart = 0;
    var groupBottom = -1.0;
    final laneEnds = <double>[];
    for (var k = 0; k < blocks.length; k++) {
      final b = blocks[k];
      if (b.top >= groupBottom) {
        for (var j = groupStart; j < k; j++) {
          laneCount[j] = laneEnds.length;
        }
        groupStart = k;
        laneEnds.clear();
      }
      var l = laneEnds.indexWhere((end) => end <= b.top);
      if (l == -1) {
        laneEnds.add(b.bottom);
        l = laneEnds.length - 1;
      } else {
        laneEnds[l] = b.bottom;
      }
      lane.add(l);
      laneCount.add(0);
      groupOf.add(groupStart);
      groupBottom = math.max(groupBottom, b.bottom);
    }
    for (var j = groupStart; j < blocks.length; j++) {
      laneCount[j] = laneEnds.length;
    }
    const maxCols = 3;
    final hidden = <int, List<int>>{};
    for (var k = 0; k < blocks.length; k++) {
      if (laneCount[k] > maxCols && lane[k] >= maxCols - 1) {
        (hidden[groupOf[k]] ??= []).add(k);
      }
    }

    return Stack(
      // אירוע נגרר יכול לצאת מהעמודה (מעבר ליום אחר)
      clipBehavior: Clip.none,
      children: [
        // משבצות ריקות ליצירה: הקשה = שעה עגולה; לחיצה ארוכה וגרירה = טווח
        Positioned.fill(
          child: _CreateLayer(date: date, hourHeight: hourHeight),
        ),
        // קו העמודה בלבד - לא תופס הקשות (BoxDecoration "תופס" כל נקודה בתוכו,
        // ואז ההקשה לא הגיעה לשכבת היצירה שמתחתיו)
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: scheme.outline.withValues(alpha: 0.2),
                  width: 0.5,
                ),
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
        // עד 3 אירועים חופפים זה לצד זה (כמו בסמסונג); השאר ב-"+N"
        for (var k = 0; k < blocks.length; k++)
          if (laneCount[k] <= maxCols || lane[k] < maxCols - 1)
            PositionedDirectional(
              top: blocks[k].top,
              height: blocks[k].bottom - blocks[k].top,
              start: width * lane[k] / math.min(laneCount[k], maxCols) + 1,
              width: width / math.min(laneCount[k], maxCols) - 2,
              child: _Block(
                item: blocks[k].item,
                calendars: calendars,
                hourHeight: hourHeight,
                dayWidth: width,
              ),
            ),
        for (final entry in hidden.entries)
          PositionedDirectional(
            top: entry.value.map((k) => blocks[k].top).reduce(math.min),
            height: math.min(hourHeight / 2, 36),
            start: width * (maxCols - 1) / maxCols + 1,
            width: width / maxCols - 2,
            child: _MoreBlock(
              items: [for (final k in entry.value) blocks[k].item],
            ),
          ),
        if (isToday)
          PositionedDirectional(
            top: _y(now) - 1,
            start: 0,
            end: 0,
            height: 2,
            child: Semantics(
              label: 'השעה עכשיו ${hhmm(now)}',
              child: ColoredBox(color: nowLineColor(context)),
            ),
          ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  final DayItem item;
  final Map<String, CalendarInfo> calendars;
  final double hourHeight;
  final double dayWidth;
  const _Block({
    required this.item,
    required this.calendars,
    required this.hourHeight,
    required this.dayWidth,
  });

  @override
  Widget build(BuildContext context) {
    switch (item) {
      case EventItem(:final event)
          when EventActions.canMove(event, calendars[event.calendarId]):
        return EventTextScale(
          child: _DraggableEvent(
            item: item as EventItem,
            hourHeight: hourHeight,
            dayWidth: dayWidth,
          ),
        );
      case EventItem(:final event):
        final color = tunedColor(
          (item as EventItem).color,
          CalioScope.of(context).settings.colorIntensity,
        );
        final s = event.startUtc!.toLocal(), e = event.endUtc!.toLocal();
        return Semantics(
          button: true,
          label: [
            event.title,
            '${hhmm(s)} עד ${hhmm(e)}',
            if (event.tentative) 'לא ודאי',
            ...categoriesOf(CalioScope.of(context), event).map((c) => c.name),
          ].join(', '),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => openEvent(context, event),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: eventBlockDecoration(context, color),
              clipBehavior: Clip.hardEdge,
              child: eventBlockBar(
                context,
                color,
                EventBlockLabel(
                  event: event,
                  start: s,
                  end: e,
                  fg: eventBlockText(context),
                ),
              ),
            ),
          ),
        );
      case ShabbatItem(:final time):
        final c = CategoryColors.shabbat(time.kind);
        return Semantics(
          label: '${time.title} ${hhmm(time.time)}',
          button: true,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => showDayItemSheet(context, item),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(3),
              ),
              clipBehavior: Clip.hardEdge,
              // בעמודה צרה (שבוע): בלי הסמל, והשעה תמיד שלמה (לא "16" חתוך)
              child: LayoutBuilder(
                builder: (context, c) {
                  const style = TextStyle(
                    fontSize: 12,
                    color: CategoryColors.chipText,
                    fontWeight: FontWeight.w600,
                  );
                  final scaler = MediaQuery.textScalerOf(context);
                  final tp = TextPainter(
                    text: TextSpan(text: hhmm(time.time), style: style),
                    textDirection: TextDirection.ltr,
                    textScaler: scaler,
                  )..layout();
                  final timeW = tp.width;
                  tp.dispose();
                  final withIcon = c.maxWidth >= timeW + 17;
                  final full = c.maxWidth >= 80;
                  return Row(
                    children: [
                      if (withIcon) ...[
                        shabbatTimeIcon(
                          time.kind,
                          size: 14,
                          color: CategoryColors.chipText,
                        ),
                        const SizedBox(width: 3),
                      ],
                      Expanded(
                        child: full
                            // שורה אחת: השם, והשעה קטנה וחלשה (כמו בחודש של סמסונג)
                            ? Text.rich(
                                TextSpan(
                                  text: '${time.title} ',
                                  children: [
                                    TextSpan(
                                      text: hhmm(time.time),
                                      style: style.copyWith(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w400,
                                        color: CategoryColors.chipText
                                            .withValues(alpha: 0.75),
                                      ),
                                    ),
                                  ],
                                ),
                                overflow: TextOverflow.clip,
                                maxLines: 1,
                                style: style,
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(hhmm(time.time), style: style),
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

/// לשימוש בבדיקות: האם התצוגה מפחיתה תנועה.
bool timelineReduceMotion(BuildContext context) => reduceMotionOf(context);

/// אירוע בציר השעות שאפשר להזיז (לחיצה ארוכה וגרירה) ולשנות את משכו
/// (גרירת הידית בתחתית). קפיצות של 15 דקות; גרירה לצד מעבירה יום.
/// חלופה נגישה: פעולות "הקדמה/דחייה ב-15 דקות" ו"הארכה/קיצור" בקורא המסך.
class _DraggableEvent extends StatefulWidget {
  final EventItem item;
  final double hourHeight;
  final double dayWidth;
  const _DraggableEvent({
    required this.item,
    required this.hourHeight,
    required this.dayWidth,
  });

  @override
  State<_DraggableEvent> createState() => _DraggableEventState();
}

/// האירוע שנבחר בלחיצה ארוכה - רק בו מוצגת ידית שינוי המשך.
final ValueNotifier<String?> _selectedEventId = ValueNotifier(null);
Timer? _selectionTimer;

void _select(String? id) {
  _selectionTimer?.cancel();
  _selectedEventId.value = id;
  if (id != null) {
    _selectionTimer = Timer(
      const Duration(seconds: 6),
      () => _selectedEventId.value = null,
    );
  }
}

class _DraggableEventState extends State<_DraggableEvent> {
  Offset _move = Offset.zero;
  double _resize = 0;
  bool _dragging = false;

  bool get _selected => _selectedEventId.value == widget.item.event.id;

  void _onSelection() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _selectedEventId.addListener(_onSelection);
  }

  @override
  void dispose() {
    _selectedEventId.removeListener(_onSelection);
    super.dispose();
  }

  int _snapMinutes(double dy) =>
      ((dy / widget.hourHeight * 60) / 15).round() * 15;

  int _dayShift(BuildContext context) {
    if (widget.dayWidth <= 0) return 0;
    final d = (_move.dx / widget.dayWidth).round();
    // RTL: גרירה שמאלה = יום הבא
    return Directionality.of(context) == TextDirection.rtl ? -d : d;
  }

  Future<void> _commitMove() async {
    final mins = _snapMinutes(_move.dy) + _dayShift(context) * 24 * 60;
    setState(() {
      _dragging = false;
      _move = Offset.zero;
    });
    if (mins == 0) return;
    final delta = Duration(minutes: mins);
    await EventActions.shift(
      context,
      widget.item.event,
      start: delta,
      end: delta,
    );
  }

  Future<void> _commitResize() async {
    final mins = _snapMinutes(_resize);
    setState(() {
      _dragging = false;
      _resize = 0;
    });
    if (mins == 0) return;
    await EventActions.shift(
      context,
      widget.item.event,
      end: Duration(minutes: mins),
    );
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.item.event;
    final color = tunedColor(
      widget.item.color,
      CalioScope.of(context).settings.colorIntensity,
    );
    final s = event.startUtc!.toLocal(), e = event.endUtc!.toLocal();
    final previewStart = s.add(Duration(minutes: _snapMinutes(_move.dy)));
    final previewEnd = e
        .add(Duration(minutes: _snapMinutes(_move.dy)))
        .add(Duration(minutes: _snapMinutes(_resize)));
    Future<void> nudge(int startMin, int endMin) => EventActions.shift(
          context,
          event,
          start: Duration(minutes: startMin),
          end: Duration(minutes: endMin),
        );
    return Semantics(
      button: true,
      label: '${event.title}, ${hhmm(s)} עד ${hhmm(e)}',
      hint: 'לחיצה ארוכה וגרירה להזזה',
      excludeSemantics: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'הקדמה ב-15 דקות'): () =>
            nudge(-15, -15),
        const CustomSemanticsAction(label: 'דחייה ב-15 דקות'): () =>
            nudge(15, 15),
        const CustomSemanticsAction(label: 'הארכה ב-15 דקות'): () =>
            nudge(0, 15),
        const CustomSemanticsAction(label: 'קיצור ב-15 דקות'): () =>
            nudge(0, -15),
      },
      child: Transform.translate(
        offset: Offset(_move.dx, _move.dy),
        child: GestureDetector(
          onTap: () {
            _select(null);
            openEvent(context, event);
          },
          onLongPressStart: (_) {
            HapticFeedback.mediumImpact();
            _select(event.id);
            setState(() => _dragging = true);
          },
          onLongPressMoveUpdate: (d) =>
              setState(() => _move = d.offsetFromOrigin),
          onLongPressEnd: (_) => _commitMove(),
          onLongPressCancel: () => setState(() {
            _dragging = false;
            _move = Offset.zero;
          }),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                bottom: -_resize,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  decoration: eventBlockDecoration(
                    context,
                    color,
                    // נבחר לעריכה: מסגרת דקה בגוון כהה (לא לבן בולט)
                    border: _dragging || _selected
                        ? Border.all(
                            color:
                                eventBlockText(context).withValues(alpha: 0.55),
                            width: 1.5,
                          )
                        : null,
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: LayoutBuilder(
                    builder: (context, bc) => Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // סגנון "פס בצד": פס צבע בתחילת הבלוק
                        if (_barStyle(context) && bc.maxWidth >= 12)
                          Container(
                            width: 3,
                            margin: const EdgeInsetsDirectional.only(end: 4),
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                        if (event.tentative && bc.maxWidth >= 24)
                          const Padding(
                            padding: EdgeInsetsDirectional.only(end: 3),
                            child: DashedBar(
                              color: CategoryColors.chipText,
                              width: 3,
                            ),
                          ),
                        // מדבקת אירוע (כמו בתצוגת יום בסמסונג)
                        if (CalioScope.of(context).repo.stickerFor(event) !=
                                null &&
                            bc.maxWidth >= 70)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: 4,
                              top: 1,
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: StickerImage(
                                CalioScope.of(context).repo.stickerFor(event)!,
                                size: 22,
                                semantic: false,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (event.categories.isNotEmpty &&
                                  bc.maxWidth >= 24)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 2,
                                    bottom: 1,
                                  ),
                                  child: CategoryDots(
                                    colors: [
                                      for (final k in categoriesOf(
                                        CalioScope.of(context),
                                        event,
                                      ))
                                        Color(k.color),
                                    ],
                                    size: 6,
                                    outline: CategoryColors.chipText,
                                  ),
                                ),
                              Expanded(
                                child: EventBlockLabel(
                                  fg: eventBlockText(context),
                                  event: event,
                                  start: _dragging || _resize != 0
                                      ? previewStart
                                      : s,
                                  end: _dragging || _resize != 0
                                      ? previewEnd
                                      : e,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // ידית לשינוי משך: מופיעה רק אחרי לחיצה ארוכה (כמו בגוגל/אפל)
              if (_selected || _resize != 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: -_resize - 8,
                  height: 22,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) {
                      HapticFeedback.selectionClick();
                      _select(event.id);
                      setState(() => _dragging = true);
                    },
                    onVerticalDragUpdate: (d) =>
                        setState(() => _resize += d.delta.dy),
                    onVerticalDragEnd: (_) {
                      _select(event.id);
                      _commitResize();
                    },
                    child: Center(
                      child: Container(
                        width: 28,
                        height: 4,
                        decoration: BoxDecoration(
                          color: CategoryColors.chipText.withValues(
                            alpha: 0.55,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// תוכן אירוע בציר השעות: טווח השעות בראש האירוע ("11:00-12:00") ואחריו
/// השם והמקום. באירוע קצר (שורה אחת) - רק שעת ההתחלה, כדי שהשם ייראה.
class EventBlockLabel extends StatelessWidget {
  final CalEvent event;
  final DateTime start;
  final DateTime end;

  /// צבע הטקסט (כהה על בלוק מלא; צבע הטקסט הרגיל בסגנון "פס בצד")
  final Color fg;
  const EventBlockLabel({
    super.key,
    required this.event,
    required this.start,
    required this.end,
    this.fg = CategoryColors.chipText,
  });

  static const _title = TextStyle(
    fontSize: 12,
    color: CategoryColors.chipText,
    fontWeight: FontWeight.w600,
    fontFamily: chipFont,
    fontVariations: [FontVariation('wght', 650)],
    height: 1.2,
  );
  static const _time = TextStyle(
    fontSize: 11,
    color: CategoryColors.chipText,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  @override
  Widget build(BuildContext context) {
    final lineH = MediaQuery.textScalerOf(context).scale(12) * 1.2;
    final location = placeDisplay(
      CalioScope.of(context).settings,
      event.location?.trim() ?? '',
    );
    return LayoutBuilder(
      builder: (context, c) {
        // עמודה צרה (שבוע): 11 כמו בסמסונג; יום: 12
        final small = c.maxWidth < 100;
        final _title = EventBlockLabel._title.copyWith(
          color: fg,
          fontSize: small ? 11 : 12,
        );
        final _time = EventBlockLabel._time.copyWith(color: fg);
        // בלוק נמוך (פחות מ-3 שורות): שעת התחלה בתחילת הטקסט והשם ממשיך
        // לשורות שיש, בלי שורה נפרדת לטווח השעות
        final oneLine = c.maxHeight < lineH * 3;
        final fitLines = math.max(1, (c.maxHeight / lineH).floor());
        double w(String t, TextStyle st) {
          final tp = TextPainter(
            text: TextSpan(text: t, style: st),
            textDirection: TextDirection.rtl,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final r = tp.width;
          tp.dispose();
          return r;
        }

        // עמודה צרה (שבוע): השעה לא נשברת לאותיות - טווח אם נכנס, אחרת התחלה,
        // ואם גם היא לא נכנסת - בלי שעה (השעה ממילא מוקראת ונראית בציר).
        final range = '${hhmm(start)}-${hhmm(end)}';
        final time = !oneLine && w(range, _time) <= c.maxWidth
            ? range
            : (w(hhmm(start), _time) <= c.maxWidth ? hhmm(start) : null);
        final narrow = c.maxWidth < w('אבגדהו', _title);
        final withLocation =
            !narrow && location.isNotEmpty && c.maxHeight >= lineH * 3.2;
        if (narrow) {
          // שם בשורות שלמות בלבד: מילה שלא נכנסת ברוחב נחתכת בסופה (תחילתה נראית)
          // נחתך בתחתית בלי לגלוש (בלוק נמוך או טקסט מוגדל)
          return ClipRect(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (time != null)
                    Text(
                      '\u200E$time\u200E',
                      maxLines: 1,
                      softWrap: false,
                      style: _time,
                    ),
                  WordWrapText(
                    text: event.title,
                    maxLines: math.max(
                      1,
                      ((c.maxHeight / lineH) - (time == null ? 0 : 1)).floor(),
                    ),
                    style: _title,
                    strut: const StrutStyle(
                      fontSize: 12,
                      height: 1.2,
                      forceStrutHeight: true,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    if (time != null)
                      TextSpan(
                        text: oneLine
                            ? '\u200E$time\u200E '
                            : '\u200E$time\u200E\n',
                        style: _time,
                      ),
                    TextSpan(text: event.title, style: _title),
                    // המיקום ממשיך לשורות נוספות כל עוד יש מקום בבלוק
                    if (withLocation)
                      TextSpan(
                        text: '\n$location',
                        style: _time.copyWith(fontWeight: FontWeight.w400),
                      ),
                  ],
                ),
                // שורות שלמות בלבד; תחילת השם תמיד נראית (חיתוך רק בסוף)
                maxLines: oneLine ? fitLines : null,
                softWrap: true,
                overflow: TextOverflow.clip,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// יצירת אירוע מהציר: הקשה על משבצת פנויה, או לחיצה ארוכה וגרירה למטה
/// לטווח (קפיצות של 15 דקות, כמו בגוגל). משחררים - נפתח העורך עם השעות.
class _CreateLayer extends StatefulWidget {
  final CivilDate date;
  final double hourHeight;
  const _CreateLayer({required this.date, required this.hourHeight});

  @override
  State<_CreateLayer> createState() => _CreateLayerState();
}

class _CreateLayerState extends State<_CreateLayer> {
  double? _from;
  double? _to;

  /// הקשה ראשונה מסמנת שעה (כמו בסמסונג); הקשה שנייה עליה פותחת אירוע חדש.
  /// כך גלילה או נגיעה בטעות לא פותחות עורך.
  int? _pending;

  DateTime _at(int minutes) => DateTime(
        widget.date.year,
        widget.date.month,
        widget.date.day,
      ).add(Duration(minutes: minutes));

  void _open(DateTime s, DateTime e) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EventEditorPage(
            initialDate: widget.date,
            initialStart: s,
            initialEnd: e,
          ),
          fullscreenDialog: true,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // לחיצה ארוכה: ההתחלה ברבע השעה שנלחץ (19:00 / 19:15 / 19:30 / 19:45),
    // מיד שעה שלמה, וגרירה מושכת את הסוף ברבעי שעה (לא פחות מרבע שעה)
    final int? a = _from == null
        ? null
        : ((_from! / widget.hourHeight * 60 / 15).floor() * 15).clamp(
            0,
            24 * 60 - 15,
          );
    int? b;
    if (a != null) {
      final drag = ((_to! - _from!) / widget.hourHeight * 60 / 15).round() * 15;
      b = (a + 60 + drag).clamp(a + 15, 24 * 60);
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (d) {
        final hour = (d.localPosition.dy / widget.hourHeight).floor().clamp(
              0,
              23,
            );
        if (_pending != hour) {
          HapticFeedback.selectionClick();
          setState(() => _pending = hour);
          return;
        }
        setState(() => _pending = null);
        final s = _at(hour * 60);
        _open(s, s.add(const Duration(hours: 1)));
      },
      onLongPressStart: (d) {
        HapticFeedback.mediumImpact();
        setState(() {
          _pending = null;
          _from = _to = d.localPosition.dy;
        });
      },
      onLongPressMoveUpdate: (d) => setState(() => _to = d.localPosition.dy),
      onLongPressEnd: (_) {
        if (a != null) _open(_at(a), _at(b!));
        setState(() => _from = _to = null);
      },
      onLongPressCancel: () => setState(() => _from = _to = null),
      child: Stack(
        children: [
          if (_pending case final h? when a == null)
            Positioned(
              top: h * widget.hourHeight + 1,
              height: widget.hourHeight - 2,
              left: 2,
              right: 2,
              child: IgnorePointer(
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.16),
                    border: Border.all(color: scheme.primary, width: 1.5),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '+ \u200E${hhmm(_at(h * 60))}-${hhmm(_at(h * 60 + 60))}\u200E · הקשה נוספת ליצירה',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (a != null)
            Positioned(
              top: a / 60 * widget.hourHeight,
              height: (b! - a) / 60 * widget.hourHeight,
              left: 2,
              right: 2,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.18),
                    border: Border.all(color: scheme.primary, width: 2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '\u200E${hhmm(_at(a))}-${hhmm(_at(b))}\u200E · אירוע חדש',
                    maxLines: 2,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// צבע קו "עכשיו" - האדום של סמסונג (בהיר / כהה).
Color nowLineColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF76F68)
        : const Color(0xFFFF5252);

/// סגנון "פס בצד" (כמו בסמסונג): רקע בהיר בגוון האירוע ופס צבע בצד.
bool _barStyle(BuildContext context) =>
    CalioScope.of(context).settings.timelineBarStyle;

/// רקע בלוק בציר השעות: מלא בצבע, או גוון בהיר עם פס (לפי ההגדרה). פינות 3.
BoxDecoration eventBlockDecoration(
  BuildContext context,
  Color color, {
  Border? border,
}) {
  final bar = _barStyle(context);
  return BoxDecoration(
    color: bar
        ? Color.alphaBlend(
            color.withValues(alpha: 0.3),
            Theme.of(context).colorScheme.surface,
          )
        : color,
    borderRadius: BorderRadius.circular(3),
    border: border,
  );
}

/// צבע טקסט על הבלוק: כהה על צבע מלא; הצבע הרגיל של הטקסט על גוון בהיר.
Color eventBlockText(BuildContext context) => _barStyle(context)
    ? Theme.of(context).colorScheme.onSurface
    : CategoryColors.chipText;

/// בסגנון "פס בצד": פס צבע ברוחב 3 בתחילת הבלוק.
Widget eventBlockBar(BuildContext context, Color color, Widget child) {
  if (!_barStyle(context)) return child;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        width: 3,
        margin: const EdgeInsetsDirectional.only(end: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(1.5),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

/// "+N": אירועים חופפים שלא נכנסו (יותר מ-3). לחיצה פותחת את הרשימה.
class _MoreBlock extends StatelessWidget {
  final List<DayItem> items;
  const _MoreBlock({required this.items});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'עוד ${items.length} אירועים: ${items.map(itemTitle).join(', ')}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final i in items)
                  ListTile(
                    title: Text(itemTitle(i)),
                    subtitle: switch (i) {
                      EventItem(:final event) when !event.allDay => Text(
                          '${hhmm(event.startUtc!.toLocal())}-${hhmm(event.endUtc!.toLocal())}',
                        ),
                      _ => null,
                    },
                    onTap: () {
                      Navigator.pop(c);
                      switch (i) {
                        case EventItem(:final event):
                          openEvent(context, event);
                        default:
                          showDayItemSheet(context, i);
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(3),
          ),
          child: FittedBox(
            child: Text(
              '+${items.length}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
