import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'format.dart' show setFirstWeekday;
import '../data/repositories.dart';
import '../domain/color_rules.dart';
import '../domain/holidays.dart';
import '../domain/templates.dart';
import '../domain/zmanim.dart';

enum ThemeChoice {
  system('לפי המכשיר'),
  light('בהיר'),
  dark('כהה'),
  amoled('שחור מלא');

  final String label;
  const ThemeChoice(this.label);
}

enum AccentChoice {
  periwinkle('לבנדר'),
  blue('כחול'),
  purple('סגול');

  final String label;
  const AccentChoice(this.label);
}

/// סגנון האירועים בלוח החודש.
enum ChipStyle {
  filled('מלא בצבע'),
  stripe('פס צבע');

  final String label;
  const ChipStyle(this.label);
}

/// עוצמת צבעי האירועים.
enum ColorIntensity {
  bright('חזקים'),
  normal('רגילים'),
  muted('רכים');

  final String label;
  const ColorIntensity(this.label);
}

/// צליל ההתראות.
enum AlertSound {
  system('צליל המערכת', null),
  bell('פעמון קצר', 'calio_bell'),
  chime('צלצול ארוך', 'calio_chime');

  final String label;
  final String? file;
  const AlertSound(this.label, this.file);
}

/// מצב הסרגל התחתון - סעיף 3.2. ברירת המחדל: קבוע (העיצוב המאושר).
/// אפליקציית ניווט לפתיחת יעד (סעיף 8).
enum NavApp {
  moovit('Moovit'),
  waze('Waze'),
  googleMaps('Google Maps'),
  appleMaps('Apple Maps');

  final String label;
  const NavApp(this.label);
}

enum NavBarMode {
  fixed('תמיד מוצג', 'סרגל בתחתית המסך'),
  hidden('בלי סרגל', 'ניווט מהתפריט הצדדי'),
  autoHide('נעלם בגלילה', 'חוזר כשגוללים למעלה'),
  compact('קטן', 'סמלים בלי כיתוב');

  final String label;
  final String description;
  const NavBarMode(this.label, this.description);
}

enum CalendarViewKind {
  agenda('סדר יום'),
  day('יום'),
  threeDays('3 ימים'),
  week('שבוע'),
  twoWeeks('שבועיים'),
  month('חודש'),
  quarter('רבעון'),
  year('שנה');

  final String label;
  const CalendarViewKind(this.label);
}

T _enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// הגדרות המשתמש, נשמרות במסד המקומי.
class AppSettings extends ChangeNotifier {
  final CalioRepository _repo;
  AppSettings(this._repo) {
    _load();
  }

  ThemeChoice theme = ThemeChoice.system;
  AccentChoice accent = AccentChoice.periwinkle;
  // ברירת מחדל: בלי סרגל תחתון (כמו יומן סמסונג וגוגל); ניווט בתפריט הצד
  NavBarMode navBarMode = NavBarMode.hidden;
  CalendarViewKind lastView = CalendarViewKind.month;
  bool showHebrewDate = true;
  bool showShabbatTimes = false; // כבוי כברירת מחדל - מפעילים ב"שבת וחג"

  /// צביעה אוטומטית לפי תנאים (לפי הסדר - הראשון שמתאים).
  List<ColorRule> colorRules = [];

  /// צליל ההתראות וזמן הנודניק (בדקות).
  AlertSound alertSound = AlertSound.system;

  /// גודל כותרות האירועים בלוח (בנוסף לגודל הטקסט של הטלפון).
  double eventTextSize = 1.0;

  /// ציר השעות: בלוק בצבע מלא (false) או גוון בהיר עם פס צבע בצד (true, כמו בסמסונג).
  bool timelineBarStyle = false;

  /// סדר היום: כל אירוע כרטיס בצבע מלא עם סמל קטן (במקום ריבוע איור)
  bool agendaCards = false;

  /// תצוגת חודש: כל אירוע בשורה אחת, נחתך בסוף (true, כמו בסמסונג) או השם המלא
  /// בכמה שורות כשיש מקום בתא (false, ברירת המחדל)
  bool monthOneLine = false;

  /// יומן ברירת המחדל לאירועים חדשים (למשל יומן "Calio" ב-iCloud); null = היומן האישי
  String? defaultCalendarId;

