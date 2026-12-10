import 'dart:math';

import 'hebrew_date.dart';

String newId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// צבעי יומן ואירוע עם שמות (אין להסתמך על צבע בלבד - השם מוצג/מוקרא).
class NamedColor {
  final String name;
  final int value;
  const NamedColor(this.name, this.value);
}

const eventPalette = <NamedColor>[
  NamedColor('כחול', 0xFF419CF5),
  NamedColor('תכלת', 0xFF4CC3E0),
  NamedColor('סגול', 0xFF9675ED),
  NamedColor('ורוד', 0xFFE86BB0),
  NamedColor('אדום', 0xFFE5534B),
  NamedColor('כתום', 0xFFF08A4B),
  NamedColor('צהוב', 0xFFF2C14E),
  NamedColor('ליים', 0xFFB5D33D),
  NamedColor('ירוק', 0xFF5BBF5E),
  NamedColor('מנטה', 0xFF38C9A5),
  NamedColor('חום', 0xFFB08968),
  NamedColor('אפור', 0xFF8A93A6),
];

/// צבע חיצוני (Google, יומן המכשיר) מומר לצבע הקרוב ביותר בפלטה של Calio,
/// כדי שכל היומנים ייראו אחידים ויקבלו שם צבע לקורא המסך.
int snapToPalette(int argb) {
  int ch(int v, int s) => (v >> s) & 0xFF;
  var best = eventPalette.first.value;
  var bestD = 1 << 62;
  for (final c in eventPalette) {
    final dr = ch(argb, 16) - ch(c.value, 16);
    final dg = ch(argb, 8) - ch(c.value, 8);
    final db = ch(argb, 0) - ch(c.value, 0);
    // משקלים לפי רגישות העין
    final d = 3 * dr * dr + 4 * dg * dg + 2 * db * db;
    if (d < bestD) {
      bestD = d;
      best = c.value;
    }
  }
  return best;
}

String colorName(int value) => eventPalette
    .firstWhere(
      (c) => c.value == value,
      orElse: () => const NamedColor('מותאם', 0),
    )
    .name;

class CalendarInfo {
  final String id;
  final String provider; // local | hebcal | google | eventkit | unbox ...
  final String? accountId;
  final String displayName;
  final int color;
  final bool visible;
  final bool writable;
  final int sortOrder;

  const CalendarInfo({
    required this.id,
    required this.provider,
    this.accountId,
    required this.displayName,
    required this.color,
    this.visible = true,
    this.writable = true,
    this.sortOrder = 0,
  });

  CalendarInfo copyWith({
    String? displayName,
    int? color,
    bool? visible,
    int? sortOrder,
  }) =>
      CalendarInfo(
        id: id,
        provider: provider,
        accountId: accountId,
        displayName: displayName ?? this.displayName,
        color: color ?? this.color,
        visible: visible ?? this.visible,
        writable: writable,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}

/// אירוע. אירוע עם שעה נשמר ב-UTC + אזור זמן; אירוע יום שלם נשמר כתאריכים אזרחיים
/// (endDate בלעדי) ללא המרה ל-UTC - סעיף 15.3.
class CalEvent {
  final String id;
  final String calendarId;
  final String title;
  final String? description;
  final String? location;
  final bool allDay;
  final DateTime? startUtc;
  final DateTime? endUtc;
  final CivilDate? startDate;
  final CivilDate? endDateExclusive;
  final String timezone;
  final int? color;
  final String? providerEventId;
  final String? etag;
  final int revision;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// חזרה (Recurrence.encode) - רק באירועים מקומיים.
  final String? rrule;

  /// תאריכי מופעים שבוטלו (yyyy-mm-dd).
  final List<String> exdates;

  /// תזכורות: דקות לפני ההתחלה (באירוע יום שלם - לפני 09:00 של היום).
  final List<int> reminders;

  /// מדבקה / אימוג׳י שמוצגים ליד הכותרת.
  final String? sticker;

  /// ספירה לאחור עד האירוע.
  final bool countdown;

  /// קישור לפגישה מקוונת (Zoom, Google Meet, Teams...).
  final String? meetingUrl;

  /// זמן נסיעה משוער בדקות (להתראת יציאה). הערכה ידנית, לא זמן אמת.
  final int? travelMinutes;

  /// במופע של אירוע חוזר: מזהה הסדרה (האירוע השמור).
  final String? seriesId;

  /// אירוע זמני / לא ודאי (מוצג עם פס צד מקווקו).
  final bool tentative;

  /// מזהי קטגוריות (אפשר כמה במקביל).
  final List<String> categories;

