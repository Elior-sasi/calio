import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../widgets/glass.dart';

import '../../app/app.dart';
import '../../app/services.dart';
import '../../app/settings.dart';
import '../../widgets/floating_nav_bar.dart';
import '../calendar/calendar_page.dart';
import '../calendar/event_editor.dart';
import '../calendar/event_actions.dart' show EventActions;
import '../../domain/hebrew_date.dart' show CivilDate;
import '../calendar/ics_import_sheet.dart';
import '../settings/settings_page.dart';
import '../tasks/tasks_page.dart';
import '../../integrations/location.dart' show refreshAutoLocation;
import '../settings/dedupe_page.dart' show restoreHiddenDuplicating;
import '../../integrations/auto_backup.dart';
import '../../integrations/travel_refresh.dart';
import '../search/search_page.dart';
import 'side_menu.dart';
import '../../integrations/google_calendar.dart' show GoogleCalendarService;
import 'shared_added_banner.dart';
import 'add_arc.dart';
import '../tasks/task_quick_add.dart' show showNewTaskSheet;

/// ריווח תחתון לתוכן גליל: safe area (כולל גובה הסרגל, כש-Scaffold.extendBody פעיל)
/// ועוד מקום לכפתור הפלוס הצף כדי שהפריט האחרון לא יוסתר.
double contentBottomPadding(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 88;

const tabDestinations = [
  NavDestinationData(LucideIcons.calendarDays, 'יומן'),
  NavDestinationData(LucideIcons.listChecks, 'משימות'),
  NavDestinationData(LucideIcons.settings, 'הגדרות'),
];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int tab = 0;
  bool _autoVisible = true;
  // הפלוס נעלם בגלילה למטה (לא מסתיר את הלוח) וחוזר בגלילה למעלה
  bool _fabVisible = true;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _tasksKey = GlobalKey<TasksPageState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // קובצי יומן שנפתחו ב-Calio (מהמייל / מהקבצים)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      OpenFileHandler.onAction = _runAction;
      if (mounted) OpenFileHandler.attach(() => context);
      // אירועים שאחרים הוסיפו ליומני Google משותפים - פס בראש המסך
      if (mounted) {
        _google = CalioScope.of(context).google..addListener(_sharedAdded);
        _sharedAdded();
      }
      // יומנים שהוסתרו בעבר ב"ניקוי כפילויות" חוזרים (רק הכפילויות מוסתרות)
      if (!mounted) return;
      AutoBackup.run(CalioScope.of(context));
      final back = restoreHiddenDuplicating(CalioScope.of(context));
      if (back.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${back.join(', ')} מוצגים שוב - רק הכפילויות שבהם מוסתרות',
            ),
          ),
        );
      }
    });
  }

  CalendarController? _cal;
  CalendarViewKind? _lastView;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cal = CalioScope.of(context).calendar;
    if (cal != _cal) {
      _cal?.removeListener(_onCalendarChange);
      _cal = cal..addListener(_onCalendarChange);
      _lastView = cal.view;
    }
  }

  // מעבר תצוגה מחזיר את סרגל הניווט שהוסתר בגלילה
  void _onCalendarChange() {
    final v = _cal!.view;
    if (v != _lastView) {
      _lastView = v;
      if (!_autoVisible && mounted) setState(() => _autoVisible = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cal?.removeListener(_onCalendarChange);
    _google?.removeListener(_sharedAdded);
    super.dispose();
  }

  GoogleCalendarService? _google;

  void _sharedAdded() {
    if (!mounted) return;
    final s = CalioScope.of(context);
    if (!s.google.syncing) SharedAddedBanner.check(context, s);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // רענון יומני המכשיר בחזרה לאפליקציה (סעיף 5.2).
    if (state == AppLifecycleState.resumed) {
      final s = CalioScope.of(context);
      s.device.scheduleSync();
      if (s.google.connected) s.google.sync();
      // משימות שלא בוצעו עוברות להיום (אם הופעל), אחרי הסנכרון
      s.tasks.sync().then((_) {
        if (s.settings.rollOverTasks) s.tasks.rollOver();
      });
      // זמני שבת לפי המיקום: עדכון כשחוזרים לאפליקציה
      refreshAutoLocation(s.settings);
      // גיבוי שבועי (אם הופעל) - פעם בשבוע לכל היותר
      AutoBackup.run(s);
      // "הגיע הזמן לצאת" לפי המפה: זמני הנסיעה של היום ומחר מתעדכנים
      TravelRefresh.run(s);
    }
  }

  void selectTab(int i) {
    setState(() {
      tab = i;
      _autoVisible = true;
    });
  }

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis == Axis.vertical) {
      if (n.direction == ScrollDirection.reverse && _fabVisible) {
        setState(() => _fabVisible = false);
      } else if (n.direction != ScrollDirection.reverse && !_fabVisible) {
        // חוזר גם כשהגלילה נעצרת - הכפתור לא נעלם לתמיד
        setState(() => _fabVisible = true);
      }
    }
    final mode = CalioScope.of(context).settings.navBarMode;
    if (mode != NavBarMode.autoHide || n.metrics.axis != Axis.vertical)
      return false;
    if (n.direction == ScrollDirection.reverse &&
        _autoVisible &&
        n.metrics.pixels > 24) {
      setState(() => _autoVisible = false);
    } else if (n.direction == ScrollDirection.forward && !_autoVisible) {
      setState(() => _autoVisible = true);
    }
    return false;
  }

  /// לחיצה ארוכה על סמל האפליקציה / Siri
  void _runAction(String action) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    final services = CalioScope.of(context);
    // Siri "תוסיף ל-Calio": המשפט נכנס כהוספה מהירה
    if (action.startsWith('quick:')) {
      selectTab(0);
      final text = action.substring(6);
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final e = await EventActions.quickCreate(
          context,
          text,
          services.calendar.today,
        );
        if (e != null) {
          services.calendar.jumpTo(
            e.allDay
                ? e.startDate!
                : CivilDate.fromDateTime(e.startUtc!.toLocal()),
          );
        }
      });
      return;
    }
    switch (action) {
      case 'new_event':
        selectTab(0);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                EventEditorPage(initialDate: services.calendar.today),
            fullscreenDialog: true,
          ),
        );
      case 'new_task':
        selectTab(1);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _tasksKey.currentState?.focusQuickAdd(),
        );
      case 'today':
        selectTab(0);
        services.calendar.goToday();
      case 'search':
        selectTab(0);
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const SearchPage()));
    }
  }

  final _fabKey = GlobalKey();

  Future<void> _onPlus() async {
    final services = CalioScope.of(context);
    if (tab == 1) {
      _tasksKey.currentState?.focusQuickAdd();
      return;
    }
    // ביומן: ה-+ נפתח לקשת - אירוע או משימה
    final box = _fabKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final choice = await showAddArc(context, rect);
      if (!mounted || choice == null) return;
      if (choice == AddChoice.task) {
        await showNewTaskSheet(context, services.calendar.selected);
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EventEditorPage(initialDate: services.calendar.selected),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([services.settings, services.calendar]),
      builder: (context, _) {
        final mode = services.settings.navBarMode;
        final compact = mode == NavBarMode.compact;
        final showBar = switch (mode) {
          NavBarMode.fixed || NavBarMode.compact => true,
          NavBarMode.hidden => false,
          NavBarMode.autoHide => true,
        };
        Widget? bottomBar;
        if (showBar) {
          final nav = FloatingCapsuleNav(
            key: const ValueKey('floating-nav'),
            destinations: tabDestinations,
            selectedIndex: tab,
            onSelected: selectTab,
            compact: compact,
          );
          bottomBar = SafeArea(
            top: false,
            child: mode == NavBarMode.autoHide
                ? AnimatedSlide(
                    offset: _autoVisible ? Offset.zero : const Offset(0, 1.6),
                    duration: motion(
                      context,
                      const Duration(milliseconds: 220),
                    ),
                    curve: Curves.easeOutCubic,
                    child: ExcludeSemantics(
                      excluding: !_autoVisible,
                      child: nav,
                    ),
                  )
                : nav,
          );
        }

        final pages = [
          const CalendarPage(),
          TasksPage(key: _tasksKey),
          const SettingsPage(),
        ];

        return Scaffold(
          key: _scaffoldKey,
          extendBody: true,
          drawer: SideMenu(currentTab: tab, onSelectTab: selectTab),
          body: NotificationListener<UserScrollNotification>(
            onNotification: _onScroll,
            child: IndexedStack(index: tab, children: pages),
          ),
          floatingActionButton: tab == 2
              ? null
              : AnimatedScale(
                  key: _fabKey,
                  scale: _fabVisible ? 1 : 0,
                  duration: motion(context, const Duration(milliseconds: 180)),
                  // זכוכית עדינה (כמו ב-One UI): 80% אטום, טשטוש ובוהק דק למעלה
                  child: Builder(
                    builder: (context) {
                      final glass = glassOn(context);
                      final accent = Theme.of(context).colorScheme.primary;
                      final fab = FloatingActionButton(
                        key: const ValueKey('fab-plus'),
                        tooltip: tab == 1 ? 'משימה חדשה' : 'הוספה',
                        onPressed: _onPlus,
                        elevation: glass ? 0 : null,
                        backgroundColor:
                            glass ? accent.withValues(alpha: 0.8) : null,
                        shape: glass
                            ? CircleBorder(
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              )
                            : null,
                        child: const Icon(LucideIcons.plus, size: 28),
                      );
                      if (!glass) return fab;
                      return ClipOval(
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: fab,
                        ),
                      );
                    },
                  ),
                ),
          // ב-RTL "end" הוא צד שמאל: הפלוס צף משמאל ואינו תופס שורה.
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          bottomNavigationBar: bottomBar,
        );
      },
    );
  }
}

/// פתיחת התפריט הצדדי מכל מסך.
void openSideMenu(BuildContext context) => Scaffold.of(context).openDrawer();
