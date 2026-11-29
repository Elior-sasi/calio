import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../app/format.dart';
import '../app/settings.dart';
import '../domain/jewish_day_service.dart';
import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';
import '../domain/zmanim.dart';

/// תזכורות מקומיות לאירועים של Calio (סעיף 9). יומני האייפון ו-Google
/// מתריעים בעצמם, לכן כאן רק אירועים מקומיים - בלי כפילות.
/// iOS מגביל ל-64 התראות ממתינות, לכן נקבעות רק 60 הקרובות, ומחושבות מחדש בכל שינוי.
/// התראה מתוכננת (לא תלוי פלטפורמה - נבדק בבדיקות).
class PlannedNotification {
  final DateTime at;
  final String title;
  final String body;
  const PlannedNotification(this.at, this.title, this.body);
}

class ReminderScheduler {
  final CalioRepository repo;
  final CivilDate Function() today;
  final AppSettings? settings;
  final JewishDayInfo Function(CivilDate)? dayInfo;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;
  Timer? _debounce;

  ReminderScheduler(this.repo,
      {required this.today, this.settings, this.dayInfo}) {
    repo.addListener(schedule);
    settings?.addListener(schedule);
  }

  /// כל ההתראות לחודש הקרוב: אירועים, משימות, הדלקת נרות, תקציר יומי - ובלי שבת וחג.
  List<PlannedNotification> plan(DateTime now) {
    final t = today();
    final s = settings;
    final out = <PlannedNotification>[];
    final events = repo.eventsInRange(t, t.addDays(31)).where((e) {
      // Calio הוא היומן הראשי: מתריע גם על יומני האייפון/המכשיר ו-Google
      // (לפי ההתראות שהוגדרו שם), רק ביומנים המוצגים.
      final c = repo.calendar(e.calendarId);
      if (c == null || !c.visible) return false;
      if (c.provider == 'local') return true;
      // זמני שבת מאפליקציה אחרת - Calio כבר מתריע עליהם בעצמו.
      if ((s?.showShabbatTimes ?? false) && shabbatTitle.hasMatch(e.title)) {
        return false;
      }
      return s?.remindAllCalendars ?? false;
    }).toList();
    for (final r in upcoming(events, now, max: 200)) {
      final e = r.event;
      out.add(PlannedNotification(
          r.at,
          e.sticker == null ? e.title : '${e.sticker} ${e.title}',
          _when(e, r.at)));
    }
    // התראת יציאה: התחלה פחות זמן נסיעה ומרווח. הערכה ידנית - לא זמן אמת.
    if (s != null && s.transitEnabled && s.leaveReminder) {
      for (final e in events) {
        final travel = e.travelMinutes ?? 0;
        if (e.allDay || travel <= 0) continue;
        final start = e.startUtc!.toLocal();
        final at = start.subtract(Duration(minutes: travel + s.leaveMargin));
        if (!at.isAfter(now)) continue;
        out.add(PlannedNotification(
            at,
            'זמן לצאת: ${e.title}',
            'מתחיל ב-${hhmm(start)} · נסיעה כ-$travel דקות'
                '${e.location == null || e.location!.isEmpty ? '' : ' · ${e.location}'}'));
      }
    }
    if (s == null || s.taskReminders) {
      for (final task in repo.tasks(includeCompleted: false)) {
        final due = task.dueDate;
        if (due == null) continue;
        final at = due.toLocalDateTime().add(const Duration(hours: 9));
        if (at.isAfter(now))
          out.add(PlannedNotification(at, 'משימה: ${task.title}', 'להיום'));
      }
    }
    final holy = <(DateTime, DateTime)>[];
    if (s != null && dayInfo != null) {
      DateTime? enter;
      for (var i = 0; i < 31; i++) {
        final d = t.addDays(i);
        for (final st in dayInfo!(d).times) {
          if (st.kind == ShabbatTimeKind.candleLighting) {
            enter = st.time;
            if (s.candleReminder > 0) {
              final at = st.time.subtract(Duration(minutes: s.candleReminder));
              if (at.isAfter(now)) {
                out.add(PlannedNotification(
                    at,
                    'הדלקת נרות בעוד ${s.candleReminder} דקות',
                    'הדלקה ב-${hhmm(st.time)} · ${s.location.name}'));
              }
            }
          } else if (st.kind == ShabbatTimeKind.havdalah && enter != null) {
            holy.add((enter, st.time));
            enter = null;
          }
        }
      }
      if (s.dailySummaryHour != null) {
        for (var i = 0; i < 14; i++) {
          final d = t.addDays(i);
          final at =
              d.toLocalDateTime().add(Duration(hours: s.dailySummaryHour!));
          if (!at.isAfter(now)) continue;
          final dayEvents = repo.eventsInRange(d, d.addDays(1));
          final tasks = repo.tasksDueOn(d).where((x) => !x.done).length;
          final body = dayEvents.isEmpty && tasks == 0
              ? 'אין אירועים היום'
              : [
                  for (final e in dayEvents.take(4))
                    e.allDay
                        ? e.title
                        : '${hhmm(e.startUtc!.toLocal())} ${e.title}',
                  if (dayEvents.length > 4) 'ועוד ${dayEvents.length - 4}',
                  if (tasks > 0) '$tasks משימות',
                ].join(' · ');
          out.add(PlannedNotification(at, 'היום ב-Calio', body));
        }
      }
    }
    // השתקה בשבת ובחג (סעיף 14): לא מתזמנים התראות בין הדלקת הנרות להבדלה.
    final muted = s?.muteOnShabbat ?? false;
    final filtered = muted
        ? out
            .where((n) =>
                !holy.any((w) => !n.at.isBefore(w.$1) && n.at.isBefore(w.$2)))
            .toList()
        : out;
    filtered.sort((a, b) => a.at.compareTo(b.at));
    return filtered.take(60).toList();
  }

