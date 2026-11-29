import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/timezone.dart' as tz;

import '../app/format.dart';
import '../app/settings.dart';
import '../domain/jewish_day_service.dart';
import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';
import '../domain/zmanim.dart';
import 'links.dart';

/// תזכורות מקומיות לאירועים של Calio (סעיף 9). יומני האייפון ו-Google
/// מתריעים בעצמם, לכן כאן רק אירועים מקומיים - בלי כפילות.
/// iOS מגביל ל-64 התראות ממתינות, לכן נקבעות רק 60 הקרובות, ומחושבות מחדש בכל שינוי.
/// התראה מתוכננת (לא תלוי פלטפורמה - נבדק בבדיקות).
class PlannedNotification {
  final DateTime at;
  final String title;
  final String body;

  /// מיקום האירוע - מוסיף להתראה כפתור "ניווט" (כמו בסמסונג).
  final String? location;
  const PlannedNotification(this.at, this.title, this.body, {this.location});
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
      if ((s?.showShabbatTimes ?? false) && isShabbatTitle(e.title)) {
        return false;
      }
      return s?.remindAllCalendars ?? false;
    }).toList();
    for (final r in upcoming(events, now, max: 200)) {
      final e = r.event;
      out.add(PlannedNotification(
          r.at,
          e.isPrivate
              ? '🔒 אירוע פרטי'
              : (e.sticker == null ? e.title : '${e.sticker} ${e.title}'),
          _when(e, r.at),
          location: e.isPrivate || (e.location?.trim().isEmpty ?? true)
              ? null
              : e.location!.trim()));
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
                '${e.location == null || e.location!.isEmpty ? '' : ' · ${e.location}'}',
            location: (e.location?.trim().isEmpty ?? true)
                ? null
                : e.location!.trim()));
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
      settings: notificationInitSettings,
      onDidReceiveNotificationResponse: (r) => handleNotificationAction(_plugin, r),
      onDidReceiveBackgroundNotificationResponse: snoozeInBackground,
    );
    await _installSounds();
    _ready = true;
  }

  /// iOS מחפש צלילים מותאמים בתיקיית Library/Sounds של האפליקציה.
  Future<void> _installSounds() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      final lib = await getLibraryDirectory();
      final dir = Directory('${lib.path}/Sounds');
      await dir.create(recursive: true);
      for (final s in AlertSound.values) {
        if (s.file == null) continue;
        final f = File('${dir.path}/${s.file}.wav');
        if (await f.exists()) continue;
        final data = await rootBundle.load('assets/sounds/${s.file}.wav');
        await f.writeAsBytes(data.buffer.asUint8List());
      }
    } catch (_) {}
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
      notificationDetails: notificationDetailsFor(
          settings?.alertSound ?? AlertSound.system,
          snoozeMinutes: settings?.snoozeMinutes ?? 10),
      payload: jsonEncode({
        't': 'Calio - בדיקת התראות',
        'b': 'נודניק עובד',
        's': (settings?.alertSound ?? AlertSound.system).name,
        'm': settings?.snoozeMinutes ?? 10,
      }),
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
    // מבטלים רק את ההתראות המתוכננות - לא נודניקים שכבר נקבעו
    for (final p in await _plugin.pendingNotificationRequests()) {
      if (p.id < snoozeIdBase) await _plugin.cancel(id: p.id);
    }
    if (list.isEmpty) return;
    await _askPermission();
    final sound = settings?.alertSound ?? AlertSound.system;
    final snooze = settings?.snoozeMinutes ?? 10;
    final details = notificationDetailsFor(sound, snoozeMinutes: snooze);
    final withNav = notificationDetailsFor(sound,
        snoozeMinutes: snooze, navigation: true);
    var id = 1;
    for (final n in list) {
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(n.at, tz.local),
        notificationDetails: n.location == null ? details : withNav,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: n.title,
        body: n.body,
        payload: jsonEncode({
          't': n.title,
          'b': n.body,
          's': (settings?.alertSound ?? AlertSound.system).name,
          'm': settings?.snoozeMinutes ?? 10,
          if (n.location != null) 'loc': n.location,
          if (n.location != null) 'nav': settings?.navApp.name,
        }),
      );
    }
  }
}

