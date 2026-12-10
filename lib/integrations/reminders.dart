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

  /// התראה בולטת ("רגיש לזמן") לאירוע הזה.
  final bool urgent;

  /// מזהה אירוע שאפשר לדחות מההתראה ("לדחות בשעה"), אם בכלל.
  final String? eventId;

  /// לא להתריע בשבת ובחג (לאירוע הזה, גם בלי השתקה כללית).
  final bool pauseOnHoly;
  const PlannedNotification(
    this.at,
    this.title,
    this.body, {
    this.location,
    this.urgent = false,
    this.eventId,
    this.pauseOnHoly = false,
  });
}

/// שעת תזכורת שנבחרה למשימה (דקות מחצות), או null.
int? taskAlertMinutes(CalioRepository repo, String taskId) {
  final v = repo.setting('taskalert:$taskId');
  if (v == null || v.isEmpty) return null;
  final p = v.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  return h == null || m == null ? null : h * 60 + m;
}

/// מטפל "לדחות את האירוע" מההתראה (נקבע ב-AppServices).
Future<void> Function(String eventId, Duration by)? onDelayEvent;

/// מזהים 70000-70040: תג התאריך על האייקון (חצות בכל יום).
const badgeIdBase = 70000;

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

  ReminderScheduler(
    this.repo, {
    required this.today,
    this.settings,
    this.dayInfo,
  }) {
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
      // התראות לפי יומן (בעריכת היומן): כבוי תמיד / מופעל תמיד
      switch (repo.calendarNotify(c.id)) {
        case false:
          return false;
        case true:
          if (!((s?.showShabbatTimes ?? false) && isShabbatTitle(e.title))) {
            return true;
          }
        case null:
          break;
      }
      if (c.provider == 'local') return true;
      // זמני שבת מאפליקציה אחרת - Calio כבר מתריע עליהם בעצמו.
      if ((s?.showShabbatTimes ?? false) && isShabbatTitle(e.title)) {
        return false;
      }
      return s?.remindAllCalendars ?? false;
    }).map((e) {
      // תזכורת קבועה של היומן - לאירוע בלי תזכורת משלו
      if (e.reminders.isNotEmpty) return e;
      final m = repo.calendarDefaultAlert(e.calendarId);
      return m == null ? e : e.copyWith(reminders: [m]);
    }).toList();
    for (final r in upcoming(events, now, max: 200)) {
      final e = r.event;
      final cal = repo.calendar(e.calendarId);
      out.add(
        PlannedNotification(
          r.at,
          e.isPrivate
              ? '🔒 אירוע פרטי'
              : (e.sticker == null ? e.title : '${e.sticker} ${e.title}'),
          _when(e, r.at),
          location: e.isPrivate || (e.location?.trim().isEmpty ?? true)
              ? null
              : e.location!.trim(),
          urgent: repo.setting('urgent:${CalioRepository.metaKey(e)}') == '1',
          pauseOnHoly:
              repo.setting('pause:${CalioRepository.metaKey(e)}') == '1',
          eventId: !e.allDay && e.seriesId == null && (cal?.writable ?? false)
              ? e.id
              : null,
        ),
      );
    }
    // התראת יציאה: התחלה פחות זמן נסיעה ומרווח. הערכה ידנית - לא זמן אמת.
    if (s != null && s.transitEnabled && s.leaveReminder) {
      for (final e in events) {
        final travel = e.travelMinutes ?? 0;
        if (e.allDay || travel <= 0) continue;
        final start = e.startUtc!.toLocal();
        final at = start.subtract(Duration(minutes: travel + s.leaveMargin));
        if (!at.isAfter(now)) continue;
        out.add(
          PlannedNotification(
            at,
            'זמן לצאת: ${e.title}',
            'מתחיל ב-${hhmm(start)} · נסיעה כ-$travel דקות'
                '${e.location == null || e.location!.isEmpty ? '' : ' · ${e.location}'}',
            location: (e.location?.trim().isEmpty ?? true)
                ? null
                : e.location!.trim(),
          ),
        );
      }
    }
    if (s == null || s.taskReminders) {
      for (final task in repo.tasks(includeCompleted: false)) {
        final due = task.dueDate;
        if (due == null) continue;
        // שעת תזכורת למשימה (כמו בסמסונג); ברירת המחדל 9:00
        final hm = taskAlertMinutes(repo, task.id) ?? 9 * 60;
        final at = due.toLocalDateTime().add(Duration(minutes: hm));
        if (at.isAfter(now)) {
          out.add(
            PlannedNotification(
              at,
              'משימה: ${task.title}',
              hm == 9 * 60 ? 'להיום' : 'להיום ב-${hhmm(at)}',
            ),
          );
        }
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
                out.add(
                  PlannedNotification(
                    at,
                    'הדלקת נרות בעוד ${s.candleReminder} דקות',
                    'הדלקה ב-${hhmm(st.time)} · ${s.location.name}',
                  ),
                );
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
          final at = d.toLocalDateTime().add(
                Duration(hours: s.dailySummaryHour!),
              );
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
    // ובאירוע עם "לא להתריע בשבת ובחג" - גם בלי השתקה כללית.
    final muted = s?.muteOnShabbat ?? false;
    bool inHoly(DateTime at) =>
        holy.any((w) => !at.isBefore(w.$1) && at.isBefore(w.$2));
    final filtered =
        out.where((n) => !((muted || n.pauseOnHoly) && inHoly(n.at))).toList();
    // מה שהושתק - בהתראה אחת במוצאי שבת/חג (רק תזכורות לאירועים ומשימות)
    for (final w in holy) {
      final missed = [
        for (final n in out)
          if ((muted || n.pauseOnHoly) &&
              !n.at.isBefore(w.$1) &&
              n.at.isBefore(w.$2) &&
              !n.title.startsWith('הדלקת נרות'))
            n.title,
      ];
      if (missed.isEmpty || !w.$2.isAfter(now)) continue;
      filtered.add(
        PlannedNotification(
          w.$2,
          'במוצאי ${w.$2.weekday == DateTime.saturday ? 'שבת' : 'החג'}',
          'בזמן ${w.$2.weekday == DateTime.saturday ? 'השבת' : 'החג'}: '
              '${missed.length == 1 ? 'תזכורת אחת' : '${missed.length} תזכורות'} - '
              '${missed.take(4).join(', ')}${missed.length > 4 ? ' ועוד' : ''}',
        ),
      );
    }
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
      onDidReceiveNotificationResponse: (r) =>
          handleNotificationAction(_plugin, r),
      onDidReceiveBackgroundNotificationResponse: snoozeInBackground,
    );
    await _installSounds();
    _ready = true;
    // האפליקציה נפתחה מפעולה בהתראה ("ניווט" / "לדחות")
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final r = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) &&
        r != null &&
        (r.actionId == 'nav' || r.actionId == 'delay')) {
      await handleNotificationAction(_plugin, r);
    }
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
        snoozeMinutes: settings?.snoozeMinutes ?? 10,
      ),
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
    _debounce = Timer(
      const Duration(seconds: 1),
      () => _reschedule().catchError((Object _) {}),
    );
  }

  /// מועדי ההתראה הקרובים (ללא תלות בפלטפורמה - נבדק בבדיקות).
  static List<({DateTime at, CalEvent event})> upcoming(
    List<CalEvent> events,
    DateTime now, {
    int max = 60,
  }) {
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
    await _scheduleBadge();
    if (list.isEmpty) return;
    await _askPermission();
    final sound = settings?.alertSound ?? AlertSound.system;
    final snooze = settings?.snoozeMinutes ?? 10;
    var id = 1;
    for (final n in list) {
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(n.at, tz.local),
        notificationDetails: notificationDetailsFor(
          fullScreen: settings?.fullScreenAlerts ?? false,
          sound,
          snoozeMinutes: snooze,
          navigation: n.location != null,
          delay: n.eventId != null,
          urgent: n.urgent,
        ),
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
          if (n.eventId != null) 'eid': n.eventId,
          if (n.urgent) 'u': 1,
          if (settings?.fullScreenAlerts ?? false) 'fs': true,
        }),
      );
    }
  }

  /// התאריך של היום על אייקון האפליקציה: התראה שקטה בחצות עם מספר התג.
  Future<void> _scheduleBadge() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    for (var i = 0; i <= 40; i++) {
      await _plugin.cancel(id: badgeIdBase + i);
    }
    NotificationDetails d(int n) => NotificationDetails(
          iOS: DarwinNotificationDetails(
            presentAlert: false,
            presentBanner: false,
            presentList: false,
            presentSound: false,
            badgeNumber: n,
          ),
        );
    if (!(settings?.dateBadge ?? false)) {
      if (settings?.dateBadgeWasOn ?? false) {
        // כיבוי: התראה שקטה שמאפסת את התג
        await _plugin.show(id: badgeIdBase, notificationDetails: d(0));
        await _plugin.cancel(id: badgeIdBase);
        settings?.dateBadgeWasOn = false;
      }
      return;
    }
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(badge: true);
    settings?.dateBadgeWasOn = true;
    final now = DateTime.now();
    await _plugin.show(id: badgeIdBase, notificationDetails: d(now.day));
    await _plugin.cancel(id: badgeIdBase);
    for (var i = 1; i <= 30; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      await _plugin.zonedSchedule(
        id: badgeIdBase + i,
        scheduledDate: tz.TZDateTime.from(day, tz.local),
        notificationDetails: d(day.day),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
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
      DarwinNotificationCategory(
        'calio_event',
        actions: [
          DarwinNotificationAction.plain('snooze', 'נודניק'),
          DarwinNotificationAction.plain('snooze60', 'עוד שעה'),
        ],
      ),
      // אירוע עם מיקום: גם "ניווט"; אירוע שאפשר להזיז: גם "לדחות את האירוע"
      for (final (nav, delay) in const [
        (true, false),
        (false, true),
        (true, true),
      ])
        DarwinNotificationCategory(
          _category(nav, delay),
          actions: [
            if (nav)
              DarwinNotificationAction.plain(
                'nav',
                'ניווט',
                options: {DarwinNotificationActionOption.foreground},
              ),
            if (delay)
              DarwinNotificationAction.plain(
                'delay',
                'לדחות את האירוע בשעה',
                options: {DarwinNotificationActionOption.foreground},
              ),
            DarwinNotificationAction.plain('snooze', 'נודניק'),
            DarwinNotificationAction.plain('snooze60', 'עוד שעה'),
          ],
        ),
    ],
  ),
);