  static String _when(CalEvent e, DateTime at) => e.allDay
      ? (e.startDate == CivilDate.fromDateTime(at)
          ? 'היום'
          : dayLongHe(e.startDate!))
      : '${CivilDate.fromDateTime(e.startUtc!.toLocal()) == CivilDate.fromDateTime(at) ? 'היום' : dayLongHe(CivilDate.fromDateTime(e.startUtc!.toLocal()))} בשעה ${hhmm(e.startUtc!.toLocal())}';

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  Future<void> _askPermission() async {
    if (_asked) return;
    _asked = true;
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: false, sound: true);
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// בדיקה: התראה מיידית, ומספר ההתראות שמתוזמנות כרגע.
  Future<int> sendTest() async {
    await _init();
    await _askPermission();
    await _plugin.show(
      id: 9999,
      title: 'Calio - בדיקת התראות',
      body: 'אם רואים את זה, ההתראות עובדות',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('calio_reminders', 'תזכורות',
            importance: Importance.high, priority: Priority.high),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      ),
    );
    await _reschedule();
    return (await _plugin.pendingNotificationRequests()).length;
  }

  void schedule() {
    if (!supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1),
        () => _reschedule().catchError((Object _) {}));
  }

  /// מועדי ההתראה הקרובים (ללא תלות בפלטפורמה - נבדק בבדיקות).
  static List<({DateTime at, CalEvent event})> upcoming(
      List<CalEvent> events, DateTime now,
      {int max = 60}) {
    final out = <({DateTime at, CalEvent event})>[];
    for (final e in events) {
      if (e.reminders.isEmpty) continue;
      final start = e.allDay
          ? e.startDate!.toLocalDateTime().add(const Duration(hours: 9))
          : e.startUtc!.toLocal();
      for (final m in e.reminders) {
        final at =
            e.allDay && m == 0 ? start : start.subtract(Duration(minutes: m));
        if (at.isAfter(now)) out.add((at: at, event: e));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out.take(max).toList();
  }

  Future<void> _reschedule() async {
    final list = plan(DateTime.now());
    await _init();
    await _plugin.cancelAll();
    if (list.isEmpty) return;
    await _askPermission();
    const details = NotificationDetails(
      android: AndroidNotificationDetails('calio_reminders', 'תזכורות',
          channelDescription: 'תזכורות לאירועים ב-Calio',
          importance: Importance.high,
          priority: Priority.high),
      iOS: DarwinNotificationDetails(),
    );
    var id = 1;
    for (final n in list) {
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(n.at, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: n.title,
        body: n.body,
      );
    }
  }
}
