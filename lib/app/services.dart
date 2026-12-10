import 'package:flutter/widgets.dart';

import '../data/database.dart';
import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/jewish_day_service.dart';
import '../domain/models.dart';
import '../integrations/device_calendar.dart';
import '../integrations/google_calendar.dart';
import '../integrations/live_activity.dart';
import '../integrations/privacy_lock.dart';
import '../integrations/reminders.dart';
import '../integrations/ai_extract.dart';
import '../integrations/birthdays.dart';
import '../integrations/task_import.dart';
import '../integrations/weather.dart';
import '../integrations/widget_data.dart';
import '../features/calendar/day_items.dart';
import '../features/calendar/month_grid.dart' show chipLabel;
import 'category_colors.dart';
import 'settings.dart';

/// מכלול השירותים של האפליקציה. נבנה פעם אחת ב-main או בבדיקה.
class AppServices {
  /// דחיית אירוע (לא חוזר) בזמן נתון - גם אירוע של כל היום (בימים שלמים).
  Future<void> shiftEvent(CalEvent e, Duration by) async {
    final moved = e.allDay
        ? e.copyWith(
            startDate: e.startDate!.addDays(by.inDays),
            endDateExclusive: e.endDateExclusive!.addDays(by.inDays),
          )
        : e.copyWith(startUtc: e.startUtc!.add(by), endUtc: e.endUtc!.add(by));
    if (e.calendarId.startsWith('${GoogleCalendarService.provider}:')) {
      await google.saveToGoogle(moved);
    } else if (e.calendarId.startsWith('${DeviceCalendarService.provider}:')) {
      await device.saveToDevice(moved);
    } else {
      repo.saveEvent(moved);
    }
  }

  final CalioDatabase database;
  final CalioRepository repo;
  final AppSettings settings;
  final JewishDayService jewish;
  final CalendarController calendar;
  final DeviceCalendarService device;
  final GoogleCalendarService google;
  final ReminderScheduler? reminders;
  final TaskImportService tasks;

  /// חילוץ אירועים בענן (Groq) - רק אם הוגדר מפתח.
  final AiExtractService ai = AiExtractService();

  /// אירועים פרטיים (Face ID).
  late final PrivacyLock privacy = PrivacyLock();

  /// האירוע הבא במסך הנעילה (לבחירה).
  late final LiveActivityService live = LiveActivityService(repo, settings);

  /// תחזית מזג אוויר (לבחירה).
  late final WeatherService weather = WeatherService(repo);

  /// נתונים לווידג׳טים של האייפון (תיקייה משותפת).
  late final WidgetDataService widgetData =
      WidgetDataService(repo, today: () => calendar.today)
        ..dayChips = _widgetChips
        ..hide = ((e) => replacedBirthday(this, e));

  /// צ׳יפים של יום לווידג׳ט החודש - אותם פריטים ואותם צבעים כמו בלוח.
  List<Map<String, Object?>> _widgetChips(CivilDate d) => [
        for (final i in itemsForDay(this, d, includeTasks: false))
          {
            't': chipLabel(i),
            'c': switch (i) {
              EventItem e => e.color,
              HolidayItem h => CategoryColors.holiday(h.category).toARGB32(),
              ShabbatItem s => CategoryColors.shabbat(s.time.kind).toARGB32(),
              TaskItem _ => null,
            },
          },
      ];

  /// ימי הולדת מאנשי הקשר (לבחירה).
  late final BirthdayService birthdays = BirthdayService(
    repo,
    today: () => calendar.today,
  );

  AppServices._(
    this.database,
    this.repo,
    this.settings,
    this.jewish,
    this.calendar,
    this.device,
    this.google,
    this.reminders,
    this.tasks,
  );