  /// חודש מכווץ לשבוע אחד (כמו מצב ONE_WEEK בסמסונג) - הרשימה תופסת את המסך
  bool monthWeekMode = false;

  /// הקשה על יום בחודש פותחת חלון צף עם אירועי היום (כמו בסמסונג)
  bool dayPopup = false;

  /// גיבוי אוטומטי שבועי לתיקיית Calio באפליקציית הקבצים
  bool autoBackup = false;

  /// מתי נעשה הגיבוי האוטומטי האחרון (ISO, מקומי)
  String? lastAutoBackup;
  ColorIntensity colorIntensity = ColorIntensity.normal;
  ChipStyle chipStyle = ChipStyle.filled;

  /// איורים לאירועים לפי מילים בשם (ארוחה, טיסה, רופא...).
  bool showIllustrations = true;

  /// גובה השעות בציר (צביטה): 0.6 - 2.5.
  double timelineZoom = 1.0;
  bool showWeekNumbers = false;

  /// היום הראשון בשבוע: 0 ראשון, 1 שני, 6 שבת.
  int weekStartDay = 0;

  /// משימות שבוצעו - מוצגות בלוח
  bool showCompletedTasks = true;

  /// חיפושים אחרונים - מוצגים בחיפוש
  bool showRecentSearches = true;

  /// אנדרואיד: התראת אירוע במסך מלא (כמו בסמסונג)
  bool fullScreenAlerts = false;
  bool verticalMonthScroll = false;
  bool hideDeclined = false;

  /// תבניות שמורות לאירועים.
  List<EventTemplate> templates = [];

  /// האירוע הבא במסך הנעילה (Live Activity) - לבחירה.
  bool nextEventLockScreen = false;
  int snoozeMinutes = 5;
  bool showZmanim = false;
  bool tapOpensDay = false;
  int candleReminder = 0; // דקות לפני הדלקת נרות, 0 = כבוי
  int? dailySummaryHour; // null = כבוי
  bool taskReminders = true;
  bool muteOnShabbat = false; // לבחירת המשתמש
  // דף יומי כבוי כברירת מחדל (לוח משני שמפעילים בתפריט)
  Set<HolidayCategory> holidayCategories =
      HolidayCategory.values.where((c) => c != HolidayCategory.dafYomi).toSet();
  int candleMinutes = 30;
  HavdalahMethod havdalahMethod = HavdalahMethod.degrees85;
  GeoLocation location = builtInLocations.first;

  /// זמני שבת לפי המיקום של הטלפון (מתעדכן לבד כשעוברים מקום)
  bool autoLocation = false;
  double textScale = 1.0;
  bool highContrast = false;
  bool reduceMotion = false;
  bool rollOverTasks = false;

  /// התראות גם לאירועים מיומני האייפון/המכשיר ו-Google (Calio כיומן ראשי)
  bool remindAllCalendars = true;

  // תחבורה וניווט (סעיף 8)
  /// גובה שבועות בתצוגת חודש (צביטה או הגדרה): 1.0 רגיל עד 2.2.
  /// גובה החודש. 2.2 (המקסימום) = חודש מלא, ברירת המחדל כמו בסמסונג;
  /// 1.0 = חודש ורשימה
  double monthZoom = 2.2;

  bool transitEnabled = false; // לבחירת המשתמש
  NavApp navApp = NavApp.moovit;

  /// זמני תזכורת ברירת מחדל לאירוע חדש (דקות לפני; כמו בסמסונג).
  List<int> defaultReminders = [10];

  /// לאירוע של כל היום (דקות לפני 9:00 של היום; 0 = ב-9:00 ביום עצמו).
  // יום לפני ב-17:00 (כמו בסמסונג); הערך = דקות לפני 9:00 של היום
  List<int> defaultAllDayReminders = [960];

  /// כמה פעמים ברצף נבחרה אותה תזכורת שונה מברירת המחדל (להצעה לשנות).
  String reminderStreak = '';
  int reminderStreakCount = 0;

  /// הוספה מהירה: השעה והתאריך שזוהו יוצאים מהכותרת.
  bool removeTimesFromTitle = true;

  /// התאריך של היום כמספר על אייקון האפליקציה (אייפון).
  bool dateBadge = false;

  /// התג הוצג (כדי לאפס אותו פעם אחת כשמכבים) - לא נשמר.
  bool dateBadgeWasOn = true;

