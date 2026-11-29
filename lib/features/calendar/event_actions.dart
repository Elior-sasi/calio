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

  static bool canMove(CalEvent e, CalendarInfo? cal) =>
      !e.allDay && e.seriesId == null && (cal?.writable ?? true);

  /// בתצוגת חודש אפשר להזיז גם אירוע של יום שלם (בימים שלמים).
  static bool canMoveDays(CalEvent e, CalendarInfo? cal) =>
      e.seriesId == null && (cal?.writable ?? true);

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
      final ns = e.startUtc!.add(start);
      var ne = e.endUtc!.add(end);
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
      messenger.showSnackBar(SnackBar(content: Text('השינוי נכשל: $err')));
      return false;
    }
  }
}