  factory AppServices(
    CalioDatabase db, {
    CivilDate? today,
    bool reminders = true,
  }) {
    final repo = CalioRepository(db);
    final settings = AppSettings(repo);
    final cal = CalendarController(
      today: today,
      initialView: settings.lastView,
    );
    repo.purgeTrash();
    final device = DeviceCalendarService(repo, today: () => cal.today);
    if (device.connected) device.scheduleSync();
    final google = GoogleCalendarService(repo, today: () => cal.today);
    if (google.connected)
      Future<void>.delayed(const Duration(seconds: 1), google.sync);
    final jewish = JewishDayService();
    final reminderJewish = JewishDayService(); // מטמון נפרד מהתצוגה
    JewishDayInfo jewishDayInfo(CivilDate d) => reminderJewish.dayInfo(
          d,
          location: settings.location,
          candleMinutes: settings.candleMinutes,
          havdalah: settings.havdalahMethod,
          categories: const {},
          withTimes: true,
        );
    final rem = reminders
        ? (ReminderScheduler(
            repo,
            today: () => cal.today,
            settings: settings,
            dayInfo: jewishDayInfo,
          )..schedule())
        : null;
    final tasks = TaskImportService(repo, google)..today = () => cal.today;
    // יומן Google שמגיע גם דרך האייפון - העותק של האייפון יורד בסנכרון שלו
    google.onSynced = () {
      if (device.connected) device.scheduleSync();
    };
    if (tasks.appleEnabled || tasks.googleEnabled)
      Future<void>.delayed(const Duration(seconds: 2), tasks.sync);
    final out = AppServices._(
      db,
      repo,
      settings,
      jewish,
      cal,
      device,
      google,
      rem,
      tasks,
    );
    // "לדחות את האירוע" מההתראה: מזיז את האירוע (גם ביומן Google / המכשיר)
    onDelayEvent = (id, by) async {
      final e = repo.event(id);
      if (e == null || e.allDay) return;
      await out.shiftEvent(e, by);
    };
    if (settings.rollOverTasks) {
      Future<void>.delayed(const Duration(seconds: 4), out.tasks.rollOver);
    }
    out.live; // נרשם למעקב אחרי יציאה לרקע
    if (reminders) out.widgetData; // כותב את נתוני הווידג׳טים (לא בבדיקות)
    if (out.weather.enabled) {
      Future<void>.delayed(
        const Duration(seconds: 2),
        () => out.weather.refresh(settings.location),
      );
    }
    if (out.birthdays.enabled) {
      Future<void>.delayed(const Duration(seconds: 3), out.birthdays.sync);
    }
    return out;
  }

  factory AppServices.inMemory({CivilDate? today}) =>
      AppServices(CalioDatabase.inMemory(), today: today, reminders: false);

  JewishDayInfo dayInfo(CivilDate d) => jewish.dayInfo(
        d,
        location: settings.location,
        candleMinutes: settings.candleMinutes,
        havdalah: settings.havdalahMethod,
        categories:
            settings.showHebrewDate ? settings.holidayCategories : const {},
        withTimes: settings.showShabbatTimes,
      );
}

class CalendarController extends ChangeNotifier {
  final CivilDate? _fixedToday;
  CalendarController({
    CivilDate? today,
    CalendarViewKind initialView = CalendarViewKind.month,
  })  : _fixedToday = today,
        view = initialView {
    selected = this.today;
  }

  CivilDate get today => _fixedToday ?? CivilDate.fromDateTime(DateTime.now());

  late CivilDate selected;
  CalendarViewKind view;

  /// גרסה שמשתנה בכל קפיצה יזומה (היום / בורר חודש) כדי שהתצוגות יגללו אליה.
  int jumpSerial = 0;

  void select(CivilDate d) {
    if (d == selected) return;
    selected = d;
    notifyListeners();
  }

  void jumpTo(CivilDate d) {
    selected = d;
    jumpSerial++;
    notifyListeners();
  }

  void goToday() => jumpTo(today);

  /// היסטוריית תצוגות - לכפתור "חזרה" (למשל מיום בחזרה לחודש).
  final List<CalendarViewKind> _history = [];
  bool get canGoBack => _history.isNotEmpty;
  CalendarViewKind? get backTarget => _history.isEmpty ? null : _history.last;

  void setView(CalendarViewKind v) {
    if (v == view) return;
    _history.remove(v);
    _history.add(view);
    if (_history.length > 6) _history.removeAt(0);
    view = v;
    jumpSerial++;
    notifyListeners();
  }

  /// חזרה לתצוגה הקודמת. מחזיר false אם אין לאן לחזור.
  bool goBack() {
    if (_history.isEmpty) return false;
    view = _history.removeLast();
    jumpSerial++;
    notifyListeners();
    return true;
  }
}

class CalioScope extends InheritedWidget {
  final AppServices services;
  const CalioScope({super.key, required this.services, required super.child});

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CalioScope>()!.services;

  @override
  bool updateShouldNotify(CalioScope old) => old.services != services;
}
