import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../widgets/glass.dart';

import '../../app/category_colors.dart';
import '../../app/format.dart';
import '../../app/settings.dart';
import '../../app/services.dart';
import '../../data/repositories.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/color_rules.dart';
import '../../domain/holidays.dart';
import '../../domain/jewish_day_service.dart';
import '../../domain/models.dart';
import '../../domain/recurrence.dart';
import '../../domain/zmanim.dart';
import '../../widgets/brand.dart';
import '../../widgets/event_marks.dart';
import '../../integrations/links.dart';
import '../../integrations/privacy_lock.dart';
import '../../widgets/event_map.dart';
import 'event_actions.dart';
import 'event_editor.dart';
import '../../app/theme.dart' show dangerColor;
import 'event_preview.dart';
import 'illustrations.dart';
import 'stickers.dart';
import '../settings/settings_page.dart' show ShabbatSettingsPage;

/// פריט יום מאוחד לתצוגה: אירוע, משימה, מועד או זמן שבת.
sealed class DayItem {
  const DayItem();
}

class EventItem extends DayItem {
  final CalEvent event;
  final CalendarInfo? calendar;

  /// צבע מכלל צביעה אוטומטית (כשאין צבע ידני).
  final int? ruleColor;

  /// אותו אירוע ביומנים נוספים (כפילויות שאוחדו, כמו בסמסונג).
  final List<CalendarInfo> alsoIn;
  const EventItem(
    this.event,
    this.calendar, {
    this.ruleColor,
    this.alsoIn = const [],
  });
  int get color =>
      event.color ??
      ruleColor ??
      (isBirthdayCalendar(calendar) ? birthdayColor : null) ??
      calendar?.color ??
      0xFF419CF5;

  /// כותרת להצגה: יום הולדת מקבל 🎂 (לא מזהים לפי צבע בלבד).
  String get displayTitle {
    if (!isBirthdayCalendar(calendar)) return event.title;
    final t = shortBirthdayTitle(event.title);
    return t.contains('🎂') ? t : '🎂 $t';
  }
}

/// אירוע של כמה ימים: (יום נוכחי, סך הימים), או null לאירוע של יום אחד.
(int, int)? multiDayPosition(CalEvent e, CivilDate d) {
  final CivilDate first, lastIncl;
  if (e.allDay) {
    first = e.startDate!;
    lastIncl = e.endDateExclusive!.addDays(-1);
  } else {
    final s = e.startUtc!.toLocal(), en = e.endUtc!.toLocal();
    first = CivilDate.fromDateTime(s);
    // סיום בחצות בדיוק לא נחשב כיום נוסף
    final endMoment = en.subtract(const Duration(microseconds: 1));
    lastIncl = en.isAfter(s) ? CivilDate.fromDateTime(endMoment) : first;
  }
  final total = lastIncl.fixed - first.fixed + 1;
  if (total < 2) return null;
  return (d.fixed - first.fixed + 1, total);
}

/// מפתח לזיהוי אותו אירוע ביומנים שונים: שם (בלי רווחים ואותיות גדולות) וזמן.
String dupKey(CalEvent e) {
  final t = e.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return e.allDay
      ? '$t|${e.startDate!.iso}|${e.endDateExclusive!.iso}'
      : '$t|${e.startUtc!.millisecondsSinceEpoch}|${e.endUtc!.millisecondsSinceEpoch}';
}

/// היומנים הנוספים שבהם מופיע אותו אירוע (למסך הצפייה).
List<CalendarInfo> duplicateCalendarsOf(AppServices s, CalEvent e) {
  final d =
      e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
  final k = dupKey(e);
  final cals = {for (final c in s.repo.calendars()) c.id: c};
  return [
    for (final x in s.repo.eventsInRange(d, d.addDays(1)))
      if (x.calendarId != e.calendarId &&
          dupKey(x) == k &&
          cals[x.calendarId] != null)
        cals[x.calendarId]!,
  ];
}

/// מדבקה ליום (כמו בסמסונג), או null.
String? dayStickerOf(CalioRepository repo, CivilDate d) {
  final v = repo.setting('daysticker:${d.iso}');
  return (v == null || v.isEmpty) ? null : v;
}

/// ורוד לימי הולדת - מכל המקורות (אנשי קשר, לוח ימי ההולדת של האייפון / Google).
const birthdayColor = 0xFFF48FB1;

/// כותרת קצרה ליום הולדת מלוח ימי ההולדת של האייפון/Google, השם קודם:
/// "יום הולדת 18 של אופק בלוח השנה העברי" -> "אופק 18 · עברי".
/// כותרת לחלון האירוע: "יום הולדת עברי 27 - נהוראי גניש" (בלי "בלוח השנה העברי").
String birthdayPreviewTitle(String title) {
  // שם קצר (עד 2 מילים) לא נשבר באמצע ("איתי / ברקה"); שם ארוך - נשבר בין
  // מילים כרגיל, אחרת הוא נחתך באמצע מילה ("המג / ניב")
  String keep(String name) {
    final n = name.trim();
    return n.split(RegExp(r'\s+')).length <= 2
        ? n.replaceAll(' ', '\u00A0')
        : n;
  }

  String out(String name, String? age, bool heb) =>
      'יום הולדת${heb ? ' עברי' : ''}${age != null ? ' $age' : ''} · ${keep(name)}';
  final t = title.replaceAll('🎂', '').trim();
  // של Calio: "איתי ברקה (24)" / "איתי ברקה - יום הולדת עברי (24)"
  final calio =
      RegExp(r'^(.+?)( - יום הולדת עברי)?(?: \((\d+)\))?$').firstMatch(t);
  if (calio != null && (calio[2] != null || calio[3] != null)) {
    return out(calio[1]!, calio[3], calio[2] != null);
  }
  // של האייפון: "יום הולדת 27 של ... בלוח השנה העברי"
  final short = shortBirthdayTitle(t);
  if (short == t) return title;
  final m = RegExp(r'^(.+?)(?: (\d+))?(\u00A0·\u00A0עברי)?$').firstMatch(short);
  if (m == null) return title;
  return out(m[1]!, m[2], m[3] != null);
}

