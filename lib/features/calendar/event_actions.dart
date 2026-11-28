import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../domain/models.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';

/// הזזה ושינוי משך של אירוע (גרירה בציר השעות, או פעולות נגישות).
/// נשמר ליעד הנכון: מקומי, יומן המכשיר או Google.
class EventActions {
  static bool canMove(CalEvent e, CalendarInfo? cal) =>
      !e.allDay && e.seriesId == null && (cal?.writable ?? true);

  static Future<bool> shift(BuildContext context, CalEvent e,
      {Duration start = Duration.zero, Duration end = Duration.zero}) async {
    final services = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ns = e.startUtc!.add(start);
    var ne = e.endUtc!.add(end);
    if (ne.difference(ns).inMinutes < 15) {
      ne = ns.add(const Duration(minutes: 15));
    }
    final moved = e.copyWith(startUtc: ns, endUtc: ne);
    try {
      if (e.calendarId.startsWith('${GoogleCalendarService.provider}:')) {
        await services.google.saveToGoogle(moved);
      } else if (e.calendarId
          .startsWith('${DeviceCalendarService.provider}:')) {
        await services.device.saveToDevice(moved);
      } else {
        services.repo.saveEvent(moved);
      }
      return true;
    } catch (err) {
      messenger.showSnackBar(SnackBar(content: Text('השינוי נכשל: $err')));
      return false;
    }
  }
}
