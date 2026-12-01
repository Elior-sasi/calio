import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../domain/models.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';

/// הזזה ושינוי משך של אירוע (גרירה בציר השעות, או פעולות נגישות).
/// נשמר ליעד הנכון: מקומי, יומן המכשיר או Google.
class EventActions {
  static String _when(CalEvent e) {
    if (e.allDay) return '${e.startDate!.day}.${e.startDate!.month}';
    final s = e.startUtc!.toLocal();
    return '${s.day}.${s.month} ${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')}';
  }

  /// הוספת זמן לפי השעון שעל הקיר: ימים שלמים שומרים על אותה שעה גם
  /// כשעוברים מעבר שעון קיץ/חורף (הוספה של 24 שעות הזיזה את האירוע בשעה)
  static DateTime addWall(DateTime utc, Duration d) {
    final l = utc.toLocal();
    final days = d.inDays;
    final rest = d - Duration(days: days);
    return DateTime(l.year, l.month, l.day + days, l.hour, l.minute, l.second)
        .add(rest)
        .toUtc();
  }

  static bool canMove(CalEvent e, CalendarInfo? cal) =>
      !e.allDay && e.seriesId == null && (cal?.writable ?? true);

  /// בתצוגת חודש אפשר להזיז גם אירוע של יום שלם (בימים שלמים).
  static bool canMoveDays(CalEvent e, CalendarInfo? cal) =>
      e.seriesId == null && (cal?.writable ?? true);

  /// עותק של האירוע בהפרש ימים (לאותו יומן אם אפשר לכתוב בו, אחרת לאישי).
  static Future<bool> copyShifted(
      BuildContext context, CalEvent e, Duration days,
      {bool quiet = false}) async {
    final services = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final writable = services.repo.calendar(e.calendarId)?.writable ?? true;
    final calId = writable ? e.calendarId : 'local-personal';
    final copy = e.allDay
        ? CalEvent.allDayEvent(
            calendarId: calId,
            title: e.title,
            start: e.startDate!.addDays(days.inDays),
            endExclusive: e.endDateExclusive!.addDays(days.inDays),
            location: e.location,
            description: e.description)
        : CalEvent.timed(
            calendarId: calId,
            title: e.title,
            start: addWall(e.startUtc!, days).toLocal(),
            end: addWall(e.endUtc!, days).toLocal(),
            location: e.location,
            description: e.description);
    final full = copy.copyWith(
        color: e.color,
        sticker: e.sticker,
        reminders: e.reminders,
        categories: e.categories,
        tentative: e.tentative,
        meetingUrl: e.meetingUrl);
    try {
      if (calId.startsWith('${GoogleCalendarService.provider}:')) {
        await services.google.saveToGoogle(full);
      } else if (calId.startsWith('${DeviceCalendarService.provider}:')) {
        await services.device.saveToDevice(full);
      } else {
        services.repo.saveEvent(full);
      }
      if (!quiet) {
        messenger.showSnackBar(
            SnackBar(content: Text('"${e.title}" הועתק ל-${_when(full)}')));
      }
      return true;
    } catch (err) {
      if (!quiet) {
        messenger.showSnackBar(SnackBar(content: Text('לא הועתק: $err')));
      }
      return false;
    }
  }

  static Future<bool> shift(BuildContext context, CalEvent e,
      {Duration start = Duration.zero,
      Duration end = Duration.zero,
      bool offerUndo = true}) async {
    final services = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final CalEvent moved;
    if (e.allDay) {
      moved = e.copyWith(
          startDate: e.startDate!.addDays(start.inDays),
          endDateExclusive: e.endDateExclusive!.addDays(end.inDays));
    } else {
      final ns = addWall(e.startUtc!, start);
      var ne = addWall(e.endUtc!, end);
      if (ne.difference(ns).inMinutes < 15) {
        ne = ns.add(const Duration(minutes: 15));
      }
      moved = e.copyWith(startUtc: ns, endUtc: ne);
    }
    try {
      if (e.calendarId.startsWith('${GoogleCalendarService.provider}:')) {
        await services.google.saveToGoogle(moved);
      } else if (e.calendarId
          .startsWith('${DeviceCalendarService.provider}:')) {
        await services.device.saveToDevice(moved);
      } else {
        services.repo.saveEvent(moved);
      }
      if (offerUndo && context.mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
          persist: false, duration: const Duration(seconds: 5),
          content: Text('"${e.title}" הוזז ל-${_when(moved)}'),
          action: SnackBarAction(
            label: 'ביטול',
            onPressed: () => shift(context, moved,
                start: -start, end: -end, offerUndo: false),
          ),
        ));
      }
      return true;
    } catch (err) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text('השינוי נכשל: $err')));
      return false;
    }
  }
}
