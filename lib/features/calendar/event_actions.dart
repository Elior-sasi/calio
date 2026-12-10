import 'package:flutter/material.dart';

import '../../widgets/error_snack.dart';
import '../../app/services.dart';
import '../../domain/models.dart';
import '../../domain/quick_add.dart';
import '../../domain/hebrew_date.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';
import 'recurring_scope.dart';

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
    return DateTime(
      l.year,
      l.month,
      l.day + days,
      l.hour,
      l.minute,
      l.second,
    ).add(rest).toUtc();
  }

  /// אירוע חוזר זז גם הוא - בשחרור נשאלים "רק האירוע הזה / הזה והבאים /
  /// כל האירועים" (כמו ב-Google וסמסונג).
  static bool canMove(CalEvent e, CalendarInfo? cal) =>
      !e.allDay && (cal?.writable ?? true);

  /// בתצוגת חודש אפשר להזיז גם אירוע של יום שלם (בימים שלמים).
  static bool canMoveDays(CalEvent e, CalendarInfo? cal) =>
      cal?.writable ?? true;

  /// עותק עצמאי (מזהה חדש, לא חלק מסדרה) של מופע.
  static CalEvent detached(CalEvent e, {String? rrule}) => CalEvent(
        id: newId(),
        calendarId: e.calendarId,
        title: e.title,
        description: e.description,
        location: e.location,
        allDay: e.allDay,
        startUtc: e.startUtc,
        endUtc: e.endUtc,
        startDate: e.startDate,
        endDateExclusive: e.endDateExclusive,
        timezone: e.timezone,
        color: e.color,
        updatedAt: DateTime.now().toUtc(),
        rrule: rrule,
        reminders: e.reminders,
        sticker: e.sticker,
        countdown: e.countdown,
        meetingUrl: e.meetingUrl,
        travelMinutes: e.travelMinutes,
        tentative: e.tentative,
        categories: e.categories,
        isPrivate: e.isPrivate,
      );

  /// הוספה מהירה מהשורה בתחתית החודש (כמו בסמסונג): "פגישה עם רוי מחר ב-5".
  /// בלי תאריך - ביום המסומן; בלי שעה - אירוע של יום שלם. נשמר ביומן ברירת
  /// המחדל, עם התזכורות הרגילות. מחזיר את האירוע (או null).
  static Future<CalEvent?> quickCreate(
    BuildContext context,
    String text,
    CivilDate fallback,
  ) async {
    final s = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final q = QuickAdd.parse(text, s.calendar.today);
    final title = q.title.trim().isEmpty ? text.trim() : q.title.trim();
    if (title.isEmpty) return null;
    final def = s.settings.defaultCalendarId;
    final calId = def != null && (s.repo.calendar(def)?.writable ?? false)
        ? def
        : 'local-personal';
    final d = q.date ?? fallback;
    final CalEvent base;
    if (q.hasTime) {
      final start = DateTime(d.year, d.month, d.day, q.hour!, q.minute ?? 0);
      base = CalEvent.timed(
        calendarId: calId,
        title: title,
        start: start,
        end: start.add(Duration(minutes: q.durationMinutes ?? 60)),
      );
    } else {
      base = CalEvent.allDayEvent(calendarId: calId, title: title, start: d);
    }
    final e = base.copyWith(
      rrule: q.repeat?.encode(),
      reminders: q.hasTime
          ? s.settings.defaultReminders
          : s.settings.defaultAllDayReminders,
    );
    try {
      if (calId.startsWith('${GoogleCalendarService.provider}:')) {
        await s.google.saveToGoogle(e);
      } else if (calId.startsWith('${DeviceCalendarService.provider}:')) {
        await s.device.saveToDevice(e);
      } else {
        s.repo.saveEvent(e);
      }
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 5),
          content: Text('נוסף: "$title" ${_when(e)}'),
        ),
      );
      return e;
    } catch (err) {
      showErrorSnack(messenger, s, 'לא נוסף', err);
      return null;
    }
  }

  /// עותק של האירוע בהפרש ימים (לאותו יומן אם אפשר לכתוב בו, אחרת לאישי).
  static Future<bool> copyShifted(
    BuildContext context,
    CalEvent e,
    Duration days, {
    bool quiet = false,
  }) async {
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
            description: e.description,
          )
        : CalEvent.timed(
            calendarId: calId,
            title: e.title,
            start: addWall(e.startUtc!, days).toLocal(),
            end: addWall(e.endUtc!, days).toLocal(),
            location: e.location,
            description: e.description,
          );
    final full = copy.copyWith(
      color: e.color,
      sticker: e.sticker,
      reminders: e.reminders,
      categories: e.categories,
      tentative: e.tentative,
      meetingUrl: e.meetingUrl,
    );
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
          SnackBar(content: Text('"${e.title}" הועתק ל-${_when(full)}')),
        );
      }
      return true;
    } catch (err) {
      if (!quiet) {
        showErrorSnack(messenger, services, 'לא הועתק', err);
      }
      return false;
    }
  }

  static Future<bool> shift(
    BuildContext context,
    CalEvent e, {
    Duration start = Duration.zero,
    Duration end = Duration.zero,
    bool offerUndo = true,
  }) async {
    final services = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // אירוע חוזר: איזה חלק מהסדרה זז
    var span = 'one';
    final series = e.seriesId == null ? null : services.repo.event(e.seriesId!);
    final deviceRule =
        e.calendarId.startsWith('${DeviceCalendarService.provider}:') &&
            DeviceCalendarService.ruleOf(services.repo, e) != null;
    if (offerUndo && (series != null || deviceRule)) {
      final picked = await askRecurringScope(
        context,
        save: true,
        subtitle: e.title,
      );
      if (picked == null) return false;
      span = picked;
    }
    final CalEvent moved;
    if (e.allDay) {
      moved = e.copyWith(
        startDate: e.startDate!.addDays(start.inDays),
        endDateExclusive: e.endDateExclusive!.addDays(end.inDays),
      );
    } else {
      final ns = addWall(e.startUtc!, start);
      var ne = addWall(e.endUtc!, end);
      if (ne.difference(ns).inMinutes < 15) {
        ne = ns.add(const Duration(minutes: 15));
      }
      moved = e.copyWith(startUtc: ns, endUtc: ne);
    }
    try {
      if (series != null) {
        // סדרה של Calio
        final d = e.occurrenceDate;
        switch (span) {
          case 'one':
            services.repo.skipOccurrence(series.id, d);
            services.repo.saveEvent(detached(moved));
          case 'next':
            services.repo.endSeriesBefore(series.id, d);
            services.repo.saveEvent(detached(moved, rrule: series.rrule));
          default:
            // כל האירועים: כל הסדרה זזה באותו הפרש
            services.repo.saveEvent(
              series.allDay
                  ? series.copyWith(
                      startDate: series.startDate!.addDays(start.inDays),
                      endDateExclusive: series.endDateExclusive!.addDays(
                        end.inDays,
                      ),
                    )
                  : series.copyWith(
                      startUtc: addWall(series.startUtc!, start),
                      endUtc: addWall(series.endUtc!, end),
                    ),
            );
        }
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(content: Text('"${e.title}" הוזז ל-${_when(moved)}')),
        );
        return true;
      }
      if (e.calendarId.startsWith('${GoogleCalendarService.provider}:')) {
        await services.google.saveToGoogle(moved);
      } else if (e.calendarId.startsWith(
        '${DeviceCalendarService.provider}:',
      )) {
        await services.device.saveToDevice(moved, span: span);
      } else {
        services.repo.saveEvent(moved);
      }
      // ביטול של הזזת סדרה (הבאים / כולם) - לא דרך "ביטול"; יש עריכה
      if (offerUndo && span == 'one' && context.mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
            persist: false,
            duration: const Duration(seconds: 5),
            content: Text('"${e.title}" הוזז ל-${_when(moved)}'),
            action: SnackBarAction(
              label: 'ביטול',
              onPressed: () => shift(
                context,
                moved,
                start: -start,
                end: -end,
                offerUndo: false,
              ),
            ),
          ),
        );
      }
      return true;
    } catch (err) {
      showErrorSnack(messenger, services, 'השינוי נכשל', err);
      return false;
    }
  }
}
