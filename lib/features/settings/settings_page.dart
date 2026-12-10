import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/services.dart';
import '../../app/settings.dart';
import '../../domain/zmanim.dart';
import '../../integrations/google_calendar.dart';
import '../../integrations/task_import.dart';
import '../../integrations/auto_backup.dart';
import '../../app/format.dart' show hhmm;
import '../../integrations/share.dart';
import '../../integrations/location.dart' show refreshAutoLocation;
import '../../widgets/brand.dart';
import '../../widgets/page_header.dart';
import '../../widgets/place_field.dart';
import '../calendar/categories_ui.dart';
import '../calendar/event_editor.dart' show reminderLabel;
import '../shell/home_shell.dart';
import 'dedupe_page.dart';
import '../calendar/move_events_page.dart';
import 'trash_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _searching = false;
  String _query = '';

  /// טקסט שאפשר לחפש בו מתוך פריט הגדרה.
  static String _textOf(Widget w) {
    String t(Widget? x) => x is Text ? (x.data ?? '') : '';
    return switch (w) {
      _Section x => x.title,
      _EnumChoice x => x.title,
      _RadioTile x => '${x.title} ${x.subtitle}',
      SwitchListTile x => '${t(x.title)} ${t(x.subtitle)}',
      CheckboxListTile x => '${t(x.title)} ${t(x.subtitle)}',
      ListTile x => '${t(x.title)} ${t(x.subtitle)}',
      DeviceCalendarTile _ => 'יומני המכשיר אייפון iCloud Google חיבור סנכרון',
      GoogleCalendarTile _ => 'Google יומן גוגל חשבון חיבור סנכרון',
      Padding x => t(x.child),
      _ => '',
    };
  }

  /// מציג פריטים תואמים, יחד עם כותרת הקטע שלהם. התאמה לכותרת קטע מציגה את כל הקטע.
  List<Widget> _filter(List<Widget> items) {
    final q = _query.trim();
    final out = <Widget>[];
    Widget? section;
    var sectionMatched = false;
    var sectionAdded = false;
    for (final w in items) {
      if (w is _Section) {
        section = w;
        sectionMatched = w.title.contains(q);
        sectionAdded = false;
        if (sectionMatched) {
          out.add(w);
          sectionAdded = true;
        }
        continue;
      }
      if (sectionMatched || _textOf(w).contains(q)) {
        if (!sectionAdded && section != null) {
          out.add(section);
          sectionAdded = true;
        }
        out.add(w);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final s = services.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(
        children: [
          PageHeader(
            title: Text(
              'הגדרות',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            actions: [
              IconButton(
                key: const ValueKey('settings-search'),
                tooltip: _searching ? 'סגירת חיפוש' : 'חיפוש בהגדרות',
                icon: Icon(_searching ? LucideIcons.x : LucideIcons.search),
                onPressed: () => setState(() {
                  _searching = !_searching;
                  _query = '';
                }),
              ),
            ],
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const ValueKey('settings-search-field'),
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'חיפוש בהגדרות',
                  prefixIcon: Icon(LucideIcons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(bottom: contentBottomPadding(context)),
              // בלי חיפוש: רשימת נושאים, כל נושא נפתח בדף משלו (כמו בסמסונג ובאייפון).
              // בחיפוש: כל ההגדרות שמתאימות, מכל הדפים.
              children: _query.trim().isEmpty
                  ? _categories(context, s)
                  : _settingsItems(context, s),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _settingsItems(BuildContext context, AppSettings s) {
    final items = <Widget>[
      const _Section('חשבונות ויומנים', LucideIcons.refreshCw),
      const DeviceCalendarTile(),
      if (GoogleConfig.configured) const GoogleCalendarTile(),
      const _Section('מראה ותצוגה', LucideIcons.palette),
      if (Platform.isIOS) const _AppIconPicker(),
      _EnumChoice<ThemeChoice>(
        title: 'ערכת נושא',
        values: ThemeChoice.values,
        current: s.theme,
        label: (v) => v.label,
        onChanged: (v) => s.update((x) => x.theme = v),
      ),
      _EnumChoice<ColorIntensity>(
        title: 'עוצמת צבעי האירועים',
        values: ColorIntensity.values,
        current: s.colorIntensity,
        label: (v) => v.label,
        onChanged: (v) => s.update((x) => x.colorIntensity = v),
      ),
      _EnumChoice<int>(
        title: 'היום הראשון בשבוע',
        values: const [0, 1, 6],
        current: s.weekStartDay,
        label: (d) => const {0: 'ראשון', 1: 'שני', 6: 'שבת'}[d]!,
        onChanged: (v) => s.update((x) => x.weekStartDay = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.search),
        title: const Text('הצגת חיפושים אחרונים'),
        value: s.showRecentSearches,
        onChanged: (v) => s.update((x) {
          x.showRecentSearches = v;
          if (!v) x.recentSearches = [];
        }),
      ),
      _EnumChoice<bool>(
        title: 'אירועים בתצוגת חודש',
        values: const [false, true],
        current: s.monthOneLine,
        label: (v) => v ? 'שורה אחת לכל אירוע' : 'שם מלא כשיש מקום',
        onChanged: (v) => s.update((x) => x.monthOneLine = v),
      ),
      _EnumChoice<bool>(
        title: 'סגנון האירועים בסדר היום',
        values: const [false, true],
        current: s.agendaCards,
        label: (v) => v ? 'צבע מלא עם סמל' : 'איור בצד',
        onChanged: (v) => s.update((x) => x.agendaCards = v),
      ),
      _EnumChoice<bool>(
        title: 'סגנון האירועים בתצוגת יום ושבוע',
        values: const [false, true],
        current: s.timelineBarStyle,
        label: (v) => v ? 'פס צבע בצד' : 'צבע מלא',
        onChanged: (v) => s.update((x) => x.timelineBarStyle = v),
      ),
      _EnumChoice<double>(
        title: 'גודל כותרות האירועים בלוח',
        values: const [0.85, 1.0, 1.15, 1.3],
        current: [0.85, 1.0, 1.15, 1.3].reduce(
          (a, b) => (a - s.eventTextSize).abs() <= (b - s.eventTextSize).abs()
              ? a
              : b,
        ),
        label: (v) => switch (v) {
          0.85 => 'קטן',
          1.0 => 'רגיל',
          1.15 => 'גדול',
          _ => 'גדול מאוד',
        },
        onChanged: (v) => s.update((x) => x.eventTextSize = v),
      ),
      SwitchListTile(
        key: const ValueKey('illustrations'),
        secondary: const Icon(LucideIcons.image),
        title: const Text('איורים לאירועים'),
        subtitle: const Text(
          'איור לפי מילים בשם: ארוחה, טיסה, רופא, כושר ועוד',
        ),
        value: s.showIllustrations,
        onChanged: (v) => s.update((x) => x.showIllustrations = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.history),
        title: const Text('הסתרת אירועים מימים שעברו'),
        subtitle: const Text('בסדר היום ובחיפוש'),
        value: s.hidePastEvents,
        onChanged: (v) => s.update((x) => x.hidePastEvents = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.mousePointerClick),
        title: const Text('לחיצה על יום פותחת את ציר השעות'),
        subtitle: const Text('כבוי: לחיצה מציגה את סדר היום מתחת לחודש'),
        value: s.tapOpensDay,
        onChanged: (v) => s.update((x) => x.tapOpensDay = v),
      ),
      // חלופה נגישה לצביטה ולגרירת הידית: שלושת המצבים של החודש
      _EnumChoice<String>(
        title: 'תצוגת החודש (גם בצביטה ובגרירת הידית)',
        values: const ['full', 'list', 'week'],
        current: s.monthWeekMode
            ? 'week'
            : s.monthZoom > 1.05
                ? 'full'
                : 'list',
        label: (v) => switch (v) {
          'full' => 'חודש מלא',
          'list' => 'חודש ורשימה',
          _ => 'שבוע ורשימה',
        },
        onChanged: (v) => s.update((x) {
          x.monthWeekMode = v == 'week';
          x.monthZoom = v == 'full' ? 2.2 : 1.0;
        }),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.arrowUpDown),
        title: const Text('מעבר בין חודשים בגלילה אנכית'),
        subtitle: const Text('כבוי: החלקה ימינה ושמאלה'),
        value: s.verticalMonthScroll,
        onChanged: (v) => s.update((x) => x.verticalMonthScroll = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.eyeOff),
        title: const Text('הסתרת אירועים שסירבתי להם'),
        value: s.hideDeclined,
        onChanged: (v) => s.update((x) => x.hideDeclined = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.hash),
        title: const Text('מספרי שבועות'),
        subtitle: const Text('מספר השבוע בשנה בצד של תצוגת החודש'),
        value: s.showWeekNumbers,
        onChanged: (v) => s.update((x) => x.showWeekNumbers = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.sparkles),
        title: const Text('הסרת השעה מהכותרת'),
        subtitle: const Text('"פגישה מחר ב-10" נשמר כ"פגישה" בשעה 10:00'),
        value: s.removeTimesFromTitle,
        onChanged: (v) => s.update((x) => x.removeTimesFromTitle = v),
      ),
      const _Section('התראות', LucideIcons.bell),
      _MultiChoice(
        title: 'תזכורת ברירת מחדל לאירוע חדש',
        values: const [0, 5, 10, 15, 30, 60, 1440],
        current: s.defaultReminders,
        label: (m) => reminderLabel(m, false),
        onChanged: (v) => s.update((x) => x.defaultReminders = v),
      ),
      _MultiChoice(
        title: 'תזכורת ברירת מחדל לאירוע של כל היום',
        values: const [120, 0, 780, 960, 1440, 10080],
        current: s.defaultAllDayReminders,
        label: (m) => reminderLabel(m, true),
        onChanged: (v) => s.update((x) => x.defaultAllDayReminders = v),
      ),
      // ימי הולדת מאנשי הקשר: מתי להזכיר (כמו "תאריכים חשובים" בסמסונג)
      if (CalioScope.of(context).birthdays.enabled)
        _EnumChoice<int>(
          title: 'תזכורת לימי הולדת',
          values: const [-1, 0, 960, 10080],
          current: CalioScope.of(context).birthdays.reminder,
          label: (m) => m < 0 ? 'בלי' : reminderLabel(m, true),
          onChanged: (v) async {
            await CalioScope.of(context).birthdays.setReminder(v);
            s.update((_) {});
          },
        ),
      // אנדרואיד בלבד: באייפון אפל לא מאפשרת התראה במסך מלא לאפליקציות
      if (Platform.isAndroid)
        SwitchListTile(
          secondary: const Icon(LucideIcons.maximize),
          title: const Text('התראה במסך מלא'),
          subtitle: const Text('התראת אירוע שממלאת את המסך, גם כשהוא נעול'),
          value: s.fullScreenAlerts,
          onChanged: (v) => s.update((x) => x.fullScreenAlerts = v),
        ),
      _EnumChoice<int>(
        title: 'תקציר יומי בבוקר',
        values: const [-1, 6, 7, 8, 9],
        current: s.dailySummaryHour ?? -1,
        label: (v) => v < 0 ? 'כבוי' : '$v:00',
        onChanged: (v) =>
            s.update((x) => x.dailySummaryHour = v < 0 ? null : v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.calendarCheck),
        title: const Text('התראות לכל היומנים'),
        subtitle: const Text(
          'גם לאירועים מיומן האייפון ומ-Google. כדי שלא יגיעו פעמיים - לכבות את ההתראות של אפליקציית היומן בהגדרות הטלפון',
        ),
        value: s.remindAllCalendars,
        onChanged: (v) => s.update((x) => x.remindAllCalendars = v),
      ),
      SwitchListTile(
        key: const ValueKey('next-event-lock'),
        secondary: const Icon(LucideIcons.smartphone),
        title: const Text('האירוע הבא במסך הנעילה'),
        subtitle: const Text(
          'מ-3 שעות לפני האירוע: שם האירוע וספירה לאחור, גם ב-Dynamic Island',
        ),
        value: s.nextEventLockScreen,
        onChanged: (v) {
          s.update((x) => x.nextEventLockScreen = v);
          CalioScope.of(context).live.refresh();
        },
      ),
      // באייפון: התראות שעוברות גם במצב ריכוז - דרך הגדרות המערכת
      if (Platform.isIOS)
        ListTile(
          leading: const Icon(LucideIcons.moon),
          title: const Text('התראות גם במצב ריכוז'),
          subtitle: const Text(
            'בהגדרות האייפון: ריכוז > בוחרים מצב (למשל "לא להפריע") > אפליקציות > הוספה > Calio. '
            'מעכשיו כל התזכורות של Calio יעברו גם כשהמצב פעיל.',
          ),
          isThreeLine: true,
          // סמלים במרכז הגובה - כמו המתגים בשורות שמסביב
          titleAlignment: ListTileTitleAlignment.center,
          trailing: const Icon(LucideIcons.externalLink),
          onTap: () => launchUrl(Uri.parse('app-settings:')),
        ),
      if (Platform.isIOS)
        SwitchListTile(
          secondary: const Icon(LucideIcons.calendarDays),
          title: const Text('התאריך של היום על האייקון'),
          subtitle: const Text('מספר היום בחודש בתג של אייקון האפליקציה'),
          value: s.dateBadge,
          onChanged: (v) => s.update((x) => x.dateBadge = v),
        ),
      _EnumChoice<AlertSound>(
        title: 'צליל התראה',
        values: AlertSound.values,
        current: s.alertSound,
        label: (v) => v.label,
        onChanged: (v) => s.update((x) => x.alertSound = v),
      ),
      _EnumChoice<int>(
        title: 'נודניק',
        values: const [5, 10, 15, 30],
        current: s.snoozeMinutes,
        label: (v) => '$v דקות',
        onChanged: (v) => s.update((x) => x.snoozeMinutes = v),
      ),
      ListTile(
        key: const ValueKey('test-notification'),
        leading: const Icon(LucideIcons.bellRing),
        title: const Text('בדיקת התראות'),
        subtitle: const Text('שולח התראה עכשיו ומראה כמה מתוזמנות'),
        onTap: () async {
          final r = CalioScope.of(context).reminders;
          final messenger = ScaffoldMessenger.of(context);
          if (r == null) return;
          try {
            final n = await r.sendTest();
            messenger.showSnackBar(
              SnackBar(
                content: Text('נשלחה התראת בדיקה. מתוזמנות עוד $n התראות'),
              ),
            );
          } catch (e) {
            messenger.showSnackBar(
              SnackBar(content: Text('ההתראות לא עובדות: $e')),
            );
          }
        },
      ),
      const _Section('משימות', LucideIcons.listChecks),
      const TaskImportTile(),
      SwitchListTile(
        secondary: const Icon(LucideIcons.circleCheck),
        title: const Text('הצגת משימות שבוצעו בלוח'),
        value: s.showCompletedTasks,
        onChanged: (v) => s.update((x) => x.showCompletedTasks = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.listChecks),
        title: const Text('העברת משימות פתוחות להיום'),
        subtitle: const Text('משימה שעבר מועדה ולא הושלמה עוברת להיום בפתיחה'),
        value: s.rollOverTasks,
        onChanged: (v) => s.update((x) => x.rollOverTasks = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.bellRing),
        title: const Text('תזכורת למשימות'),
        subtitle: const Text('ב-9:00 ביום היעד'),
        value: s.taskReminders,
        onChanged: (v) => s.update((x) => x.taskReminders = v),
      ),
      const _Section('מקומות וניווט', LucideIcons.mapPin),
      for (final (home, icon, name) in [
        (true, LucideIcons.house, 'בית'),
        (false, LucideIcons.briefcase, 'עבודה'),
      ])
        ListTile(
          leading: Icon(icon),
          title: Text(name),
          subtitle: Text(
            decodePlace(home ? s.homePlace : s.workPlace)?.label ??
                'לא נקבע - לבחירה מהירה במיקום ובתזכורת לפי מקום',
          ),
          trailing: (home ? s.homePlace : s.workPlace) == null
              ? null
              : IconButton(
                  tooltip: 'הסרת $name',
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => s.update((x) {
                    if (home) {
                      x.homePlace = null;
                    } else {
                      x.workPlace = null;
                    }
                  }),
                ),
          onTap: () async {
            final p = await pickSavedPlace(context, name);
            if (p == null) return;
            s.update((x) {
              if (home) {
                x.homePlace = encodePlace(p);
              } else {
                x.workPlace = encodePlace(p);
              }
            });
          },
        ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.mapPin),
        title: const Text('שם המקום במקום כתובת'),
        subtitle: const Text('"סינמטק ירושלים" במקום הכתובת המלאה'),
        value: s.showPlaceNames,
        onChanged: (v) => s.update((x) => x.showPlaceNames = v),
      ),
      // בחירה אחת: לשאול כל פעם, או אפליקציה קבועה
      _EnumChoice<NavApp?>(
        title: 'אפליקציית ניווט',
        values: const [null, ...NavApp.values],
        current: s.navAsk ? null : s.navApp,
        label: (v) => v?.label ?? 'לשאול כל פעם',
        onChanged: (v) => s.update((x) {
          x.navAsk = v == null;
          if (v != null) x.navApp = v;
        }),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.bus),
        title: const Text('תחבורה וניווט'),
        subtitle: const Text('כפתור ניווט לאירועים עם מיקום ותזכורת יציאה'),
        value: s.transitEnabled,
        onChanged: (v) => s.update((x) => x.transitEnabled = v),
      ),
      if (s.transitEnabled) ...[
        SwitchListTile(
          secondary: const Icon(LucideIcons.alarmClock),
          title: const Text('תזכורת יציאה'),
          subtitle: const Text(
            'לפי זמן הנסיעה שהוגדר באירוע. הערכה ידנית, לא זמן אמת',
          ),
          value: s.leaveReminder,
          onChanged: (v) => s.update((x) => x.leaveReminder = v),
        ),
        _EnumChoice<int>(
          title: 'מרווח ביטחון ליציאה',
          values: const [0, 5, 15, 30],
          current: s.leaveMargin,
          label: (v) => v == 0 ? 'בלי' : '$v דקות',
          onChanged: (v) => s.update((x) => x.leaveMargin = v),
        ),
      ],
      _Section('שבת וחג', null, custom: const ShabbatCandlesIcon(size: 20)),
      // שבת וחג - בתפריט משלו (כבוי כברירת מחדל)
      ListTile(
        key: const ValueKey('shabbat-settings'),
        leading: const ShabbatCandlesIcon(size: 22),
        title: const Text('שבת וחג'),
        subtitle: Text(
          s.showShabbatTimes
              ? 'פעיל · ${s.location.name}'
              : 'כבוי - הדלקת נרות, הבדלה, זמני היום והשתקה',
        ),
        trailing: const Icon(LucideIcons.chevronLeft),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ShabbatSettingsPage()),
        ),
      ),
      const _Section('נגישות', LucideIcons.accessibility),
      ListTile(
        // סמל כמו בשאר השורות - הכותרת מיושרת עם הכותרות שמתחת
        leading: const Icon(Icons.format_size),
        title: const Text('גודל טקסט'),
        subtitle: Semantics(
          label: 'גודל טקסט',
          child: Slider(
            value: s.textScale,
            min: 0.9,
            max: 2.0,
            divisions: 11,
            label: '${(s.textScale * 100).round()}%',
            semanticFormatterCallback: (v) => '${(v * 100).round()} אחוז',
            onChanged: (v) => s.update((x) => x.textScale = v),
          ),
        ),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.contrast),
        title: const Text('ניגודיות גבוהה'),
        subtitle: const Text('גם מבטל שקיפות בסרגל'),
        value: s.highContrast,
        onChanged: (v) => s.update((x) => x.highContrast = v),
      ),
      SwitchListTile(
        secondary: const Icon(LucideIcons.pause),
        title: const Text('הפחתת תנועה'),
        value: s.reduceMotion,
        onChanged: (v) => s.update((x) => x.reduceMotion = v),
      ),
      const _Section('ארגון אירועים', LucideIcons.tag),
      ListTile(
        key: const ValueKey('settings-categories'),
        leading: const Icon(LucideIcons.tag),
        title: const Text('קטגוריות'),
        subtitle: const Text('קיבוץ אירועים - אפשר כמה לכל אירוע'),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const CategoriesPage())),
      ),
      ListTile(
        key: const ValueKey('settings-templates'),
        leading: const Icon(LucideIcons.bookmark),
        title: const Text('תבניות שמורות'),
        subtitle: Text('${s.templates.length} תבניות'),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const TemplatesPage())),
      ),
      ListTile(
        key: const ValueKey('settings-color-rules'),
        leading: const Icon(LucideIcons.palette),
        title: const Text('צביעה לפי תנאים'),
        subtitle: const Text(
          'צבע אוטומטי לפי כותרת, מיקום, קטגוריה או משתתפים',
        ),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const ColorRulesPage())),
      ),
      const GroqKeyTile(),
      const _Section('נתונים', LucideIcons.database),
      const _IcloudCalendarTile(),
      const BackupTiles(),
      ListTile(
        leading: const Icon(LucideIcons.share2),
        title: const Text('ייצוא האירועים לקובץ יומן (ICS)'),
        subtitle: const Text('כל האירועים המקומיים, לגיבוי או ליומן אחר'),
        onTap: () => ShareService.shareIcs(
          CalioScope.of(context).repo.allLocalEvents(),
          name: 'calio-export',
        ),
      ),
      ListTile(
        key: const ValueKey('settings-dedupe'),
        leading: const Icon(LucideIcons.copyMinus),
        title: const Text('ניקוי כפילויות'),
        subtitle: const Text(
          'אירועים של Calio שקיימים גם ביומן האייפון או ב-Google',
        ),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const DedupePage())),
      ),
      ListTile(
        leading: const Icon(LucideIcons.trash2),
        title: const Text('סל מחזור'),
        subtitle: const Text('פריטים נשמרים 30 יום'),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const TrashPage())),
      ),
      const ListTile(
        leading: Icon(LucideIcons.lock),
        title: Text('פרטיות'),
        subtitle: Text(
          'אירועים מקומיים נשמרים רק במכשיר. יומני Google ו-Apple מסתנכרנים ישירות מול החשבון שלך, בלי שרת ביניים',
        ),
      ),
      const SizedBox(height: 16),
      const Center(child: CalioLogo(size: 56)),
      const SizedBox(height: 8),
      const Center(child: CalioWordmark(fontSize: 20)),
      const Center(child: Text('גרסה 0.1.0')),
    ];
    if (_query.trim().isEmpty) return items;
    final found = _filter(items);
    if (found.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: Text('לא נמצאו הגדרות')),
        ),
      ];
    }
    return found;
  }

  /// חלוקה לקבוצות לפי כותרות הקטעים; מה שאחרי הקבוצה האחרונה (לוגו, גרסה) - סיום.
  (List<(_Section, List<Widget>)>, List<Widget>) _groups(List<Widget> items) {
    final out = <(_Section, List<Widget>)>[];
    final footer = <Widget>[];
    for (final w in items) {
      if (w is _Section) {
        out.add((w, <Widget>[]));
      } else if (w is SizedBox || w is Center) {
        footer.add(w);
      } else if (out.isNotEmpty) {
        out.last.$2.add(w);
      }
    }
    return (out, footer);
  }

  List<Widget> _categories(BuildContext context, AppSettings s) {
    final (groups, footer) = _groups(_settingsItems(context, s));
    final scheme = Theme.of(context).colorScheme;
    return [
      for (final (sec, items) in groups)
        ListTile(
          key: ValueKey('settings-group-${sec.title}'),
          leading: IconTheme(
            data: IconThemeData(color: scheme.primary, size: 24),
            child: sec.custom ?? Icon(sec.icon),
          ),
          title: Text(
            sec.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          // תקציר קבוע (לא טקסט חיפוש, שכולל מילות מפתח)
          subtitle: Text(
            const {
                  'חשבונות ויומנים': 'יומני האייפון, Google',
                  'מראה ותצוגה': 'ערכת נושא, צבעים, גודל כותרות, תצוגת החודש',
                  'התראות': 'תזכורות ברירת מחדל, תקציר בוקר, צליל, נודניק',
                  'משימות': 'ייבוא וסנכרון, תזכורת למשימות',
                  'מקומות וניווט': 'בית ועבודה, אפליקציית ניווט, תחבורה',
                  'שבת וחג': 'זמני שבת, הדלקת נרות והבדלה',
                  'נגישות': 'גודל טקסט, ניגודיות, הפחתת תנועה',
                  'ארגון אירועים': 'קטגוריות, תבניות, צביעה לפי תנאים',
                  'נתונים': 'גיבוי, ייצוא, ניקוי כפילויות, סל מחזור',
                }[sec.title] ??
                '',
            // בלי הגבלת שורות: בטקסט גדול התיאור יורד שורה ולא נחתך
          ),
          trailing: const Icon(LucideIcons.chevronLeft),
          onTap: () {
            // קבוצה של פריט אחד שפותח דף משלו (שבת וחג) - ישר אליו
            if (items.length == 1 && items.first is ListTile) {
              (items.first as ListTile).onTap?.call();
              return;
            }
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(sec.title)),
                  body: ListenableBuilder(
                    listenable: s,
                    builder: (ctx, _) {
                      final (gs, _) = _groups(_settingsItems(ctx, s));
                      final mine = gs
                          .where((g) => g.$1.title == sec.title)
                          .map((g) => g.$2)
                          .firstOrNull;
                      return ListView(
                        padding: const EdgeInsets.only(bottom: 32),
                        children: mine ?? const [],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ...footer,
    ];
  }
}

class _LocationDialog extends StatefulWidget {
  const _LocationDialog();
  @override
  State<_LocationDialog> createState() => _LocationDialogState();
}

class _LocationDialogState extends State<_LocationDialog> {
  final _name = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _tz = TextEditingController(text: 'Asia/Jerusalem');
  String? _error;

  void _saveCustom() {
    final lat = double.tryParse(_lat.text.trim());
    final lng = double.tryParse(_lng.text.trim());
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
      setState(() => _error = 'קואורדינטות לא תקינות');
      return;
    }
    Navigator.pop(
      context,
      GeoLocation(
        name: _name.text.trim().isEmpty ? 'מיקום מותאם' : _name.text.trim(),
        latitude: lat,
        longitude: lng,
        tzid: _tz.text.trim().isEmpty ? 'Asia/Jerusalem' : _tz.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('בחירת מיקום'),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final l in builtInLocations)
              ListTile(
                title: Text(l.name),
                onTap: () => Navigator.pop(context, l),
              ),
            const Divider(),
            const Text('כל יישוב אחר - לפי קואורדינטות:'),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'שם (לתצוגה)'),
            ),
            TextField(
              controller: _lat,
              decoration: const InputDecoration(
                labelText: 'קו רוחב (למשל 31.7683)',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            TextField(
              controller: _lng,
              decoration: const InputDecoration(
                labelText: 'קו אורך (למשל 35.2137)',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            TextField(
              controller: _tz,
              decoration: const InputDecoration(labelText: 'אזור זמן IANA'),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ביטול'),
        ),
        FilledButton(
          onPressed: _saveCustom,
          child: const Text('שמירת קואורדינטות'),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget? custom;
  const _Section(this.title, this.icon, {this.custom});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            IconTheme(
              data: IconThemeData(color: scheme.onSurfaceVariant, size: 20),
              child: custom ?? Icon(icon),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadioTile<T> extends StatelessWidget {
  final T value;
  final T group;
  final String title;
  final String subtitle;
  final ValueChanged<T> onChanged;
  const _RadioTile({
    super.key,
    required this.value,
    required this.group,
    required this.title,
    required this.subtitle,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == group;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: ListTile(
        leading: Icon(
          selected ? LucideIcons.circleCheck : LucideIcons.circle,
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
        ),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        selected: selected,
        selectedColor: scheme.primary,
        onTap: () => onChanged(value),
      ),
    );
  }
}

/// בחירה מרובה בצ׳יפים (למשל כמה תזכורות ברירת מחדל).
class _MultiChoice extends StatelessWidget {
  final String title;
  final List<int> values;
  final List<int> current;
  final String Function(int) label;
  final ValueChanged<List<int>> onChanged;
  const _MultiChoice({
    required this.title,
    required this.values,
    required this.current,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in {...values, ...current})
                FilterChip(
                  label: Text(label(v)),
                  selected: current.contains(v),
                  selectedColor: scheme.primary.withValues(alpha: 0.14),
                  onSelected: (on) => onChanged(
                    on
                        ? ([...current, v]..sort())
                        : current.where((x) => x != v).toList(),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// בחירת סמל האפליקציה (אייפון): כחול / אמצע / ניטרלי - כל אחד בגרסה בהירה וכהה.
class _AppIconPicker extends StatefulWidget {
  const _AppIconPicker();
  @override
  State<_AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<_AppIconPicker> {
  static const _ch = MethodChannel('calio/app_icon');
  static const _options = [
    ('AppIcon', 'כחול'),
    ('AppIconMiddle', 'אמצע'),
    ('AppIconNeutral', 'ניטרלי'),
  ];
  String _current = 'AppIcon';

  @override
  void initState() {
    super.initState();
    _ch.invokeMethod<String>('current').then((v) {
      if (mounted) setState(() => _current = v ?? 'AppIcon');
    }).catchError((_) {});
  }

  Future<void> _set(String name) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _ch.invokeMethod<bool>('set', name == 'AppIcon' ? null : name);
      if (mounted) setState(() => _current = name);
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('לא הצלחתי להחליף את הסמל')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('אייקון האפליקציה'),
          const SizedBox(height: 2),
          Text(
            'הבחירה משנה את הסמל גם במצב בהיר וגם במצב כהה',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final (name, label) in _options)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                button: true,
                selected: name == _current,
                label: 'סמל $label',
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey('app-icon-$name'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _set(name),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: name == _current
                            ? scheme.primary
                            : scheme.outlineVariant,
                        width: name == _current ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        for (final m in ['light', 'dark'])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: Image.asset(
                                'assets/brand/icon_${name}_$m.png',
                                width: 48,
                                height: 48,
                              ),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Expanded(child: Text(label)),
                        if (name == _current)
                          Icon(LucideIcons.check, color: scheme.primary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EnumChoice<T> extends StatelessWidget {
  final String title;
  final List<T> values;
  final T current;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  const _EnumChoice({
    required this.title,
    required this.values,
    required this.current,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title),
          const SizedBox(height: 6),
          // טקסט גדול מאוד: כפתור שלא נכנס בשורה נשבר לשתי שורות (לא נחתך)
          LayoutBuilder(
            builder: (context, c) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in values)
                  ChoiceChip(
                    label: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: c.maxWidth - 40),
                      child: Text(label(v), softWrap: true),
                    ),
                    selected: v == current,
                    selectedColor: scheme.primary.withValues(alpha: 0.14),
                    onSelected: (_) => onChanged(v),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// חיבור יומני המכשיר: מצב, חיבור, רענון וניתוק (סעיף 5.1 - ניהול חשבונות).
class DeviceCalendarTile extends StatelessWidget {
  const DeviceCalendarTile({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final device = services.device;
    final scheme = Theme.of(context).colorScheme;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final name = ios ? 'יומן האייפון' : 'יומן הטלפון';
    return ListenableBuilder(
      listenable: device,
      builder: (context, _) {
        final last = device.lastSync;
        final String status;
        if (!device.connected) {
          status = ios
              ? 'iCloud, Google וכל חשבון שמחובר ליומן באייפון'
              : 'סמסונג, Google וכל חשבון שמחובר ליומן במכשיר';
        } else if (device.syncing) {
          status = 'מסנכרן...';
        } else if (device.lastError != null) {
          status = 'שגיאה: ${device.lastError}';
        } else if (last != null) {
          status =
              'מחובר · עודכן ${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}';
        } else {
          status = 'מחובר';
        }
        return Column(
          children: [
            adaptiveTrailing(
              context,
              ListTile(
                key: const ValueKey('device-calendar-tile'),
                leading: Icon(
                  LucideIcons.calendarSync,
                  color: device.connected ? scheme.primary : null,
                ),
                title: Text(name),
                subtitle: Text(
                  status,
                  style: device.lastError != null && device.connected
                      ? TextStyle(color: scheme.error)
                      : null,
                ),
                trailing: device.connected
                    ? IconButton(
                        tooltip: 'רענון',
                        icon: const Icon(LucideIcons.refreshCw),
                        onPressed: device.syncing ? null : device.sync,
                      )
                    : FilledButton(
                        key: const ValueKey('device-connect'),
                        onPressed: () async {
                          final ok = await device.connect();
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  device.lastError ?? 'החיבור נכשל',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('חיבור'),
                      ),
              ),
            ),
            if (device.connected)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 16,
                    bottom: 4,
                  ),
                  child: TextButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('ניתוק $name'),
                          content: const Text(
                            'האירועים יוסרו מ-Calio בלבד. ביומן של המכשיר לא יימחק דבר.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('ביטול'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('ניתוק'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) device.disconnect();
                    },
                    icon: const Icon(LucideIcons.unlink),
                    label: const Text('ניתוק'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// חשבון Google: התחברות דרך דפדפן המערכת, מצב, רענון וניתוק.
class GoogleCalendarTile extends StatelessWidget {
  const GoogleCalendarTile({super.key});

  @override
  Widget build(BuildContext context) {
    final g = CalioScope.of(context).google;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) {
        final last = g.lastSync;
        final status = !g.connected
            ? 'יומני Google ישירות, גם בלי יומן האייפון'
            : g.syncing
                ? 'מסנכרן...'
                : g.lastError != null
                    ? 'שגיאה: ${g.lastError}'
                    : '${g.account ?? 'מחובר'}${last == null ? '' : ' · עודכן ${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}'}';
        return Column(
          children: [
            adaptiveTrailing(
              context,
              ListTile(
                key: const ValueKey('google-tile'),
                leading: Icon(
                  LucideIcons.calendarDays,
                  color: g.connected ? scheme.primary : null,
                ),
                title: const Text('Google Calendar'),
                subtitle: Text(
                  status,
                  style: g.lastError != null && g.connected
                      ? TextStyle(color: scheme.error)
                      : null,
                ),
                trailing: g.connected && !g.needsReauth
                    ? IconButton(
                        tooltip: 'רענון',
                        icon: const Icon(LucideIcons.refreshCw),
                        onPressed: g.syncing ? null : g.sync,
                      )
                    : FilledButton(
                        onPressed: () async {
                          final ok = await g.connect();
                          if (!ok && g.lastError != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(g.lastError!)),
                            );
                          }
                        },
                        child: Text(
                          g.needsReauth ? 'התחברות מחדש' : 'התחברות',
                        ),
                      ),
              ),
            ),
            if (g.connected)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 16,
                    bottom: 4,
                  ),
                  child: TextButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('ניתוק Google'),
                          content: const Text(
                            'האירועים יוסרו מ-Calio בלבד. ב-Google לא יימחק דבר.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('ביטול'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('ניתוק'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) await g.disconnect();
                    },
                    icon: const Icon(LucideIcons.unlink),
                    label: const Text('ניתוק'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// ייבוא משימות: תזכורות של Apple ו-Google Tasks (סמסונג - דרך Google).
class TaskImportTile extends StatelessWidget {
  const TaskImportTile({super.key});

  @override
  Widget build(BuildContext context) {
    final t = CalioScope.of(context).tasks;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (TaskImportService.appleSupported)
            SwitchListTile(
              key: const ValueKey('tasks-apple'),
              secondary: const Icon(LucideIcons.listChecks),
              title: const Text('משימות מהתזכורות של Apple'),
              subtitle: const Text(
                'כולל רשימות iCloud. סימון "בוצע" מתעדכן גם שם',
              ),
              value: t.appleEnabled,
              onChanged: (v) => v ? t.enableApple() : t.disableApple(),
            ),
          if (TaskImportService.samsungSupported)
            SwitchListTile(
              key: const ValueKey('tasks-samsung'),
              secondary: const Icon(LucideIcons.listChecks),
              title: const Text('משימות מסמסונג (ניסיוני)'),
              subtitle: Text(
                t.samsungReport ??
                    'קריאה בלבד. אם סמסונג חוסמת - אפשר דרך Google Tasks',
              ),
              value: t.samsungEnabled,
              onChanged: (v) => v ? t.enableSamsung() : t.disableSamsung(),
            ),
          if (GoogleConfig.configured)
            SwitchListTile(
              key: const ValueKey('tasks-google'),
              secondary: const Icon(LucideIcons.listTodo),
              title: const Text('משימות מ-Google Tasks'),
              subtitle: Text(
                TaskImportService.appleSupported
                    ? 'כל הרשימות בחשבון Google'
                    : 'כל הרשימות בחשבון Google. גם הדרך לייבא משימות מסמסונג: לסנכרן את התזכורות של סמסונג עם Google',
              ),
              value: t.googleEnabled,
              onChanged: (v) => v ? t.enableGoogle() : t.disableGoogle(),
            ),
          // סנכרון דו-כיווני: איפה נשמרת משימה חדשה
          if ((t.appleEnabled && TaskImportService.appleSupported) ||
              t.googleEnabled)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('משימה חדשה נשמרת ב'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, l) in [
                        ('calio', 'Calio'),
                        if (t.appleEnabled && TaskImportService.appleSupported)
                          ('apple', 'תזכורות של אפל'),
                        if (t.googleEnabled) ('google', 'Google Tasks'),
                      ])
                        ChoiceChip(
                          label: Text(l),
                          selected: t.newTasksTarget == v,
                          onSelected: (_) => t.newTasksTarget = v,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (t.syncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(),
            ),
          if (t.lastError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(t.lastError!, style: TextStyle(color: scheme.error)),
            ),
        ],
      ),
    );
  }
}

/// מפתח Groq לזיהוי אירועים מצילומים בענן (לא חובה).
class GroqKeyTile extends StatefulWidget {
  const GroqKeyTile({super.key});

  @override
  State<GroqKeyTile> createState() => _GroqKeyTileState();
}

class _GroqKeyTileState extends State<GroqKeyTile> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await CalioScope.of(context).ai.load();
      if (mounted) setState(() {});
    });
  }

  Future<void> _edit() async {
    final ai = CalioScope.of(context).ai;
    final key = TextEditingController();
    final model = TextEditingController(text: ai.model);
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('זיהוי בענן (Groq)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'לזיהוי מדויק של צילומים (לוח משמרות, מודעות, כרטיסים). התמונה נשלחת ל-Groq. מפתח חינמי: console.groq.com ← API Keys.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: key,
                obscureText: true,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'מפתח API',
                  hintText:
                      ai.configured ? 'שמור - להחלפה הדבק חדש' : 'gsk_...',
                ),
              ),
              TextField(
                controller: model,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'מודל'),
              ),
            ],
          ),
        ),
        actions: [
          if (ai.configured)
            TextButton(
              onPressed: () => Navigator.pop(c, '-'),
              child: const Text('הסרת המפתח'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'save'),
            child: const Text('שמירה'),
          ),
        ],
      ),
    );
    if (r == '-') await ai.setKey(null);
    if (r == 'save') {
      if (key.text.trim().isEmpty) {
        await ai.setModel(model.text);
      } else {
        await ai.setKey(key.text, modelId: model.text);
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ai = CalioScope.of(context).ai;
    return ListTile(
      key: const ValueKey('settings-groq'),
      leading: const Icon(LucideIcons.camera),
      title: const Text('זיהוי אירועים מצילומים בענן'),
      subtitle: Text(
        ai.configured
            ? 'פעיל - Groq (${ai.model})'
            : 'כבוי - הכל מפוענח במכשיר',
      ),
      onTap: _edit,
    );
  }
}

/// גיבוי ושחזור: קובץ אחד עם כל האירועים המקומיים, המשימות, הקטגוריות,
/// התבניות וההגדרות.
class BackupTiles extends StatelessWidget {
  const BackupTiles({super.key});

  Future<void> _backup(BuildContext context) async {
    final repo = CalioScope.of(context).repo;
    final dir = await getTemporaryDirectory();
    final d = DateTime.now();
    final f = File(
      '${dir.path}/calio-backup-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.json',
    );
    await f.writeAsString(jsonEncode(repo.exportBackup()));
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'application/json')],
        subject: 'גיבוי Calio',
      ),
    );
  }

  Future<void> _restore(BuildContext context) async {
    final services = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final file = await fs.openFile(
      acceptedTypeGroups: const [
        fs.XTypeGroup(
          label: 'גיבוי Calio',
          extensions: ['json'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('שחזור מגיבוי'),
        content: Text(
          'לשחזר מ-"${file.name}"? אירועים ומשימות מהגיבוי יתווספו, ואם כבר קיימים - יתעדכנו לגרסה שבגיבוי. שום דבר לא יימחק.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('שחזור'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final n = services.repo.importBackup(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
      services.settings.reload();
      messenger.showSnackBar(SnackBar(content: Text('שוחזרו $n פריטים')));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is FormatException
                ? e.message
                : 'הקובץ לא נקרא - ודא שזה קובץ גיבוי של Calio',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          ListTile(
            key: const ValueKey('backup'),
            leading: const Icon(LucideIcons.hardDriveDownload),
            title: const Text('גיבוי'),
            subtitle: const Text(
              'קובץ אחד עם האירועים המקומיים, המשימות, הקטגוריות, התבניות וההגדרות - לשמירה בקבצים, במייל או בדרייב',
            ),
            onTap: () => _backup(context),
          ),
          ListenableBuilder(
            listenable: CalioScope.of(context).settings,
            builder: (context, _) {
              final st = CalioScope.of(context).settings;
              final last = st.lastAutoBackup == null
                  ? null
                  : DateTime.tryParse(st.lastAutoBackup!);
              return SwitchListTile(
                key: const ValueKey('auto-backup'),
                secondary: const Icon(LucideIcons.history),
                title: const Text('גיבוי אוטומטי שבועי'),
                subtitle: Text(
                  [
                    'קבצים ← בטלפון שלי ← Calio ← גיבויים',
                    if (last != null)
                      'אחרון: ${last.day}.${last.month} ${hhmm(last)}',
                  ].join('\n'),
                ),
                value: st.autoBackup,
                onChanged: (v) async {
                  st.update((x) => x.autoBackup = v);
                  if (v)
                    await AutoBackup.run(CalioScope.of(context), force: true);
                },
              );
            },
          ),
          ListTile(
            key: const ValueKey('restore'),
            leading: const Icon(LucideIcons.hardDriveUpload),
            title: const Text('שחזור מגיבוי'),
            onTap: () => _restore(context),
          ),
        ],
      );
}

/// שבת וחג: הדלקת נרות, הבדלה, זמני היום, תזכורת והשתקה - בתפריט משלו.
class ShabbatSettingsPage extends StatelessWidget {
  const ShabbatSettingsPage({super.key});

  Future<void> _pickLocation(BuildContext context) async {
    final s = CalioScope.of(context).settings;
    final picked = await showDialog<GeoLocation>(
      context: context,
      builder: (_) => const _LocationDialog(),
    );
    if (picked != null) s.update((x) => x.location = picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context).settings;
    return Scaffold(
      appBar: AppBar(title: const Text('שבת וחג')),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => ListView(
          children: [
            SwitchListTile(
              secondary: const Icon(LucideIcons.flame),
              title: const Text('הצגת הדלקת נרות והבדלה'),
              value: s.showShabbatTimes,
              onChanged: (v) => s.update((x) => x.showShabbatTimes = v),
            ),
            SwitchListTile(
              secondary: const Icon(LucideIcons.sunrise),
              title: const Text('זמני היום'),
              subtitle: const Text(
                'זריחה, סוף זמן ק״ש, חצות, שקיעה ועוד - מתחת לכל יום',
              ),
              value: s.showZmanim,
              onChanged: (v) => s.update((x) => x.showZmanim = v),
            ),
            if (s.showShabbatTimes) ...[
              SwitchListTile(
                key: const ValueKey('auto-location'),
                secondary: const Icon(LucideIcons.locateFixed),
                title: const Text('לפי המיקום שלי'),
                subtitle: const Text('הזמנים מתעדכנים לבד כשעוברים מקום'),
                value: s.autoLocation,
                onChanged: (v) async {
                  final messenger = ScaffoldMessenger.of(context);
                  s.update((x) => x.autoLocation = v);
                  if (v && !await refreshAutoLocation(s, force: true)) {
                    s.update((x) => x.autoLocation = false);
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'אין גישה למיקום - אפשר לאשר בהגדרות האייפון ← Calio ← מיקום',
                        ),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(LucideIcons.mapPin),
                title: const Text('מיקום לחישוב'),
                subtitle: Text(
                  '${s.location.name} (${s.location.latitude.toStringAsFixed(4)}, ${s.location.longitude.toStringAsFixed(4)})',
                ),
                enabled: !s.autoLocation,
                onTap: () => _pickLocation(context),
              ),
              _EnumChoice<int>(
                title: 'הדלקת נרות לפני השקיעה',
                values: const [18, 20, 22, 30, 40],
                current: s.candleMinutes,
                label: (v) => '$v דקות',
                onChanged: (v) => s.update((x) => x.candleMinutes = v),
              ),
              _EnumChoice<HavdalahMethod>(
                title: 'שיטת הבדלה',
                values: HavdalahMethod.values,
                current: s.havdalahMethod,
                label: (v) => v.label,
                onChanged: (v) => s.update((x) => x.havdalahMethod = v),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  'מנהג הדלקה אינו נקבע אוטומטית לפי המיקום. הזמנים מחושבים מקומית ואינם פסיקה הלכתית.',
                ),
              ),
            ],
            _EnumChoice<int>(
              title: 'תזכורת לפני הדלקת נרות',
              values: const [0, 15, 30, 60, 120],
              current: s.candleReminder,
              label: (v) => v == 0
                  ? 'כבוי'
                  : (v < 60 ? '$v דקות' : (v == 60 ? 'שעה' : 'שעתיים')),
              onChanged: (v) => s.update((x) => x.candleReminder = v),
            ),
            SwitchListTile(
              secondary: const Icon(LucideIcons.bellOff),
              title: const Text('השתקה בשבת ובחג'),
              subtitle: const Text(
                'התראות של Calio לא יופיעו מהדלקת הנרות ועד ההבדלה',
              ),
              value: s.muteOnShabbat,
              onChanged: (v) => s.update((x) => x.muteOnShabbat = v),
            ),
          ],
        ),
      ),
    );
  }
}

/// יומן "Calio" בתוך יומני האייפון (iCloud): אירועים חדשים נשמרים בו, ומופיעים
/// ביומן של אפל, בשעון וב-Mac. אירועים פרטיים נשארים ב-Calio בלבד.
class _IcloudCalendarTile extends StatelessWidget {
  const _IcloudCalendarTile();

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([s.settings, s.repo]),
      builder: (context, _) {
        final id = s.settings.defaultCalendarId;
        final on = id != null && s.repo.calendar(id) != null;
        return SwitchListTile(
          key: const ValueKey('icloud-calendar'),
          secondary: const Icon(LucideIcons.calendarSync),
          title: const Text('שמירת האירועים של Calio ביומני האייפון'),
          subtitle: const Text(
            'יומן "Calio" ב-iCloud - מופיע ביומן של אפל, בשעון וב-Mac. אירועים פרטיים נשארים ב-Calio',
          ),
          value: on,
          onChanged: (v) async {
            final messenger = ScaffoldMessenger.of(context);
            final navigator = Navigator.of(context);
            if (!v) {
              s.settings.update((x) => x.defaultCalendarId = null);
              return;
            }
            final cal = await s.device.ensureCalioCalendar();
            if (cal == null) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text(
                    'אין גישה ליומני האייפון - אפשר לאשר בהגדרות האייפון ← Calio ← יומנים',
                  ),
                ),
              );
              return;
            }
            s.settings.update((x) => x.defaultCalendarId = cal);
            messenger.showSnackBar(
              SnackBar(
                persist: false,
                duration: const Duration(seconds: 8),
                content: const Text(
                  'אירועים חדשים יישמרו ביומן "Calio". להעביר גם את הקיימים?',
                ),
                action: SnackBarAction(
                  label: 'העברה',
                  onPressed: () => navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MoveEventsPage(from: 'local-personal', to: cal),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// טקסט גדול מאוד: הכפתור שבצד השורה עובר מתחת לטקסט - כדי ששם כמו
/// "Google Calendar" לא יישבר באמצע מילה ברוחב צר
Widget adaptiveTrailing(BuildContext context, ListTile t) {
  final big = MediaQuery.textScalerOf(context).scale(10) > 15;
  if (!big || t.trailing == null) return t;
  return ListTile(
    key: t.key,
    leading: t.leading,
    title: t.title,
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (t.subtitle != null) t.subtitle!,
        const SizedBox(height: 6),
        t.trailing!,
      ],
    ),
  );
}
