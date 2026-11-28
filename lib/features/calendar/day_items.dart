import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/category_colors.dart';
import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/holidays.dart';
import '../../domain/jewish_day_service.dart';
import '../../domain/models.dart';
import '../../widgets/brand.dart';
import 'event_editor.dart';

/// פריט יום מאוחד לתצוגה: אירוע, משימה, מועד או זמן שבת.
sealed class DayItem {
  const DayItem();
}

class EventItem extends DayItem {
  final CalEvent event;
  final CalendarInfo? calendar;
  const EventItem(this.event, this.calendar);
  int get color => event.color ?? calendar?.color ?? 0xFF419CF5;
}

class TaskItem extends DayItem {
  final CalTask task;
  const TaskItem(this.task);
}

class HolidayItem extends DayItem {
  final String title;
  final HolidayCategory category;
  const HolidayItem(this.title, this.category);
}

class ShabbatItem extends DayItem {
  final ShabbatTime time;
  const ShabbatItem(this.time);
}

/// כל הפריטים ליום, מסודרים: מועדים, אירועי יום שלם, לפי שעה.
List<DayItem> itemsForDay(AppServices s, CivilDate d,
    {List<CalEvent>? preloaded, bool includeTasks = true}) {
  final cals = {for (final c in s.repo.calendars()) c.id: c};
  final hebcalVisible = cals['hebcal']?.visible ?? true;
  final info = s.dayInfo(d);
  final events = (preloaded ?? s.repo.eventsInRange(d, d.addDays(1)))
      .where((e) => e.occursOn(d))
      .toList();
  final out = <DayItem>[];
  if (hebcalVisible) {
    out.addAll(info.holidays.map((h) => HolidayItem(h.title, h.category)));
  }
  final allDay = events
      .where((e) => e.allDay)
      .map((e) => EventItem(e, cals[e.calendarId]));
  out.addAll(allDay);
  final timed = <(DateTime, DayItem)>[
    for (final e in events.where((e) => !e.allDay))
      (e.startUtc!.toLocal(), EventItem(e, cals[e.calendarId])),
    if (hebcalVisible)
      for (final t in info.times) (t.time.toLocal(), ShabbatItem(t)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  out.addAll(timed.map((x) => x.$2));
  if (includeTasks) out.addAll(s.repo.tasksDueOn(d).map(TaskItem.new));
  return out;
}

String itemTitle(DayItem i) => switch (i) {
      EventItem(:final event) => event.title,
      TaskItem(:final task) => task.title,
      HolidayItem(:final title) => title,
      ShabbatItem(:final time) => '${time.title} ${hhmm(time.time)}',
    };

/// רשימת פריטים ליום (סדר יום).
class DayItemsList extends StatelessWidget {
  final CivilDate date;
  final List<DayItem> items;
  final bool showDateHeader;
  const DayItemsList(
      {super.key,
      required this.date,
      required this.items,
      this.showDateHeader = true});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final heb = HebrewDate.fromCivil(date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDateHeader)
          Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: dayLongHe(date),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (services.settings.showHebrewDate)
                  TextSpan(
                      text: '  ·  ${heb.format()}',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
              ])),
            ),
          ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text('אין אירועים ביום זה',
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
        for (final i in items) DayItemTile(item: i, date: date),
      ],
    );
  }
}

class DayItemTile extends StatelessWidget {
  final DayItem item;
  final CivilDate date;
  const DayItemTile({super.key, required this.item, required this.date});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    switch (item) {
      case EventItem(:final event, :final calendar):
        final color = Color((item as EventItem).color);
        final time = event.allDay
            ? 'כל היום'
            : '${hhmm(event.startUtc!.toLocal())}-${hhmm(event.endUtc!.toLocal())}';
        return ListTile(
          leading:
              _Badge(color: color, child: const Icon(LucideIcons.calendarDays)),
          title: Text(event.title),
          subtitle: Text([
            time,
            if (calendar != null) calendar.displayName,
            if (event.location != null && event.location!.isNotEmpty)
              event.location!
          ].join(' · ')),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => EventEditorPage(existing: event),
            fullscreenDialog: true,
          )),
        );
      case TaskItem(:final task):
        return CheckboxListTile(
          value: task.done,
          onChanged: (v) => services.repo.setTaskDone(task, v ?? false),
          title: Text(
            task.title,
            style: task.done
                ? TextStyle(
                    decoration: TextDecoration.lineThrough,
                    color: scheme.onSurfaceVariant)
                : null,
          ),
          subtitle: Text(task.done ? 'משימה · הושלמה' : 'משימה'),
          controlAffinity: ListTileControlAffinity.leading,
        );
      case HolidayItem(:final title, :final category):
        return ListTile(
          leading: _Badge(
            color: CategoryColors.holiday(category),
            child: Icon(_holidayIcon(category)),
          ),
          title: Text(title),
          subtitle: Text(category.label),
        );
      case ShabbatItem(:final time):
        return ListTile(
          leading: _Badge(
            color: CategoryColors.shabbat(time.kind),
            child: time.kind == ShabbatTimeKind.havdalah
                ? const HavdalahStarsIcon()
                : const ShabbatCandlesIcon(),
          ),
          title: Text(time.title),
          trailing: Text(hhmm(time.time),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(services.settings.location.name),
        );
    }
  }
}

IconData _holidayIcon(HolidayCategory c) => switch (c) {
      HolidayCategory.fast => LucideIcons.utensilsCrossed,
      HolidayCategory.roshChodesh => LucideIcons.moon,
      HolidayCategory.modern => LucideIcons.flag,
      _ => LucideIcons.star,
    };

/// ריבוע צבעוני עם סמל כהה: הצבע מקשט, הסמל והכותרת נושאים את המשמעות.
class _Badge extends StatelessWidget {
  final Color color;
  final Widget child;
  const _Badge({required this.color, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(12)),
        child: IconTheme(
          data: const IconThemeData(color: CategoryColors.chipText, size: 22),
          child: ExcludeSemantics(child: child),
        ),
      );
}