  /// אירוע פרטי: הכותרת והפרטים מוסתרים עד פתיחה ב-Face ID.
  final bool isPrivate;

  /// משתתפים (Google / יומן המכשיר; באירוע מקומי - לשליחת הזמנה).
  final List<Attendee> attendees;

  /// התשובה שלי להזמנה, אם אני משתתף.
  String? get myResponse =>
      attendees.where((a) => a.self).map((a) => a.status).firstOrNull;

  /// קישור הפגישה: השדה עצמו, או קישור שזוהה במיקום/בתיאור.
  String? get joinUrl =>
      (meetingUrl == createMeetMarker ? null : meetingUrl) ??
      findMeetingUrl('${location ?? ''} ${description ?? ''}');

  bool get isRecurring => rrule != null && rrule!.isNotEmpty;

  const CalEvent({
    required this.id,
    required this.calendarId,
    required this.title,
    this.description,
    this.location,
    required this.allDay,
    this.startUtc,
    this.endUtc,
    this.startDate,
    this.endDateExclusive,
    required this.timezone,
    this.color,
    this.providerEventId,
    this.etag,
    this.revision = 1,
    required this.updatedAt,
    this.deletedAt,
    this.rrule,
    this.exdates = const [],
    this.reminders = const [],
    this.sticker,
    this.countdown = false,
    this.meetingUrl,
    this.travelMinutes,
    this.seriesId,
    this.tentative = false,
    this.categories = const [],
    this.isPrivate = false,
    this.attendees = const [],
  });

  factory CalEvent.timed({
    String? id,
    required String calendarId,
    required String title,
    required DateTime start,
    required DateTime end,
    String timezone = 'Asia/Jerusalem',
    String? description,
    String? location,
    int? color,
  }) =>
      CalEvent(
        id: id ?? newId(),
        calendarId: calendarId,
        title: title,
        description: description,
        location: location,
        allDay: false,
        startUtc: start.toUtc(),
        endUtc: end.toUtc(),
        timezone: timezone,
        color: color,
        updatedAt: DateTime.now().toUtc(),
      );

  factory CalEvent.allDayEvent({
    String? id,
    required String calendarId,
    required String title,
    required CivilDate start,
    CivilDate? endExclusive,
    String timezone = 'Asia/Jerusalem',
    String? description,
    String? location,
    int? color,
  }) =>
      CalEvent(
        id: id ?? newId(),
        calendarId: calendarId,
        title: title,
        description: description,
        location: location,
        allDay: true,
        startDate: start,
        endDateExclusive: endExclusive ?? start.addDays(1),
        timezone: timezone,
        color: color,
        updatedAt: DateTime.now().toUtc(),
      );

  /// האם האירוע נוגע ביום אזרחי מקומי נתון (לפי שעון המכשיר).
  bool occursOn(CivilDate d) {
    if (allDay) {
      return !d.isBefore(startDate!) && d.isBefore(endDateExclusive!);
    }
    final dayStart = d.toLocalDateTime();
    final dayEnd = d.addDays(1).toLocalDateTime();
    final s = startUtc!.toLocal(), e = endUtc!.toLocal();
    if (s == e) return !s.isBefore(dayStart) && s.isBefore(dayEnd);
    return s.isBefore(dayEnd) && e.isAfter(dayStart);
  }

  CalEvent copyWith({
    String? calendarId,
    String? title,
    String? description,
    String? location,
    bool? allDay,
    DateTime? startUtc,
    DateTime? endUtc,
    CivilDate? startDate,
    CivilDate? endDateExclusive,
    int? color,
    bool clearColor = false,
    DateTime? deletedAt,
    bool clearDeleted = false,
    String? rrule,
    bool clearRrule = false,
    List<String>? exdates,
    List<int>? reminders,
    String? sticker,
    bool clearSticker = false,
    bool? countdown,
    String? meetingUrl,
    bool clearMeetingUrl = false,
    int? travelMinutes,
    bool clearTravel = false,
    bool? tentative,
    List<String>? categories,
    bool? isPrivate,
    List<Attendee>? attendees,
  }) =>
      CalEvent(
        id: id,
        calendarId: calendarId ?? this.calendarId,
        title: title ?? this.title,
        description: description ?? this.description,
        location: location ?? this.location,
        allDay: allDay ?? this.allDay,
        startUtc: startUtc ?? this.startUtc,
        endUtc: endUtc ?? this.endUtc,
        startDate: startDate ?? this.startDate,
        endDateExclusive: endDateExclusive ?? this.endDateExclusive,
        timezone: timezone,
        color: clearColor ? null : (color ?? this.color),
        providerEventId: providerEventId,
        etag: etag,
        revision: revision + 1,
        updatedAt: DateTime.now().toUtc(),
        deletedAt: clearDeleted ? null : (deletedAt ?? this.deletedAt),
        rrule: clearRrule ? null : (rrule ?? this.rrule),
        exdates: exdates ?? this.exdates,
        reminders: reminders ?? this.reminders,
        sticker: clearSticker ? null : (sticker ?? this.sticker),
        countdown: countdown ?? this.countdown,
        meetingUrl: clearMeetingUrl ? null : (meetingUrl ?? this.meetingUrl),
        travelMinutes:
            clearTravel ? null : (travelMinutes ?? this.travelMinutes),
        seriesId: seriesId,
        tentative: tentative ?? this.tentative,
        categories: categories ?? this.categories,
        isPrivate: isPrivate ?? this.isPrivate,
        attendees: attendees ?? this.attendees,
      );

