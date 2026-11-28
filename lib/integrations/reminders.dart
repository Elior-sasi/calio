import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../app/format.dart';
import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';

/// תזכורות מקומיות לאירועים של Calio (סעיף 9). יומני האייפון ו-Google
/// מתריעים בעצמם, לכן כאן רק אירועים מקומיים - בלי כפילות.
/// iOS מגביל ל-64 התראות ממתינות, לכן נקבעות רק 60 הקרובות, ומחושבות מחדש בכל שינוי.
class ReminderScheduler {
  final CalioRepository repo;
  final CivilDate Function() today;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;
  Timer? _debounce;

  ReminderScheduler(this.repo, {required this.today}) {
    repo.addListener(schedule);
  }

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
    final t = today();
    final events = repo
        .eventsInRange(t, t.addDays(31))
        .where((e) => repo.calendar(e.calendarId)?.provider == 'local')
        .toList();
    final list = upcoming(events, DateTime.now());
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
    for (final r in list) {
      final e = r.event;
      final when = e.allDay
          ? (e.startDate == CivilDate.fromDateTime(r.at)
              ? 'היום'
              : dayLongHe(e.startDate!))
          : '${CivilDate.fromDateTime(e.startUtc!.toLocal()) == CivilDate.fromDateTime(r.at) ? 'היום' : dayLongHe(CivilDate.fromDateTime(e.startUtc!.toLocal()))} בשעה ${hhmm(e.startUtc!.toLocal())}';
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: e.sticker == null ? e.title : '${e.sticker} ${e.title}',
        body: when,
      );
    }
  }
}