String _category(bool nav, bool delay) => nav && delay
    ? 'calio_event_nav_delay'
    : nav
        ? 'calio_event_nav'
        : delay
            ? 'calio_event_delay'
            : 'calio_event';

/// פרטי התראה לפי הצליל שנבחר (באנדרואיד ערוץ נפרד לכל צליל).
/// [urgent]: באייפון "רגיש לזמן" (עוקף מצב ריכוז), באנדרואיד ערוץ דחוף.
NotificationDetails notificationDetailsFor(
  AlertSound sound, {
  int snoozeMinutes = 10,
  bool navigation = false,
  bool delay = false,
  bool urgent = false,
  bool fullScreen = false,
}) {
  final file = sound.file;
  final channel = file == null ? 'calio_reminders' : 'calio_$file';
  final name = file == null ? 'תזכורות' : 'תזכורות - ${sound.label}';
  return NotificationDetails(
    android: AndroidNotificationDetails(
      urgent ? '${channel}_urgent' : channel,
      urgent ? '$name (בולטות)' : name,
      channelDescription: 'תזכורות לאירועים ב-Calio',
      importance: urgent ? Importance.max : Importance.high,
      priority: urgent ? Priority.max : Priority.high,
      category: urgent || fullScreen ? AndroidNotificationCategory.alarm : null,
      // התראה במסך מלא (אנדרואיד, כמו בסמסונג) - לפי ההגדרה
      fullScreenIntent: fullScreen,
      sound: file == null ? null : RawResourceAndroidNotificationSound(file),
      // באנדרואיד מוצגות עד 3 פעולות
      actions: [
        if (navigation)
          const AndroidNotificationAction(
            'nav',
            'ניווט',
            showsUserInterface: true,
          ),
        if (delay)
          const AndroidNotificationAction(
            'delay',
            'לדחות בשעה',
            showsUserInterface: true,
          ),
        AndroidNotificationAction('snooze', 'נודניק $snoozeMinutes דק׳'),
        if (!navigation || !delay)
          const AndroidNotificationAction('snooze60', 'עוד שעה'),
      ],
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      sound: file == null ? null : '$file.wav',
      categoryIdentifier: _category(navigation, delay),
      interruptionLevel:
          urgent ? InterruptionLevel.timeSensitive : InterruptionLevel.active,
    ),
  );
}