String shortBirthdayTitle(String title) {
  // האייפון עוטף מספרים בסימני כיוון (U+2068..U+2069 וכו׳) - מסירים לפני ההתאמה
  final t = title
      .replaceAll(RegExp('[\u200E\u200F\u202A-\u202E\u2066-\u2069]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final heb = RegExp(
    r'בלוח השנה העברי|on the Hebrew Calendar',
    caseSensitive: false,
  ).hasMatch(t);
  String? name, age;
  final he = RegExp(
    r'^יום (?:ה)?הולדת(?:\s+(\d+))?\s+(?:של|ל)\s*(.+?)(?:\s+בלוח השנה העברי)?$',
  ).firstMatch(t);
  final en = RegExp(
    r"^(.+?)[’']s?\s+(?:(\d+)\w*\s+)?Birthday(?:\s+on the Hebrew Calendar)?$",
    caseSensitive: false,
  ).firstMatch(t);
  if (he != null) {
    age = he[1];
    name = he[2];
  } else if (en != null) {
    name = en[1];
    age = en[2];
  }
  if (name == null) {
    // של Calio: "🎂 שם - יום הולדת עברי (27)" -> "🎂 שם · עברי (27)"
    // (רווחים קשיחים: "· עברי" לא נשבר מהשם)
    final c = RegExp(r'^(.*?) - יום הולדת עברי((?: \(\d+\))?)$').firstMatch(t);
    if (c != null) return '${c[1]}\u00A0·\u00A0עברי${c[2]}';
    return t;
  }
  return [name.trim(), if (age != null) age].join(' ') +
      (heb ? '\u00A0·\u00A0עברי' : '');
}

/// יום הולדת מיומן ימי ההולדת של האייפון / Google כשימי ההולדת של Calio
/// (מאנשי הקשר) פעילים - הם מחליפים אותו, אחרת כל יום הולדת מופיע פעמיים.
/// אותו כלל בלוח, בחיפוש ובווידג׳טים.
bool replacedBirthday(AppServices s, CalEvent e) =>
    s.birthdays.enabled &&
    e.calendarId != 'birthdays:contacts' &&
    isBirthdayCalendar(s.repo.calendar(e.calendarId));

bool isBirthdayCalendar(CalendarInfo? c) {
  if (c == null) return false;
  if (c.id == 'birthdays:contacts') return true;
  final n = c.displayName.trim().toLowerCase();
  return n == 'ימי הולדת' || n == 'birthdays' || n == 'יומן ימי הולדת';
}

/// צבע אירוע לפי "עוצמת צבעים" בהגדרות. הטקסט על הצ׳יפ כהה - גם בהירים וגם
/// חזקים שומרים על בהירות מספקת לניגודיות.
Color tunedColor(int argb, ColorIntensity k) {
  final c = Color(argb);
  if (k == ColorIntensity.normal) return c;
  final h = HSLColor.fromColor(c);
  return k == ColorIntensity.muted
      ? h
          .withSaturation((h.saturation * 0.55).clamp(0, 1))
          .withLightness((h.lightness + 0.1).clamp(0, 0.88))
          .toColor()
      : h
          .withSaturation((h.saturation * 1.25).clamp(0, 1))
          .withLightness(h.lightness.clamp(0.55, 0.8))
          .toColor();
}

/// גודל כותרות האירועים מההגדרות, מעל גודל הטקסט של הטלפון.
class EventTextScale extends StatelessWidget {
  final Widget child;
  const EventTextScale({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final f = CalioScope.of(context).settings.eventTextSize;
    if (f == 1.0) return child;
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(
        textScaler: TextScaler.linear(mq.textScaler.scale(10) / 10 * f),
      ),
      child: child,
    );
  }
}

class TaskItem extends DayItem {
  final CalTask task;

  /// מועד עתידי של משימה חוזרת (התצוגה בלבד - [task] היא המשימה הפתוחה של
  /// הסדרה), או null למשימה רגילה.
  final CivilDate? upcoming;
  const TaskItem(this.task, {this.upcoming});

  bool get done => upcoming == null && task.done;
}

/// סימון "בוצע" / ביטול. מועד עתידי של משימה חוזרת - מסומן מראש.
Future<void> toggleTaskItem(AppServices s, TaskItem i) => i.upcoming != null
    ? s.tasks.completeAhead(i.task, i.upcoming!)
    : s.tasks.setDone(i.task, !i.task.done);

/// תיאור המצב להקראה ("בוצעה" / "חוזרת, מועד עתידי").
String taskStateLabel(TaskItem i) => i.upcoming != null
    ? ', משימה חוזרת, מועד עתידי'
    : i.task.done
        ? ', בוצעה'
        : '';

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
List<DayItem> itemsForDay(
  AppServices s,
  CivilDate d, {
  List<CalEvent>? preloaded,
  bool includeTasks = true,
}) {
  final cals = {for (final c in s.repo.calendars()) c.id: c};
  final hebcalVisible = cals['hebcal']?.visible ?? true;
  final info = s.dayInfo(d);
  final locked = !s.privacy.unlocked;
  final events = (preloaded ?? s.repo.eventsInRange(d, d.addDays(1)))
      .where((e) => e.occursOn(d))
      .where((e) => !(s.settings.hideDeclined && e.myResponse == 'declined'))
      // ימי הולדת מאנשי הקשר של Calio מחליפים את יומן ימי ההולדת של האייפון
      // (אחרת כל יום הולדת מופיע פעמיים)
      .where(
        (e) => !(s.birthdays.enabled &&
            e.calendarId != 'birthdays:contacts' &&
            isBirthdayCalendar(cals[e.calendarId])),
      )
      .map((e) => e.isPrivate && locked ? maskPrivate(e) : e)
      .toList();
  // איחוד כפילויות: אותו שם ואותו זמן ביומנים שונים (למשל אייפון וגם Google)
  final dupOf = <CalEvent, List<CalendarInfo>>{};
  final kept = <String, CalEvent>{};
  final unique = <CalEvent>[];
  // איזה עותק מוצג - קבוע, לא לפי סדר הטעינה (אחרת בחודש רואים את עותק
  // Google בסגול ובחלון היום את עותק האייפון באדום): Calio, אחר כך Google
  // הישיר, אחר כך האייפון; ובתוך אותו סוג - לפי מזהה היומן.
  int rank(CalEvent e) => e.calendarId.startsWith('google:')
      ? 1
      : e.calendarId.startsWith('device:')
          ? 2
          : 0;
  bool better(CalEvent a, CalEvent b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r < 0 : a.calendarId.compareTo(b.calendarId) < 0;
  }

  for (final e in events) {
    final k = dupKey(e);
    final first = kept[k];
    if (first != null && first.calendarId != e.calendarId) {
      if (better(e, first)) {
        // העותק הזה מחליף את הקודם; הקודם עובר ל"גם ב..."
        final moved = dupOf.remove(first) ?? [];
        final fc = cals[first.calendarId];
        dupOf[e] = [...moved, if (fc != null) fc];
        unique[unique.indexOf(first)] = e;
        kept[k] = e;
      } else {
        final c = cals[e.calendarId];
        if (c != null) (dupOf[first] ??= []).add(c);
      }
      continue;
    }
    kept[k] = e;
    unique.add(e);
  }
  events
    ..clear()
    ..addAll(unique);
  final catMap = {for (final c in s.repo.categories()) c.id: c};
  final rules = s.settings.colorRules;
  EventItem item(CalEvent e) => EventItem(
        e,
        cals[e.calendarId],
        ruleColor: rules.isEmpty ? null : ruleColorFor(e, rules, catMap),
        alsoIn: dupOf[e] ?? const [],
      );
  final out = <DayItem>[];
  if (clockChangeOn(d) case final t?) {
    out.add(HolidayItem(t, HolidayCategory.modern));
  }
  if (hebcalVisible) {
    out.addAll(info.holidays.map((h) => HolidayItem(h.title, h.category)));
  }
  // יומן שסומן ב"ניקוי כפילויות": מוסתרים רק הדברים ש-Calio כבר מציגה
  // (זמני שבת, חגים, ימי הולדת) - שאר האירועים שלו נשארים
  final normHol = {for (final h in info.holidays) _dupNorm(h.title)};
  bool hiddenDup(CalEvent e) {
    final c = cals[e.calendarId];
    if (c == null || s.repo.setting('hidedups:${c.id}') != '1') return false;
    if (isShabbatTitle(e.title)) return true;
    if (s.birthdays.enabled && isBirthdayCalendar(c)) return true;
    if (e.allDay) {
      final t = _dupNorm(e.title);
      return t.isNotEmpty && normHol.any((h) => h.contains(t) || t.contains(h));
    }
    return false;
  }

  final shown = [
    for (final e in events)
      if (!hiddenDup(e)) e,
  ];
  final allDay = shown.where((e) => e.allDay).map(item);
  out.addAll(allDay);
  // כפילויות: אירועי "צאת שבת"/"הדלקת נרות" שאפליקציה אחרת כתבה ליומן
  // מוסתרים כשזמני השבת של Calio כבר מוצגים באותו יום.
  bool duplicateOfShabbat(CalEvent e) {
    if (!hebcalVisible || info.times.isEmpty) return false;
    if (!isShabbatTitle(e.title)) return false;
    final st = e.startUtc!;
    return info.times.any(
      (t) => t.time.toUtc().difference(st).inMinutes.abs() <= 90,
    );
  }

  final timed = <(DateTime, DayItem)>[
    for (final e in shown.where((e) => !e.allDay && !duplicateOfShabbat(e)))
      (e.startUtc!.toLocal(), item(e)),
    if (hebcalVisible)
      for (final t in info.times) (t.time.toLocal(), ShabbatItem(t)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  out.addAll(timed.map((x) => x.$2));
  if (includeTasks) {
    out.addAll(
      s.repo
          .tasksDueOn(d)
          .where((t) => s.settings.showCompletedTasks || !t.done)
          .map(TaskItem.new),
    );
    // מועדים עתידיים של משימות חוזרות (כמו בסמסונג ובאייפון)
    out.addAll(s.tasks.upcomingOn(d).map((t) => TaskItem(t, upcoming: d)));
  }
  return out;
}

String _dupNorm(String t) =>
    t.replaceAll(RegExp(r'[^\u05D0-\u05EAa-zA-Z0-9]+'), ' ').trim();

/// מעבר שעון קיץ/חורף ביום הזה (לפי אזור הזמן של הטלפון), או null.
String? clockChangeOn(CivilDate d) {
  final a = DateTime(d.year, d.month, d.day).timeZoneOffset;
  final b = DateTime(d.year, d.month, d.day, 23, 59).timeZoneOffset;
  if (a == b) return null;
  return b > a
      ? '🕐 שעון קיץ: השעון זז שעה קדימה'
      : '🕐 שעון חורף: השעון זז שעה אחורה';
}

/// הקטגוריות של אירוע (לפי הסדר שנשמר).
List<EventCategory> categoriesOf(AppServices s, CalEvent e) {
  if (e.categories.isEmpty) return const [];
  final all = {for (final c in s.repo.categories()) c.id: c};
  return [
    for (final id in e.categories)
      if (all[id] != null) all[id]!,
  ];
}

String itemTitle(DayItem i) => switch (i) {
      EventItem(:final event) => event.sticker == null
          ? i.displayTitle
          : '${event.sticker} ${i.displayTitle}',
      TaskItem(:final task) => task.title,
      HolidayItem(:final title) => title,
      ShabbatItem(:final time) => '${time.title} ${hhmm(time.time)}',
    };

/// רשימת פריטים ליום (סדר יום).
/// שורת התאריך מעל רשימת היום ("יום שלישי, 1 בדצמבר · כ״א כסלו").
/// מתחת לחודש היא חלק מאזור הגרירה של הידית.
Widget dayDateHeader(BuildContext context, CivilDate date) {
  final services = CalioScope.of(context);
  final scheme = Theme.of(context).colorScheme;
  final heb = HebrewDate.fromCivil(date);
  return Semantics(
    header: true,
    label: [
      dayLongHe(date),
      if (services.settings.showHebrewDate) heb.format(),
      if (services.weather.on(date) case final w?) w.spoken,
    ].join(', '),
    excludeSemantics: true,
    // שורה אחת קומפקטית (יותר מקום ללוח): "יום ראשון, 29 בנובמבר · י״ט כסלו".
    // מוקטנת במקום להישבר; המלא (עם השנים) מוקרא בקורא המסך.
    // היום: רקע מעוגל מודגש (כמו בסמסונג)
    child: Container(
      margin: date == services.calendar.today
          ? const EdgeInsets.fromLTRB(10, 4, 10, 0)
          : EdgeInsets.zero,
      decoration: date == services.calendar.today
          ? BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(4),
            )
          : null,
      padding: date == services.calendar.today
          ? const EdgeInsets.fromLTRB(6, 4, 6, 4)
          : const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text:
                    'יום ${weekdayNamesHe[date.weekday]}, ${date.day} ב${gregorianMonthsHe[date.month - 1]}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (services.settings.showHebrewDate)
                TextSpan(
                  text: ' · ${heb.format(withYear: false)}',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              if (services.weather.on(date) case final w?)
                TextSpan(
                  text: '  ${w.short}',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
          maxLines: 1,
        ),
      ),
    ),
  );
}

class DayItemsList extends StatelessWidget {
  final CivilDate date;
  final List<DayItem> items;
  final bool showDateHeader;

  /// חלון צר (החלון הצף של היום): השם בשורה מלאה, והשעה בתחילת השורה
  /// השנייה - מודגשת ובספרות ברוחב קבוע, כך שהשעות מיושרות זו מתחת לזו
  final bool timeBelow;

  /// רשימה מתחת לחודש / לרבעון: ביום ריק גם כפתור "אירוע חדש" גלוי
  final bool addButtonWhenEmpty;
  const DayItemsList({
    super.key,
    required this.date,
    required this.items,
    this.showDateHeader = true,
    this.timeBelow = false,
    this.addButtonWhenEmpty = false,
  });

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDateHeader) dayDateHeader(context, date),
        // יום ריק: "אין אירועים" (כמו בסמסונג) - ההוספה בפלוס / בכפתור החלון
        if (items.isEmpty)
          ListTile(
            title: Text(
              'אין אירועים',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            // עם הכפתור הגלוי - השורה עצמה רק טקסט (בלי שתי פעולות זהות)
            onTap: addButtonWhenEmpty
                ? null
                : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EventEditorPage(initialDate: date),
                        fullscreenDialog: true,
                      ),
                    ),
          ),
        if (items.isEmpty && addButtonWhenEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                key: const ValueKey('empty-day-new-event'),
                icon: const Icon(LucideIcons.plus),
                label: const Text('אירוע חדש'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EventEditorPage(initialDate: date),
                    fullscreenDialog: true,
                  ),
                ),
              ),
            ),
          ),
        for (final i in items)
          DayItemTile(item: i, date: date, timeBelow: timeBelow),
        if (services.settings.showZmanim) ZmanimTile(date: date),
      ],
    );
  }
}