/// מזהים מ-50000 ומעלה שמורים לנודניק.
const snoozeIdBase = 50000;

final notificationInitSettings = InitializationSettings(
  android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
  iOS: DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
    notificationCategories: [
      DarwinNotificationCategory('calio_event', actions: [
        DarwinNotificationAction.plain('snooze', 'נודניק'),
        DarwinNotificationAction.plain('snooze60', 'עוד שעה'),
      ]),
      // אירוע עם מיקום: גם "ניווט" (פותח את האפליקציה ומשם את הניווט)
      DarwinNotificationCategory('calio_event_nav', actions: [
        DarwinNotificationAction.plain('nav', 'ניווט',
            options: {DarwinNotificationActionOption.foreground}),
        DarwinNotificationAction.plain('snooze', 'נודניק'),
        DarwinNotificationAction.plain('snooze60', 'עוד שעה'),
      ]),
    ],
  ),
);

/// פרטי התראה לפי הצליל שנבחר (באנדרואיד ערוץ נפרד לכל צליל).
NotificationDetails notificationDetailsFor(AlertSound sound,
    {int snoozeMinutes = 10, bool navigation = false}) {
  final file = sound.file;
  return NotificationDetails(
    android: AndroidNotificationDetails(
      file == null ? 'calio_reminders' : 'calio_$file',
      file == null ? 'תזכורות' : 'תזכורות - ${sound.label}',
      channelDescription: 'תזכורות לאירועים ב-Calio',
      importance: Importance.high,
      priority: Priority.high,
      sound: file == null ? null : RawResourceAndroidNotificationSound(file),
      actions: [
        if (navigation)
          const AndroidNotificationAction('nav', 'ניווט',
              showsUserInterface: true),
        AndroidNotificationAction('snooze', 'נודניק $snoozeMinutes דק׳'),
        const AndroidNotificationAction('snooze60', 'עוד שעה'),
      ],
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      sound: file == null ? null : '$file.wav',
      categoryIdentifier: navigation ? 'calio_event_nav' : 'calio_event',
    ),
  );
}

/// פעולה מהתראה: "ניווט" פותח את אפליקציית הניווט, "נודניק" מתזמן שוב.
Future<void> handleNotificationAction(
    FlutterLocalNotificationsPlugin plugin, NotificationResponse r) async {
  if (r.actionId == 'nav') {
    final raw = r.payload;
    if (raw == null || raw.isEmpty) return;
    final p = jsonDecode(raw) as Map<String, dynamic>;
    final loc = p['loc'] as String?;
    if (loc == null || loc.isEmpty) return;
    final app = NavApp.values.firstWhere((a) => a.name == p['nav'],
        orElse: () => NavApp.googleMaps);
    await Links.navigate(loc, app);
    return;
  }
  await handleSnoozeAction(plugin, r);
}

/// לחיצה על "נודניק": אותה התראה שוב בעוד כמה דקות.
Future<void> handleSnoozeAction(
    FlutterLocalNotificationsPlugin plugin, NotificationResponse r) async {
  if (r.actionId != 'snooze' && r.actionId != 'snooze60') return;
  final raw = r.payload;
  if (raw == null || raw.isEmpty) return;
  final p = jsonDecode(raw) as Map<String, dynamic>;
  final minutes = r.actionId == 'snooze60' ? 60 : (p['m'] as int? ?? 10);
  final sound = AlertSound.values
      .firstWhere((s) => s.name == p['s'], orElse: () => AlertSound.system);
  final at = tz.TZDateTime.now(tz.UTC).add(Duration(minutes: minutes));
  await plugin.zonedSchedule(
    id: snoozeIdBase + DateTime.now().millisecondsSinceEpoch % 40000,
    scheduledDate: at,
    notificationDetails:
        notificationDetailsFor(sound,
            snoozeMinutes: p['m'] as int? ?? 10, navigation: p['loc'] != null),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    title: p['t'] as String? ?? 'Calio',
    body: '${p['b'] ?? ''} (נודניק)',
    payload: raw,
  );
}

/// נודניק כשהאפליקציה סגורה (רץ ברקע).
@pragma('vm:entry-point')
Future<void> snoozeInBackground(NotificationResponse r) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(settings: notificationInitSettings);
  await handleSnoozeAction(plugin, r);
}