/// פעולה מהתראה: "ניווט" פותח את אפליקציית הניווט, "נודניק" מתזמן שוב.
Future<void> handleNotificationAction(
  FlutterLocalNotificationsPlugin plugin,
  NotificationResponse r,
) async {
  if (r.actionId == 'delay') {
    final raw = r.payload;
    if (raw == null || raw.isEmpty) return;
    final id = (jsonDecode(raw) as Map<String, dynamic>)['eid'] as String?;
    if (id != null) await onDelayEvent?.call(id, const Duration(hours: 1));
    return;
  }
  if (r.actionId == 'nav') {
    final raw = r.payload;
    if (raw == null || raw.isEmpty) return;
    final p = jsonDecode(raw) as Map<String, dynamic>;
    final loc = p['loc'] as String?;
    if (loc == null || loc.isEmpty) return;
    final app = NavApp.values.firstWhere(
      (a) => a.name == p['nav'],
      orElse: () => NavApp.googleMaps,
    );
    await Links.navigate(loc, app);
    return;
  }
  await handleSnoozeAction(plugin, r);
}

/// לחיצה על "נודניק": אותה התראה שוב בעוד כמה דקות.
Future<void> handleSnoozeAction(
  FlutterLocalNotificationsPlugin plugin,
  NotificationResponse r,
) async {
  if (r.actionId != 'snooze' && r.actionId != 'snooze60') return;
  final raw = r.payload;
  if (raw == null || raw.isEmpty) return;
  final p = jsonDecode(raw) as Map<String, dynamic>;
  final minutes = r.actionId == 'snooze60' ? 60 : (p['m'] as int? ?? 10);
  final sound = AlertSound.values.firstWhere(
    (s) => s.name == p['s'],
    orElse: () => AlertSound.system,
  );
  final at = tz.TZDateTime.now(tz.UTC).add(Duration(minutes: minutes));
  await plugin.zonedSchedule(
    id: snoozeIdBase + DateTime.now().millisecondsSinceEpoch % 40000,
    scheduledDate: at,
    notificationDetails: notificationDetailsFor(
      fullScreen: p['fs'] == true,
      sound,
      snoozeMinutes: p['m'] as int? ?? 10,
      navigation: p['loc'] != null,
      delay: p['eid'] != null,
      urgent: p['u'] == 1,
    ),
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