/// החלקה על אירוע: מחיקה (ימינה←שמאלה) או העברה למחר (שמאלה←ימינה).
/// אותן פעולות גם בתפריט הפעולות של VoiceOver - בלי צורך בהחלקה.
Widget _swipeActions(
  BuildContext context,
  CalEvent event,
  CalendarInfo? calendar,
  Widget child,
) {
  final writable = calendar?.writable ?? true;
  if (!writable || originalOfMasked(event) != null) return child;
  final canMove = EventActions.canMoveDays(event, calendar);

  Future<void> delete() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              EventEditorPage(existing: event, initialAction: 'delete'),
          fullscreenDialog: true,
        ),
      );
  Future<void> tomorrow() => EventActions.shift(
        context,
        event,
        start: const Duration(days: 1),
        end: const Duration(days: 1),
      );

  Widget bg(Color color, IconData icon, String label, Alignment align) =>
      Container(
        color: color,
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  return Semantics(
    customSemanticsActions: {
      const CustomSemanticsAction(label: 'מחיקה'): delete,
      if (canMove) const CustomSemanticsAction(label: 'העברה למחר'): tomorrow,
    },
    child: Dismissible(
      key: ValueKey('swipe-${event.id}-${event.occurrenceDate.iso}'),
      // RTL: startToEnd = החלקה שמאלה (מחיקה), endToStart = ימינה (למחר)
      direction:
          canMove ? DismissDirection.horizontal : DismissDirection.startToEnd,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.35,
        DismissDirection.endToStart: 0.35,
      },
      background: bg(
        dangerColor(context),
        LucideIcons.trash2,
        'מחיקה',
        AlignmentDirectional.centerStart.resolve(TextDirection.rtl),
      ),
      secondaryBackground: bg(
        const Color(0xFF2F78C4),
        LucideIcons.arrowLeft,
        'למחר',
        AlignmentDirectional.centerEnd.resolve(TextDirection.rtl),
      ),
      // הפעולה עצמה נשמרת דרך היומן; הרשימה מתעדכנת לבד
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await delete();
        } else {
          await tomorrow();
        }
        return false;
      },
      child: child,
    ),
  );
}