  /// מקומות שמורים: "תווית|lat|lon".
  String? homePlace;
  String? workPlace;

  /// הסתרת אירועים מימים שעברו (סדר יום וחיפוש), כמו בסמסונג.
  bool hidePastEvents = false;

  /// אזור הזמן של הבית (להצגת השעה המקורית בנסיעה לחו״ל).
  String homeTimezone = 'Asia/Jerusalem';

  /// חיפושים אחרונים (עד 8).
  List<String> recentSearches = [];

  /// "ניווט" שואל באיזו אפליקציה, עד שבוחרים "לזכור את הבחירה".
  bool navAsk = true;

  /// מיקום: רק שם המקום ("סינמטק ירושלים") במקום הכתובת המלאה.
  bool showPlaceNames = true;
  bool leaveReminder = true;
  int leaveMargin = 5;
  int defaultTravel = 0;

  /// טעינה מחדש (למשל אחרי שחזור גיבוי).
  void reload() {
    _load();
    notifyListeners();
  }

  void _load() {
    final j = _repo.settingJson('app');
    if (j == null) return;
    setFirstWeekday(j['weekStartDay'] as int? ?? 0);
    theme = _enumByName(ThemeChoice.values, j['theme'] as String?, theme);
    accent = _enumByName(AccentChoice.values, j['accent'] as String?, accent);
    // מעבר חד-פעמי לברירת המחדל החדשה (בלי סרגל)
    // בלי סרגל תחתון: הניווט מהתפריט הצדדי (הוחלט - אין בחירה בהגדרות)
    navBarMode = NavBarMode.hidden;
    lastView = _enumByName(
      CalendarViewKind.values,
      j['lastView'] as String?,
      lastView,
    );
    showHebrewDate = j['showHebrewDate'] as bool? ?? showHebrewDate;
    showShabbatTimes = j['showShabbatTimes'] as bool? ?? showShabbatTimes;
    showZmanim = j['showZmanim'] as bool? ?? showZmanim;
    tapOpensDay = j['tapOpensDay'] as bool? ?? tapOpensDay;
    candleReminder = j['candleReminder'] as int? ?? candleReminder;
    dailySummaryHour = j.containsKey('dailySummaryHour')
        ? j['dailySummaryHour'] as int?
        : dailySummaryHour;
    taskReminders = j['taskReminders'] as bool? ?? taskReminders;
    muteOnShabbat = j['muteOnShabbat'] as bool? ?? muteOnShabbat;
    final cats = j['holidayCategories'];
    if (cats is List) {
      holidayCategories = cats
          .map(
            (n) => _enumByName(
              HolidayCategory.values,
              n as String,
              HolidayCategory.major,
            ),
          )
          .toSet();
    }
    // קטגוריות חדשות שנוספו אחרי שההגדרות נשמרו - מופעלות כברירת מחדל.
    final known = (j['knownCategories'] as List?)?.cast<String>().toSet();
    for (final c in HolidayCategory.values) {
      if (known != null &&
          !known.contains(c.name) &&
          c != HolidayCategory.dafYomi) holidayCategories.add(c);
      if (known == null &&
          (c == HolidayCategory.parasha || c == HolidayCategory.omer))
        holidayCategories.add(c);
    }
    candleMinutes = j['candleMinutes'] as int? ?? candleMinutes;
    havdalahMethod = _enumByName(
      HavdalahMethod.values,
      j['havdalahMethod'] as String?,
      havdalahMethod,
    );
    final loc = j['location'];
    if (loc is Map<String, dynamic>) location = GeoLocation.fromJson(loc);
    autoLocation = j['autoLocation'] as bool? ?? autoLocation;
    textScale = (j['textScale'] as num?)?.toDouble() ?? textScale;
    highContrast = j['highContrast'] as bool? ?? highContrast;
    reduceMotion = j['reduceMotion'] as bool? ?? reduceMotion;
    rollOverTasks = j['rollOverTasks'] as bool? ?? rollOverTasks;
    remindAllCalendars = j['remindAllCalendars'] as bool? ?? remindAllCalendars;
    monthZoom = ((j['monthZoom'] as num?)?.toDouble() ?? monthZoom).clamp(
      0.6,
      2.2,
    );
    transitEnabled = j['transitEnabled'] as bool? ?? transitEnabled;
    // פעם אחת: תחבורה והשתקה בשבת הופעלו בעבר בלי בחירה - מכבים עד שהמשתמש יפעיל
    if (j['optInV1'] != true) {
      transitEnabled = false;
      muteOnShabbat = false;
    }
    navApp = _enumByName(NavApp.values, j['navApp'] as String?, navApp);
    navAsk = j['navAsk'] as bool? ?? navAsk;
    List<int> ints(Object? v, List<int> d) =>
        v is List ? v.whereType<num>().map((x) => x.toInt()).toList() : d;
    defaultReminders = ints(j['defaultReminders'], defaultReminders);
    defaultAllDayReminders = ints(
      j['defaultAllDayReminders'],
      defaultAllDayReminders,
    );
    reminderStreak = j['reminderStreak'] as String? ?? reminderStreak;
    reminderStreakCount =
        j['reminderStreakCount'] as int? ?? reminderStreakCount;
    removeTimesFromTitle =
        j['removeTimesFromTitle'] as bool? ?? removeTimesFromTitle;
    dateBadge = j['dateBadge'] as bool? ?? dateBadge;
    hidePastEvents = j['hidePastEvents'] as bool? ?? hidePastEvents;
    homeTimezone = j['homeTimezone'] as String? ?? homeTimezone;
    homePlace = j['homePlace'] as String? ?? homePlace;
    workPlace = j['workPlace'] as String? ?? workPlace;
    final rs = j['recentSearches'];
    if (rs is List) recentSearches = rs.whereType<String>().toList();
    showPlaceNames = j['showPlaceNames'] as bool? ?? showPlaceNames;
    leaveReminder = j['leaveReminder'] as bool? ?? leaveReminder;
    leaveMargin = j['leaveMargin'] as int? ?? leaveMargin;
    defaultTravel = j['defaultTravel'] as int? ?? defaultTravel;
    alertSound = _enumByName(
      AlertSound.values,
      j['alertSound'] as String?,
      alertSound,
    );
    snoozeMinutes = j['snoozeMinutes'] as int? ?? snoozeMinutes;
    timelineBarStyle = j['timelineBarStyle'] as bool? ?? timelineBarStyle;
    agendaCards = j['agendaCards'] as bool? ?? agendaCards;
    monthOneLine = j['monthOneLine'] as bool? ?? monthOneLine;
    autoBackup = j['autoBackup'] as bool? ?? autoBackup;
    monthWeekMode = j['monthWeekMode'] as bool? ?? monthWeekMode;
    // פעם אחת: ברירת המחדל עברה לחודש מלא (כמו בסמסונג)
    if (j['monthFullV1'] != true) {
      monthZoom = 2.2;
      monthWeekMode = false;
    }
    // פעם אחת: ברירת המחדל עברה לשם מלא כשיש מקום בתא
    if (j['monthNamesV1'] != true) monthOneLine = false;
    dayPopup = j['dayPopup'] as bool? ?? dayPopup;
    defaultCalendarId = j['defaultCalendarId'] as String? ?? defaultCalendarId;
    lastAutoBackup = j['lastAutoBackup'] as String? ?? lastAutoBackup;
    eventTextSize = ((j['eventTextSize'] as num?)?.toDouble() ?? eventTextSize)
        .clamp(0.8, 1.4);
    // סגנון "פס צבע" הוסר (מבלבל) - תמיד מלא בצבע
    chipStyle = ChipStyle.filled;
    showIllustrations = j['showIllustrations'] as bool? ?? showIllustrations;
    timelineZoom = ((j['timelineZoom'] as num?)?.toDouble() ?? timelineZoom)
        .clamp(0.6, 2.5);
    colorIntensity = _enumByName(
      ColorIntensity.values,
      j['colorIntensity'] as String?,
      colorIntensity,
    );
    showWeekNumbers = j['showWeekNumbers'] as bool? ?? showWeekNumbers;
    weekStartDay = j['weekStartDay'] as int? ?? weekStartDay;
    showCompletedTasks = j['showCompletedTasks'] as bool? ?? showCompletedTasks;
    showRecentSearches = j['showRecentSearches'] as bool? ?? showRecentSearches;
    fullScreenAlerts = j['fullScreenAlerts'] as bool? ?? fullScreenAlerts;
    verticalMonthScroll =
        j['verticalMonthScroll'] as bool? ?? verticalMonthScroll;
    hideDeclined = j['hideDeclined'] as bool? ?? hideDeclined;
    nextEventLockScreen =
        j['nextEventLockScreen'] as bool? ?? nextEventLockScreen;
    final tpl = j['templates'];
    if (tpl is List) {
      templates = [
        for (final t in tpl)
          if (t is Map<String, dynamic>) EventTemplate.fromJson(t),
      ];
    }
    final rules = j['colorRules'];
    if (rules is List) {
      colorRules = [
        for (final r in rules)
          if (r is Map<String, dynamic>) ColorRule.fromJson(r),
      ];
    }
  }