  /// עותק לתצוגה בלבד עם כותרת אחרת ובלי פרטים (אירוע פרטי נעול).
  CalEvent maskTitle(String t) => CalEvent(
        id: id,
        calendarId: calendarId,
        title: t,
        allDay: allDay,
        startUtc: startUtc,
        endUtc: endUtc,
        startDate: startDate,
        endDateExclusive: endDateExclusive,
        timezone: timezone,
        color: color,
        providerEventId: providerEventId,
        etag: etag,
        revision: revision,
        updatedAt: updatedAt,
        rrule: rrule,
        exdates: exdates,
        seriesId: seriesId,
        tentative: tentative,
        categories: categories,
        isPrivate: true,
      );

  /// אותו אירוע עם נתונים מקומיים (בלי לשנות גרסה/זמן עדכון).
  CalEvent copyMeta({
    required bool tentative,
    required List<String> categories,
    bool isPrivate = false,
  }) =>
      CalEvent(
        id: id,
        calendarId: calendarId,
        title: title,
        description: description,
        location: location,
        allDay: allDay,
        startUtc: startUtc,
        endUtc: endUtc,
        startDate: startDate,
        endDateExclusive: endDateExclusive,
        timezone: timezone,
        color: color,
        providerEventId: providerEventId,
        etag: etag,
        revision: revision,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
        rrule: rrule,
        exdates: exdates,
        reminders: reminders,
        sticker: sticker,
        countdown: countdown,
        meetingUrl: meetingUrl,
        travelMinutes: travelMinutes,
        seriesId: seriesId,
        tentative: tentative,
        categories: categories,
        isPrivate: isPrivate,
        attendees: attendees,
      );

  /// מופע של אירוע חוזר בתאריך נתון (שעה ומשך כמו במקור).
  CalEvent occurrenceOn(CivilDate d) {
    if (allDay) {
      final span = endDateExclusive!.fixed - startDate!.fixed;
      return _occ(d, startDate: d, endDateExclusive: d.addDays(span));
    }
    final s = startUtc!.toLocal();
    final dur = endUtc!.difference(startUtc!);
    final ns = DateTime(d.year, d.month, d.day, s.hour, s.minute);
    return _occ(d, startUtc: ns.toUtc(), endUtc: ns.add(dur).toUtc());
  }

  CalEvent _occ(
    CivilDate d, {
    DateTime? startUtc,
    DateTime? endUtc,
    CivilDate? startDate,
    CivilDate? endDateExclusive,
  }) =>
      CalEvent(
        id: '$id@${d.iso}',
        calendarId: calendarId,
        title: title,
        description: description,
        location: location,
        allDay: allDay,
        startUtc: startUtc ?? this.startUtc,
        endUtc: endUtc ?? this.endUtc,
        startDate: startDate ?? this.startDate,
        endDateExclusive: endDateExclusive ?? this.endDateExclusive,
        timezone: timezone,
        color: color,
        revision: revision,
        updatedAt: updatedAt,
        rrule: rrule,
        exdates: exdates,
        reminders: reminders,
        sticker: sticker,
        countdown: countdown,
        meetingUrl: meetingUrl,
        travelMinutes: travelMinutes,
        seriesId: id,
        tentative: tentative,
        categories: categories,
        isPrivate: isPrivate,
        attendees: attendees,
      );

