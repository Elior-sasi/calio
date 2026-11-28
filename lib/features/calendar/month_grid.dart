import 'package:flutter/material.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import 'day_items.dart';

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
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );

    Widget row(int w) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
          header
        else
          SizedBox(height: weekdayHeaderHeight(context), child: header),
        for (var w = 0; w < weeks; w++)
          if (rowHeight == null)
            Expanded(child: row(w))
          else
            SizedBox(height: rowHeight, child: row(w)),
      ],
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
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
        child: Container(
          margin: const EdgeInsets.all(1),
          padding: const EdgeInsets.fromLTRB(2, 3, 2, 2),
          decoration: BoxDecoration(
            color: selected ? scheme.primary.withValues(alpha: 0.14) : null,
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : scheme.outline.withValues(alpha: 0.15),
              width: selected ? 2 : 0.5,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRect(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Wrap ולא Row: בטקסט מוגדל התאריך העברי יורד שורה במקום לגלוש.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 3, vertical: 1),
                      decoration: isToday
                          ? BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(10))
                          : null,
                      child: Text(
                        '${date.day}',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isToday || selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isToday ? scheme.onPrimary : fg,
                        ),
                      ),
                    ),
                    if (showHeb)
                      Text(
                        gematria(heb.day),
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 10, color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final scaler = MediaQuery.textScalerOf(context);
                    final chipH = scaler.scale(10) * 1.25 + 3;
                    final fit = (c.maxHeight / (chipH + 1)).floor().clamp(0, 8);
                    final visible = items.length <= fit
                        ? items
                        : items.take(fit > 0 ? fit - 1 : 0).toList();
                    final hidden = items.length - visible.length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final i in visible) _Chip(item: i, height: chipH),
                        if (hidden > 0 && fit > 0)
                          Text('+$hidden',
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 10,
                                  color: scheme.onSurfaceVariant)),
                      ],
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final DayItem item;
  final double height;
  const _Chip({required this.item, required this.height});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color bg, Color fg) = switch (item) {
      EventItem e => (Color(e.color).withValues(alpha: 0.22), scheme.onSurface),
      HolidayItem _ => (
          scheme.primary.withValues(alpha: 0.12),
          scheme.onSurface
        ),
      ShabbatItem _ => (Colors.transparent, scheme.onSurfaceVariant),
      TaskItem _ => (Colors.transparent, scheme.onSurface),
    };
    final bar = switch (item) {
      EventItem e => Color(e.color),
      _ => null,
    };
    return Container(
      height: height,
      margin: const EdgeInsets.only(bottom: 1),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(3)),
      clipBehavior: Clip.hardEdge,
      child: Row(
        children: [
          if (bar != null) Container(width: 3, color: bar),
          const SizedBox(width: 2),
          Expanded(
            child: Text(
              itemTitle(item),
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              style: TextStyle(fontSize: 10, color: fg, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}