class DayItemTile extends StatelessWidget {
  final DayItem item;
  final CivilDate date;
  final bool timeBelow;
  const DayItemTile({
    super.key,
    required this.item,
    required this.date,
    this.timeBelow = false,
  });

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    switch (item) {
      case EventItem(:final event, :final calendar):
        final color = Color((item as EventItem).color);
        final cats = categoriesOf(services, event);
        final th =
            services.settings.showIllustrations ? themeFor(event.title) : null;
        // סגנון "צבע מלא" (הגדרה): כל אירוע כרטיס בצבע שלו עם סמל קטן
        final card = services.settings.agendaCards;
        final icon = th?.icon ?? LucideIcons.calendarDays;
        // יום הולדת: הגיל בתג כתום (כמו בסמסונג) במקום "(24)" בטקסט
        // מדבקה: תמונה 28 בתחילת השם (כמו ברשימת סמסונג), לא אימוג׳י בטקסט
        // אימוג׳י בתחילת השם ("🎬 שרק") - מדבקה באיור, לא טקסט
        final (leadSticker, plainTitle) = splitLeadingSticker(
          (item as EventItem).displayTitle,
        );
        // מדבקת היומן - לאירוע בלי מדבקה משלו
        final calSticker = services.repo.calendarSticker(event.calendarId);
        final rawTitle = event.sticker != null || leadSticker != null
            ? plainTitle
            : itemTitle(item);
        final age = isBirthdayCalendar(calendar)
            ? RegExp(r'\s*\((\d+)\)\s*$').firstMatch(rawTitle)
            : null;
        final noAge = age == null ? rawTitle : rawTitle.substring(0, age.start);
        // יום הולדת עברי: רק השם, ו"עברי" כתג ליד הגיל
        final hebBirthday = age != null && noAge.endsWith('\u00A0·\u00A0עברי');
        // לועזי - רק כשלאותו אדם יש גם יום הולדת עברי (ימי הולדת של Calio עם שנת לידה)
        final gregBirthday = age != null &&
            !hebBirthday &&
            services.birthdays.hebrew &&
            RegExp(r':\d{4}$').hasMatch(event.id);
        final titleText = gregBirthday ? '$noAge\u00A0·\u00A0לועזי' : noAge;
        final details = [
          // אירוע של כמה ימים (כמו בגוגל): "יום 2 מתוך 4"
          if (multiDayPosition(event, date) case (final i, final n))
            'יום $i מתוך $n',
          if (event.tentative) 'לא ודאי',
          if (event.myResponse == 'declined') 'סירבת',
          if (event.attendees.isNotEmpty) '${event.attendees.length} משתתפים',
          if (cats.isNotEmpty) cats.map((c) => c.name).join(', '),
          if (event.isRecurring)
            Recurrence.decode(event.rrule)!.describe(event.occurrenceDate),
          if (event.countdown)
            countdownText(event.occurrenceDate, services.calendar.today),
          if (calendar != null) calendar.displayName,
          if (event.location != null && event.location!.isNotEmpty)
            placeDisplay(services.settings, event.location!),
        ].join(' · ');
        // טקסט מוגדל: מדבקה קטנה ליד השם (לא בצד), והשעה והפרטים ברוחב מלא -
        // אחרת השעה והמייל נשברים באמצע בטור צר
        final big = MediaQuery.textScalerOf(context).scale(10) > 13;
        final quick = _quickAction(context, event);
        final tile = ListTile(
          tileColor: card ? color : null,
          textColor: card ? CategoryColors.chipText : null,
          iconColor: card ? CategoryColors.chipText : null,
          shape: card
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
              : null,
          // המדבקה; השעה בשורה שמתחת לשם
          // טקסט מוגדל: המדבקה במסגרת נשארת בצד (העיצוב הקודם); השעה
          // והפרטים בשורות שמתחת לשם, ברוחב מלא
          leading: big && !card && !services.settings.showIllustrations
              ? null
              : _withTime(
                  card
                      ? Icon(icon, size: 22)
                      // איור לכל אירוע (גם בלי נושא: סמל יומן) - בלי פס דק
                      : services.settings.showIllustrations
                          ? Opacity(
                              opacity: event.tentative ? 0.6 : 1,
                              child: EventIllustration(
                                sticker: illustrationSticker(
                                  event.sticker ?? leadSticker ?? calSticker,
                                  th,
                                ),
                                color: color,
                                height: 44,
                                width: 44,
                                radius: 12,
                              ),
                            )
                          : event.tentative
                              ? DashedBar(color: color, width: 4, height: 36)
                              : _Badge(
                                  color: color,
                                  child: const Icon(LucideIcons.calendarDays),
                                ),
                  const [],
                  dim: card,
                ),
          title: Row(
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if ((event.sticker ?? leadSticker ?? calSticker) !=
                              null &&
                          (card || !services.settings.showIllustrations))
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: StickerImage(
                              (event.sticker ?? leadSticker ?? calSticker)!,
                              size: 28,
                            ),
                          ),
                        ),
                      // טקסט מוגדל בלי מדבקה: נקודת צבע של היומן ליד השם
                      if (big &&
                          !card &&
                          !services.settings.showIllustrations &&
                          (event.sticker ?? leadSticker ?? calSticker) == null)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                      TextSpan(
                        text: titleText,
                        // שם בשתי שורות בלי רווח גדול ביניהן (לגופן העברי של iOS
                        // יש מרווח שורה גבוה מאוד)
                        style: const TextStyle(
                          height: 1.2,
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                        // VoiceOver: "שובל בובליל, יום הולדת עברי" (לא "נקודה עברי")
                        semanticsLabel: hebBirthday || gregBirthday
                            ? titleText
                                .replaceFirst(
                                  '\u00A0·\u00A0עברי',
                                  ', יום הולדת עברי',
                                )
                                .replaceFirst(
                                  '\u00A0·\u00A0לועזי',
                                  ', יום הולדת לועזי',
                                )
                            : null,
                      ),
                      if (age != null)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Semantics(
                            label: 'גיל ${age[1]}',
                            child: Container(
                              margin: const EdgeInsetsDirectional.only(
                                start: 6,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF69A07),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                age[1]!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF2C1600),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (cats.isNotEmpty) ...[
                const SizedBox(width: 6),
                CategoryDots(
                  colors: [for (final c in cats) Color(c.color)],
                  size: 8,
                ),
              ],
              if (big && quick != null) ...[const SizedBox(width: 4), quick],
            ],
          ),
          // השעה והפרטים גדלים עד פי 1.4 (כמו השעה בסמסונג); השם גדל כרגיל
          subtitle: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: Text.rich(
              TextSpan(
                children: [
                  // כותרת ואז שעה (כמו בגוגל): השעה בשורה משלה מתחת לשם, בכל
                  // גודל טקסט - השם מקבל את כל הרוחב ולא נשבר מילה-מילה
                  TextSpan(
                    text: event.allDay
                        ? 'כל היום'
                        : '\u2066${hhmm(event.startUtc!.toLocal())}-${hhmm(event.endUtc!.toLocal())}\u2069',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: card
                          ? CategoryColors.chipText
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  if (details.isNotEmpty) TextSpan(text: '\n$details'),
                ],
              ),
              style: card
                  ? TextStyle(
                      color: CategoryColors.chipText.withValues(alpha: 0.8),
                    )
                  : null,
            ),
          ),
          // פעולה מהירה: הצטרפות לפגישה, או ניווט למיקום
          trailing: big ? null : quick,
          onTap: () => openEvent(context, event),
          // לחיצה ארוכה: העתקה / העברה ליום אחר (גם כפעולה ב-VoiceOver)
          onLongPress: originalOfMasked(event) != null
              ? null
              : () => showEventQuickActions(context, event),
        );
        final shown = card
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                child: tile,
              )
            : tile;
        return _swipeActions(context, event, calendar, shown);
      case TaskItem ti:
        final task = ti.task;
        final ahead = ti.upcoming != null;
        return CheckboxListTile(
          value: ti.done,
          onChanged: (_) => toggleTaskItem(services, ti),
          secondary: ahead
              ? Icon(
                  LucideIcons.repeat,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                )
              : null,
          title: Text(
            task.title,
            style: task.done
                ? TextStyle(
                    decoration: TextDecoration.lineThrough,
                    color: scheme.onSurfaceVariant,
                  )
                : null,
          ),
          subtitle: Text(
            ahead
                ? 'משימה חוזרת · מועד עתידי'
                : task.done
                    ? 'משימה · הושלמה'
                    : switch (services.tasks.rolledFrom(task)) {
                        final f? => f == services.calendar.today.addDays(-1)
                            ? 'משימה · מאתמול'
                            : 'משימה · מ-${f.day}.${f.month}',
                        null => 'משימה',
                      },
          ),
          controlAffinity: ListTileControlAffinity.leading,
        );
      case HolidayItem(:final title, :final category):
        final art = holidayArt(
          title,
          category == HolidayCategory.fast ? 'fast' : category.name,
        );
        return _asCard(
          context,
          CategoryColors.holiday(category),
          ListTile(
            // איור כמו לאירועים (חנוכייה, סוכה, מצה...)
            leading: _withTime(
              services.settings.showIllustrations
                  ? EventIllustration(
                      icon: art.icon ?? _holidayIcon(category),
                      symbol: art.symbol,
                      color: CategoryColors.holiday(category),
                      height: 44,
                      width: 44,
                      radius: 12,
                    )
                  : _Badge(
                      color: CategoryColors.holiday(category),
                      child: Icon(_holidayIcon(category)),
                    ),
              const [],
            ),
            title: Text(title),
            subtitle: Text(category.label),
            onTap: () => showDayItemSheet(context, item, date: date),
          ),
        );
      case ShabbatItem(:final time):
        return _asCard(
          context,
          CategoryColors.shabbat(time.kind),
          ListTile(
            leading: _withTime(
              services.settings.showIllustrations
                  ? EventIllustration(
                      symbol: switch (time.kind) {
                        ShabbatTimeKind.havdalah => JewishSymbol.havdalah,
                        ShabbatTimeKind.fastStart ||
                        ShabbatTimeKind.fastEnd =>
                          JewishSymbol.fast,
                        _ => JewishSymbol.candles,
                      },
                      color: CategoryColors.shabbat(time.kind),
                      height: 44,
                      width: 44,
                      radius: 12,
                    )
                  : _Badge(
                      color: CategoryColors.shabbat(time.kind),
                      child: shabbatTimeIcon(time.kind),
                    ),
              _timeColumnFits(context) ? [hhmm(time.time)] : const [],
              dim: services.settings.agendaCards,
            ),
            // כמו אירוע: השעה בעמודה, והשם (בלי היישוב - הוא בהגדרות)
            title: Text(time.title),
            subtitle: _timeColumnFits(context) ? null : Text(hhmm(time.time)),
            onTap: () => showDayItemSheet(context, item),
          ),
        );
    }
  }
}