  /// תאריך המופע (למופע של סדרה).
  CivilDate get occurrenceDate =>
      allDay ? startDate! : CivilDate.fromDateTime(startUtc!.toLocal());
}

/// מזהה קישור לפגישה מקוונת בטקסט חופשי.
final _meetingRe = RegExp(
  r'https?://(?:[\w-]+\.)?(?:zoom\.us|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|whereby\.com|meet\.jit\.si)/\S+',
  caseSensitive: false,
);

/// סימון זמני: "צור קישור Google Meet בשמירה" (ביומן Google בלבד).
const createMeetMarker = 'meet:create';

String? findMeetingUrl(String text) => _meetingRe.firstMatch(text)?.group(0);

/// שם השירות לפי הקישור (לכפתור "הצטרפות").
String meetingServiceName(String url) {
  final u = url.toLowerCase();
  if (u.contains('zoom.us')) return 'Zoom';
  if (u.contains('meet.google.com')) return 'Google Meet';
  if (u.contains('teams.')) return 'Teams';
  if (u.contains('webex.com')) return 'Webex';
  return 'פגישה';
}

class CalTask {
  final String id;
  final String title;
  final String? notes;
  final CivilDate? dueDate;
  final DateTime? completedAt;
  final int priority; // 0 רגיל, 1 גבוה
  final String? linkedEventId;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// תת-משימות (רשימת צעדים).
  final List<Subtask> subtasks;

  const CalTask({
    required this.id,
    required this.title,
    this.notes,
    this.dueDate,
    this.completedAt,
    this.priority = 0,
    this.linkedEventId,
    required this.updatedAt,
    this.deletedAt,
    this.subtasks = const [],
  });

  factory CalTask.create(String title, {CivilDate? due}) => CalTask(
        id: newId(),
        title: title,
        dueDate: due,
        updatedAt: DateTime.now().toUtc(),
      );

  bool get done => completedAt != null;

  CalTask copyWith({
    String? id,
    String? title,
    String? notes,
    CivilDate? dueDate,
    bool clearDue = false,
    DateTime? completedAt,
    bool clearCompleted = false,
    int? priority,
    DateTime? deletedAt,
    bool clearDeleted = false,
    List<Subtask>? subtasks,
  }) =>
      CalTask(
        id: id ?? this.id,
        title: title ?? this.title,
        notes: notes ?? this.notes,
        dueDate: clearDue ? null : (dueDate ?? this.dueDate),
        completedAt: clearCompleted ? null : (completedAt ?? this.completedAt),
        priority: priority ?? this.priority,
        linkedEventId: linkedEventId,
        updatedAt: DateTime.now().toUtc(),
        deletedAt: clearDeleted ? null : (deletedAt ?? this.deletedAt),
        subtasks: subtasks ?? this.subtasks,
      );
}

class Subtask {
  final String title;
  final bool done;
  const Subtask(this.title, {this.done = false});
  Map<String, Object> toJson() => {'t': title, 'd': done};
  factory Subtask.fromJson(Map<String, dynamic> j) =>
      Subtask(j['t'] as String? ?? '', done: j['d'] == true);
}

/// איש קשר שקושר לאירוע (מקומית): התקשרות / וואטסאפ מתוך האירוע.
class LinkedContact {
  final String name;
  final String? phone;
  const LinkedContact(this.name, this.phone);
}

/// קטגוריה לאירועים (אפשר לשייך אירוע לכמה קטגוריות).
class EventCategory {
  final String id;
  final String name;
  final int color;
  const EventCategory({
    required this.id,
    required this.name,
    required this.color,
  });
}

/// משתתף באירוע. status: needsAction / accepted / declined / tentative.
class Attendee {
  final String email;
  final String? name;
  final String status;
  final bool self;
  final bool organizer;
  const Attendee(
    this.email, {
    this.name,
    this.status = 'needsAction',
    this.self = false,
    this.organizer = false,
  });

  String get display => (name?.isNotEmpty ?? false) ? name! : email;

  String get statusLabel => switch (status) {
        'accepted' => 'מגיע/ה',
        'declined' => 'לא מגיע/ה',
        'tentative' => 'אולי',
        _ => 'לא ענה/תה',
      };

  Map<String, Object?> toJson() => {
        'e': email,
        if (name != null) 'n': name,
        's': status,
        if (self) 'me': true,
        if (organizer) 'o': true,
      };

  factory Attendee.fromJson(Map<String, dynamic> j) => Attendee(
        j['e'] as String,
        name: j['n'] as String?,
        status: j['s'] as String? ?? 'needsAction',
        self: j['me'] == true,
        organizer: j['o'] == true,
      );
}

/// קובץ מצורף לאירוע (נשמר במכשיר).
class EventAttachment {
  final String id;
  final String name;
  final String path;
  const EventAttachment(this.id, this.name, this.path);
  bool get isImage => RegExp(
        r'\.(jpe?g|png|heic|gif|webp)$',
        caseSensitive: false,
      ).hasMatch(name);
}