  Map<String, Object> toJson() => {
        'theme': theme.name,
        'accent': accent.name,
        'navBarMode': navBarMode.name,
        'navDefaultV2': true,
        'lastView': lastView.name,
        'showHebrewDate': showHebrewDate,
        'showShabbatTimes': showShabbatTimes,
        'colorRules': colorRules.map((r) => r.toJson()).toList(),
        'alertSound': alertSound.name,
        'snoozeMinutes': snoozeMinutes,
        'eventTextSize': eventTextSize,
        'timelineBarStyle': timelineBarStyle,
        'agendaCards': agendaCards,
        'monthOneLine': monthOneLine,
        'autoBackup': autoBackup,
        'monthWeekMode': monthWeekMode,
        'dayPopup': dayPopup,
        if (defaultCalendarId != null) 'defaultCalendarId': defaultCalendarId!,
        if (lastAutoBackup != null) 'lastAutoBackup': lastAutoBackup!,
        'colorIntensity': colorIntensity.name,
        'chipStyle': chipStyle.name,
        'showIllustrations': showIllustrations,
        'timelineZoom': timelineZoom,
        'showWeekNumbers': showWeekNumbers,
        'weekStartDay': weekStartDay,
        'showCompletedTasks': showCompletedTasks,
        'showRecentSearches': showRecentSearches,
        'fullScreenAlerts': fullScreenAlerts,
        'verticalMonthScroll': verticalMonthScroll,
        'hideDeclined': hideDeclined,
        'nextEventLockScreen': nextEventLockScreen,
        'templates': templates.map((t) => t.toJson()).toList(),
        'showZmanim': showZmanim,
        'tapOpensDay': tapOpensDay,
        'candleReminder': candleReminder,
        if (dailySummaryHour != null) 'dailySummaryHour': dailySummaryHour!,
        'taskReminders': taskReminders,
        'muteOnShabbat': muteOnShabbat,
        'holidayCategories': holidayCategories.map((c) => c.name).toList(),
        'knownCategories': HolidayCategory.values.map((c) => c.name).toList(),
        'candleMinutes': candleMinutes,
        'havdalahMethod': havdalahMethod.name,
        'location': location.toJson(),
        'autoLocation': autoLocation,
        'textScale': textScale,
        'highContrast': highContrast,
        'reduceMotion': reduceMotion,
        'rollOverTasks': rollOverTasks,
        'remindAllCalendars': remindAllCalendars,
        'monthZoom': monthZoom,
        'transitEnabled': transitEnabled,
        'optInV1': true,
        'monthFullV1': true,
        'monthNamesV1': true,
        'navApp': navApp.name,
        'navAsk': navAsk,
        'defaultReminders': defaultReminders,
        'defaultAllDayReminders': defaultAllDayReminders,
        'reminderStreak': reminderStreak,
        'reminderStreakCount': reminderStreakCount,
        'removeTimesFromTitle': removeTimesFromTitle,
        'dateBadge': dateBadge,
        'hidePastEvents': hidePastEvents,
        'homeTimezone': homeTimezone,
        if (homePlace case final h?) 'homePlace': h,
        if (workPlace case final w?) 'workPlace': w,
        'recentSearches': recentSearches,
        'showPlaceNames': showPlaceNames,
        'leaveReminder': leaveReminder,
        'leaveMargin': leaveMargin,
        'defaultTravel': defaultTravel,
      };

  /// שינוי ושמירה מיידית.
  void update(void Function(AppSettings s) change) {
    change(this);
    setFirstWeekday(weekStartDay);
    _repo.setSetting('app', jsonEncode(toJson()));
    notifyListeners();
  }
}