/// עמודת שעה תמיד (גם בטקסט גדול). כדי שהשם לא יישבר בכל מילה, השעה בעמודה
/// מוגבלת להגדלה של פי 1.3 - השם עצמו גדל כרגיל.
bool _timeColumnFits(BuildContext context) => true;

/// סגנון "צבע מלא" בסדר היום (הגדרה): גם חגים וזמני שבת ככרטיס בצבע שלהם.
Widget _asCard(BuildContext context, Color color, ListTile tile) {
  if (!CalioScope.of(context).settings.agendaCards) return tile;
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
    child: ListTileTheme.merge(
      tileColor: color,
      textColor: CategoryColors.chipText,
      iconColor: CategoryColors.chipText,
      subtitleTextStyle: TextStyle(
        fontSize: 14,
        color: CategoryColors.chipText.withValues(alpha: 0.8),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: tile,
    ),
  );
}

/// המדבקה / האיור, ואחריו עמודת שעה (כמו בסמסונג): התחלה, ומתחתיה סיום בגוון חלש.
/// בלי שעות (חגים) - בלי עמודה. רוחב העמודה לפי "00:00" בגודל הטקסט הנוכחי.
Widget _withTime(Widget leading, List<String> times, {bool dim = false}) {
  if (times.isEmpty) return leading;
  return Builder(
    builder: (context) {
      final scaler = MediaQuery.textScalerOf(context)
          .clamp(minScaleFactor: 1, maxScaleFactor: 1.3);
      final base = Theme.of(context).textTheme.bodyMedium!;
      final sub = Theme.of(context).listTileTheme.subtitleTextStyle?.color ??
          Theme.of(context).colorScheme.onSurfaceVariant;
      final first = base.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: dim ? CategoryColors.chipText : null,
      );
      final tp = TextPainter(
        text: TextSpan(text: '00:00', style: first),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final w = tp.width + 2;
      tp.dispose();
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading,
          const SizedBox(width: 8),
          SizedBox(
            width: w,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: scaler),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < times.length; i++)
                    Text(
                      times[i],
                      // "כל היום" נשבר לשתי שורות אם צריך
                      maxLines: 2,
                      style: i == 0
                          ? first
                          : base.copyWith(
                              fontSize: 11,
                              color: dim
                                  ? CategoryColors.chipText.withValues(
                                      alpha: 0.7,
                                    )
                                  : sub,
                            ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

IconData _holidayIcon(HolidayCategory c) => switch (c) {
      HolidayCategory.fast => LucideIcons.utensilsCrossed,
      HolidayCategory.roshChodesh => LucideIcons.moon,
      HolidayCategory.modern => LucideIcons.flag,
      HolidayCategory.parasha => LucideIcons.bookOpen,
      HolidayCategory.omer => LucideIcons.wheat,
      HolidayCategory.dafYomi => LucideIcons.bookMarked,
      _ => LucideIcons.star,
    };

/// ריבוע צבעוני עם סמל כהה: הצבע מקשט, הסמל והכותרת נושאים את המשמעות.
class _Badge extends StatelessWidget {
  final Color color;
  final Widget child;
  const _Badge({required this.color, required this.child});

  // פס צבע דק (הכותרת נושאת את המשמעות; הצבע רק מקשט)
  @override
  Widget build(BuildContext context) => Container(
        width: 4,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

/// זמני היום ליום נתון, בהרחבה (סגור כברירת מחדל - בלי עומס חזותי).
class ZmanimTile extends StatelessWidget {
  final CivilDate date;
  const ZmanimTile({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context).settings;
    final z = Zmanim(s.location);
    final rows = <(String, DateTime?)>[
      ('עלות השחר', z.alotHashachar(date)),
      ('משיכיר', z.misheyakir(date)),
      ('זריחה', z.sunrise(date)),
      ('סוף זמן ק״ש (מג״א)', z.sofZmanShmaMga(date)),
      ('סוף זמן ק״ש (גר״א)', z.sofZmanShmaGra(date)),
      ('סוף זמן תפילה (גר״א)', z.sofZmanTfillaGra(date)),
      ('חצות', z.chatzot(date)),
      ('מנחה גדולה', z.minchaGedola(date)),
      ('מנחה קטנה', z.minchaKetana(date)),
      ('פלג המנחה', z.plagHamincha(date)),
      ('שקיעה', z.sunset(date)),
      ('צאת הכוכבים', z.tzeit(date)),
    ];
    return ExpansionTile(
      leading: const Icon(LucideIcons.sunrise),
      title: const Text('זמני היום'),
      subtitle: Text(s.location.name),
      children: [
        for (final (name, t) in rows)
          ListTile(
            dense: true,
            title: Text(name),
            trailing: Text(
              t == null ? 'אין' : hhmm(t),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

/// "עוד 12 ימים" / "היום" / "מחר" / "לפני 3 ימים".
String countdownText(CivilDate target, CivilDate today) {
  final n = target.fixed - today.fixed;
  if (n == 0) return 'היום';
  if (n == 1) return 'מחר';
  if (n == -1) return 'אתמול';
  return n > 0 ? 'עוד $n ימים' : 'לפני ${-n} ימים';
}

Widget? _quickAction(BuildContext context, CalEvent event) {
  final join = event.joinUrl;
  if (join != null) {
    return IconButton(
      tooltip: 'הצטרפות ב-${meetingServiceName(join)}',
      icon: const Icon(LucideIcons.video),
      onPressed: () => Links.open(join),
    );
  }
  final settings = CalioScope.of(context).settings;
  final loc = event.location?.trim() ?? '';
  if (settings.transitEnabled && loc.isNotEmpty) {
    return IconButton(
      tooltip: 'ניווט ל${placeDisplay(settings, loc)}',
      icon: const Icon(LucideIcons.navigation),
      onPressed: () => showNavigationChooser(context, loc),
    );
  }
  return null;
}

/// סמל לזמן: נרות (הדלקה), כוכבים (הבדלה), צלחת חצויה (צום).
Widget shabbatTimeIcon(ShabbatTimeKind k, {double? size, Color? color}) =>
    switch (k) {
      ShabbatTimeKind.havdalah => HavdalahStarsIcon(size: size, color: color),
      ShabbatTimeKind.fastStart || ShabbatTimeKind.fastEnd => Icon(
          LucideIcons.utensilsCrossed,
          size: size,
          color: color,
        ),
      _ => ShabbatCandlesIcon(size: size, color: color),
    };

/// שמות ברירת מחדל באנגלית של יומנים (Google / אייפון) - בעברית.
String calendarName(CalendarInfo c) => switch (c.displayName.trim()) {
      'Family' => 'משפחה',
      'Birthdays' => 'ימי הולדת',
      'Holidays in Israel' => 'חגים בישראל',
      'Jewish Holidays' => 'חגים יהודיים',
      'Home' => 'בית',
      'Work' => 'עבודה',
      'Calendar' => 'יומן',
      'Reminders' => 'תזכורות',
      'Scheduled Reminders' => 'תזכורות מתוזמנות',
      'Siri Suggestions' => 'הצעות Siri',
      'US Holidays' => 'חגים בארה״ב',
      _ => c.displayName,
    };

/// חלון לחג / זמן שבת או צום: איור, שם, תאריך ושעה, ומה אפשר לעשות.
Future<void> showDayItemSheet(
  BuildContext context,
  DayItem item, {
  CivilDate? date,
}) {
  final services = CalioScope.of(context);
  final (
    String title,
    String sub,
    Color color,
    IconData? icon,
    JewishSymbol? symbol,
  ) = switch (item) {
    HolidayItem(:final title, :final category) => () {
        final art = holidayArt(
          title,
          category == HolidayCategory.fast ? 'fast' : category.name,
        );
        return (
          title,
          category.label,
          CategoryColors.holiday(category),
          art.icon ?? _holidayIcon(category),
          art.symbol,
        );
      }(),
    ShabbatItem(:final time) => (
        time.title,
        hhmm(time.time),
        CategoryColors.shabbat(time.kind),
        null,
        switch (time.kind) {
          ShabbatTimeKind.havdalah => JewishSymbol.havdalah,
          ShabbatTimeKind.fastStart ||
          ShabbatTimeKind.fastEnd =>
            JewishSymbol.fast,
          _ => JewishSymbol.candles,
        },
      ),
    _ => ('', '', Colors.grey, null, null),
  };
  final d = date ??
      (item is ShabbatItem
          ? CivilDate.fromDateTime(item.time.time.toLocal())
          : services.calendar.selected);
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (services.settings.showIllustrations)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: EventIllustration(
                  icon: icon ?? LucideIcons.star,
                  symbol: symbol,
                  color: color,
                  height: 96,
                  radius: 16,
                ),
              ),
            Semantics(
              header: true,
              child: Text(title, style: Theme.of(c).textTheme.headlineSmall),
            ),
            const SizedBox(height: 8),
            // שתי שורות (כמו בסמסונג): תאריך ותאריך עברי, ומתחת השעה / הסוג
            Text(
              [
                dayDetailHe(
                  d,
                  today: services.calendar.today,
                  hebrew: services.settings.showHebrewDate
                      ? HebrewDate.fromCivil(d).format(withYear: false)
                      : null,
                ),
                sub,
              ].join('\n'),
            ),
            if (item is ShabbatItem) ...[
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.bellRing),
                title: const Text('תזכורות והגדרות שבת וחג'),
                onTap: () {
                  Navigator.pop(c);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ShabbatSettingsPage(),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
