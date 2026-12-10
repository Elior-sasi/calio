import 'pinned_countdown.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../widgets/glass.dart';

import '../../app/app.dart';
import '../../app/format.dart';
import '../../app/services.dart';
import '../../app/settings.dart';
import '../../domain/hebrew_date.dart';
import '../../widgets/page_header.dart';
import '../search/search_page.dart';
import '../shell/home_shell.dart';
import 'day_items.dart';
import 'event_editor.dart';
import 'stickers.dart';
import 'month_grid.dart';
import 'timeline_view.dart';

class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        services.calendar,
        services.repo,
        services.settings,
        services.privacy,
        services.weather,
      ]),
      builder: (context, _) {
        final cal = services.calendar;
        final sel = cal.selected;
        final showHeb = services.settings.showHebrewDate;
        // התצוגה נבנית מחדש (לא const) כדי שתתעדכן עם שינויי נתונים ובחירה.
        final back = cal.backTarget;
        return PopScope(
          // כפתור/מחוות "חזרה" של המערכת חוזרים לתצוגה הקודמת
          canPop: !cal.canGoBack,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) cal.goBack();
          },
          child: Column(
            children: [
              PageHeader(
                leading: back == null
                    ? null
                    : IconButton(
                        key: const ValueKey('view-back'),
                        tooltip: 'חזרה ל${back.label}',
                        icon: const Icon(LucideIcons.arrowRight),
                        onPressed: cal.goBack,
                      ),
                title: Semantics(
                  button: true,
                  label: 'בחירת חודש ושנה, ${monthYearHe(sel.year, sel.month)}',
                  excludeSemantics: true,
                  child: InkWell(
                    key: const ValueKey('month-title'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _pickMonth(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 2,
                        horizontal: 4,
                      ),
                      // שתי שורות: החודש הלועזי גדול, ומתחתיו החודשים העבריים.
                      // בלי הקטנה - הכל נכנס בגודל מלא. הגדלת הטקסט בכותרת
                      // מוגבלת (עד פי 1.2) - שאר האפליקציה גדלה כרגיל.
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // השנה רק כשהיא לא השנה הנוכחית (תווית הנגישות תמיד כוללת אותה)
                            Text(
                              sel.year == cal.today.year
                                  ? gregorianMonthsHe[sel.month - 1]
                                  : monthYearHe(sel.year, sel.month),
                              maxLines: 1,
                              softWrap: true,
                              overflow: TextOverflow.clip,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontSize: 22,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                  ),
                            ),
                            if (showHeb)
                              // מעבר שנה ("אלול תשפ״ו-תשרי תשפ״ז"): מוקטן מעט כדי שלא ייחתך
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  hebrewMonthRange(
                                    sel.year,
                                    sel.month,
                                    currentHebrewYear: HebrewDate.fromCivil(
                                      cal.today,
                                    ).year,
                                  ),
                                  maxLines: 1,
                                  softWrap: true,
                                  overflow: TextOverflow.clip,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        height: 1.15,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                actions: [
                  IconButton(
                    constraints: headerButtonSize,
                    padding: EdgeInsets.zero,
                    tooltip: 'חיפוש',
                    icon: const Icon(LucideIcons.search),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SearchPage(),
                      ),
                    ),
                  ),
                  IconButton(
                    constraints: headerButtonSize,
                    padding: EdgeInsets.zero,
                    key: const ValueKey('today-button'),
                    tooltip: 'היום',
                    onPressed: cal.goToday,
                    icon: _TodayIcon(day: cal.today.day),
                  ),
                ],
              ),
              // ספירה לאחור לאירוע מוצמד ("עוד 12 ימים")
              const PinnedCountdownBanner(),
              Expanded(
                child: _viewFor(cal.view, services.settings.monthWeekMode),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _viewFor(CalendarViewKind v, bool weekMode) => switch (v) {
        // חודש מכווץ לשבוע אחד (גרירת הידית למעלה) - גרירה למטה מחזירה את החודש
        CalendarViewKind.month => weekMode
            ? MonthView(
                key: const ValueKey('view-month-week'),
                weeks: 1,
                collapsible: true,
              )
            : MonthView(key: const ValueKey('view-month')),
        CalendarViewKind.twoWeeks => MonthView(
            key: const ValueKey('view-2w'),
            weeks: 2,
          ),
        CalendarViewKind.week => TimelineView(
            key: const ValueKey('view-week'),
            days: 7,
          ),
        CalendarViewKind.threeDays => TimelineView(
            key: const ValueKey('view-3d'),
            days: 3,
          ),
        CalendarViewKind.day => TimelineView(
            key: const ValueKey('view-day'),
            days: 1,
          ),
        CalendarViewKind.agenda =>
          AgendaView(key: const ValueKey('view-agenda')),
        CalendarViewKind.quarter => QuarterView(
            key: const ValueKey('view-quarter'),
          ),
        CalendarViewKind.year => YearView(key: const ValueKey('view-year')),
      };

  Future<void> _pickMonth(BuildContext context) async {
    final cal = CalioScope.of(context).calendar;
    final picked = await showDialog<CivilDate>(
      context: context,
      builder: (_) => MonthYearPicker(initial: cal.selected),
    );
    if (picked != null) cal.jumpTo(picked);
  }
}

class _TodayIcon extends StatelessWidget {
  final int day;
  const _TodayIcon({required this.day});
  @override
  Widget build(BuildContext context) {
    final c = IconTheme.of(context).color;
    return Stack(
      alignment: Alignment.center,
      children: [
        const Icon(LucideIcons.calendar),
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '$day',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
        ),
      ],
    );
  }
}

/// לחיצה ארוכה על יום: אירוע חדש, או מדבקה ליום (כמו בסמסונג).
Future<void> showDayActions(BuildContext context, CivilDate d) async {
  final repo = CalioScope.of(context).repo;
  final choice = await showGlassSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        // רשימה ארוכה (או טקסט מוגדל) - נגללת במקום להיחתך
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                dayLongHe(d),
                style: Theme.of(c).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              key: const ValueKey('day-new-event'),
              leading: const Icon(LucideIcons.calendarPlus),
              title: const Text('אירוע חדש'),
              onTap: () => Navigator.pop(c, 'event'),
            ),
            ListTile(
              key: const ValueKey('day-sticker'),
              leading: const Icon(LucideIcons.smile),
              title: const Text('מדבקות ליום'),
              trailing: dayStickerOf(repo, d) == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final e in splitStickers(dayStickerOf(repo, d)))
                          StickerImage(e, size: 28),
                      ],
                    ),
              onTap: () => Navigator.pop(c, 'sticker'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('ביטול'),
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted) return;
  if (choice == 'event') openNewEvent(context, d);
  if (choice == 'sticker') await pickDaySticker(context, d);
}

Future<void> pickDaySticker(BuildContext context, CivilDate d) async {
  final repo = CalioScope.of(context).repo;
  // עד שתי מדבקות ליום (כמו בסמסונג)
  var chosen = splitStickers(dayStickerOf(repo, d));
  final picked = await showModalBottomSheet<List<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'מדבקות ליום ${d.day}.${d.month}',
                style: Theme.of(c).textTheme.titleLarge,
              ),
              const SizedBox(height: 2),
              Text('אפשר עד שתיים', style: Theme.of(c).textTheme.bodySmall),
              const SizedBox(height: 10),
              StickerPicker(
                selected: chosen,
                onTap: (e) => set(() {
                  if (chosen.contains(e)) {
                    chosen = [
                      for (final x in chosen)
                        if (x != e) x,
                    ];
                  } else {
                    chosen = [...chosen, e];
                    if (chosen.length > 2) chosen = chosen.sublist(1);
                  }
                }),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(c, chosen),
                      child: const Text('שמירה'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(c, const <String>[]),
                    child: const Text('ללא מדבקה'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (picked == null) return;
  final before = dayStickerOf(repo, d) ?? '';
  repo.setSettingAndNotify('daysticker:${d.iso}', picked.join(' '));
  // הסרה: אפשר לבטל (כמו במחיקת אירוע)
  if (picked.isEmpty && before.isNotEmpty && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        content: const Text('המדבקה הוסרה'),
        action: SnackBarAction(
          label: 'ביטול',
          onPressed: () =>
              repo.setSettingAndNotify('daysticker:${d.iso}', before),
        ),
      ),
    );
  }
}

Future<void> openNewEvent(BuildContext context, CivilDate d) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EventEditorPage(initialDate: d),
        fullscreenDialog: true,
      ),
    );

/// תצוגת חודש (או שבועיים): גריד + סדר יום של היום הנבחר מתחת, בלי לצאת מהחודש.
class MonthView extends StatefulWidget {
  final int? weeks; // null = חודש מלא

  /// חודש שכווץ לשבוע אחד: הידית נשארת, וגרירה למטה מחזירה את החודש
  final bool collapsible;
  const MonthView({super.key, this.weeks, this.collapsible = false});
  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<MonthView>
    with SingleTickerProviderStateMixin {
  static const _base = 6000;
  late PageController _pages;
  late CivilDate _anchor; // החודש/שבוע של עמוד הבסיס
  int _lastJump = -1;

  @override
  void initState() {
    super.initState();
    _pages = PageController(initialPage: _base);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cal = CalioScope.of(context).calendar;
    if (_lastJump == -1) {
      _anchor = _periodStart(cal.selected);
      _lastJump = cal.jumpSerial;
    }
  }

  CivilDate _periodStart(CivilDate d) =>
      widget.weeks == null ? CivilDate(d.year, d.month, 1) : weekStart(d);

  CivilDate _pageStart(int page) {
    final off = page - _base;
    if (widget.weeks == null) {
      final m = _anchor.month - 1 + off;
      final y = _anchor.year + (m >= 0 ? m ~/ 12 : -((-m + 11) ~/ 12));
      final mm = ((m % 12) + 12) % 12 + 1;
      return CivilDate(y, mm, 1);
    }
    return _anchor.addDays(off * 7 * widget.weeks!);
  }

  int _pageOf(CivilDate d) {
    if (widget.weeks == null) {
      return _base + (d.year - _anchor.year) * 12 + (d.month - _anchor.month);
    }
    return _base +
        ((weekStart(d).fixed - _anchor.fixed) / (7 * widget.weeks!)).floor();
  }

  Timer? _popupTimer;

  @override
  void dispose() {
    _popupTimer?.cancel();
    _snapAnim.dispose();
    _pages.dispose();
    super.dispose();
  }

  // צביטה בשתי אצבעות - Listener שלא מתחרה בהחלקת הדפים
  final Map<int, Offset> _pointers = {};
  double? _pinchStart;
  double _zoomStart = 1.0;

  /// גובה החודש בזמן גרירה/צביטה: מתעדכן בכל תזוזה (משיכה חלקה) ונשמר
  /// בהגדרות רק בסוף - בלי שמירה ורענון של כל האפליקציה בכל פיקסל.
  double? _liveZoom;
  double? _frozenRowH, _lastRowH;

  double? _fullZoom;

  void _commitZoom() {
    final z = _liveZoom;
    if (z == null) return;
    CalioScope.of(context).settings.update((s) => s.monthZoom = z);
    setState(() => _liveZoom = null);
  }

  late final AnimationController _snapAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  /// בעזיבת הידית: נצמד לאחד משלושה מצבים (כמו בסמסונג) - חודש מלא,
  /// חודש ורשימה, או שבוע אחד ורשימה.
  void _snap(double fullZoom) {
    final services = CalioScope.of(context);
    final st = services.settings;
    final z = _liveZoom ?? st.monthZoom;
    if (widget.collapsible) {
      // שבוע אחד: גרירה למטה (מעבר לסף קטן) מחזירה את החודש
      setState(() => _liveZoom = null);
      if (z > 1.12) {
        st.update((s) {
          s.monthWeekMode = false;
          s.monthZoom = 1.0;
        });
      }
      return;
    }
    if (z < 0.8) {
      setState(() => _liveZoom = null);
      st.update((s) {
        s.monthWeekMode = true;
        s.monthZoom = 1.0;
      });
      return;
    }
    final target = z > (1 + fullZoom) / 2 ? fullZoom : 1.0;
    if (reduceMotionOf(context)) {
      _liveZoom = target;
      _commitZoom();
      return;
    }
    final tween = Tween(
      begin: z,
      end: target,
    ).chain(CurveTween(curve: Curves.easeOutCubic));
    void tick() => setState(() => _liveZoom = tween.evaluate(_snapAnim));
    _snapAnim
      ..removeListener(tick)
      ..addListener(tick)
      ..forward(from: 0).whenComplete(() {
        _snapAnim.removeListener(tick);
        _liveZoom = target;
        if (mounted) _commitZoom();
      });
  }

  /// שם המצב (לקורא המסך)
  String _stateLabel(double z, double fullZoom) => widget.collapsible
      ? 'שבוע אחד'
      : z >= fullZoom - 0.05
          ? 'חודש מלא'
          : 'חודש ורשימה';

  /// VoiceOver: מעבר בין המצבים בהחלקה למעלה / למטה
  void _step(int dir, double fullZoom) {
    final st = CalioScope.of(context).settings;
    if (widget.collapsible) {
      if (dir > 0) {
        st.update((s) {
          s.monthWeekMode = false;
          s.monthZoom = 1.0;
        });
      }
      return;
    }
    // חודש מלא שמור = כל זום מעל "חודש ורשימה" (כמו בתצוגה)
    final full = st.monthZoom > 1.05;
    if (dir > 0 && !full) st.update((s) => s.monthZoom = fullZoom);
    if (dir < 0 && full) st.update((s) => s.monthZoom = 1.0);
    if (dir < 0 && !full) {
      st.update((s) {
        s.monthWeekMode = true;
        s.monthZoom = 1.0;
      });
    }
  }

  void _endPointer(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2 && _pinchStart != null) {
      _pinchStart = null;
      // צביטה נצמדת לשלושת המצבים כמו הידית - אחרת נשמר זום "באמצע"
      // שנראה כמו חודש מלא אבל לא נחשב כזה (ואז אין חלון צף)
      if (_fullZoom case final f?) {
        _snap(f);
      } else {
        _commitZoom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cal = services.calendar;
    if (cal.jumpSerial != _lastJump) {
      _lastJump = cal.jumpSerial;
      final target = _pageOf(cal.selected);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_pages.hasClients) return;
        if (reduceMotionOf(context)) {
          _pages.jumpToPage(target);
        } else {
          _pages.animateToPage(
            target,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }

    return LayoutBuilder(
      builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final minRow = math.min(scaler.scale(12), 12 * 1.15) * 1.3 +
            scaler.scale(10) * 1.25 * 2 +
            18;
        final weeksShown =
            widget.weeks ?? weeksInMonth(cal.selected.year, cal.selected.month);
        // צביטה מגדילה את גובה השבועות (כמו בסמסונג); הלוח נגלל עם סדר היום
        final rawZoom = widget.collapsible
            ? 1.0
            : (_liveZoom ?? services.settings.monthZoom);
        final fraction = widget.weeks == null
            ? 0.70
            : widget.weeks == 1
                ? 0.17
                : 0.34;
        // חודש מלא: הגריד תופס את כל הגובה (מעל הידית)
        // חודש מלא נגמר מעל הפס הלבן של האייפון (אזור המחווה של המערכת) -
        // גרירה מהשורה האחרונה מעבירה חודש ולא מחליפה אפליקציה. כמו בסמסונג,
        // שמורידה את גובה פס הניווט מהחודש המלא.
        final bottomGesture = MediaQuery.viewPaddingOf(context).bottom;
        final fullZoom = (c.maxHeight - zoomHandleHeight - bottomGesture) /
            (c.maxHeight * 0.70);
        _fullZoom = fullZoom;
        // הגובה של "חודש מלא" תלוי במסך ובפריסה (הוא השתנה כשהוסר פס ההוספה
        // המהירה) - לכן חודש מלא שנשמר מזוהה לפי המצב ולא לפי מספר מדויק:
        // כל זום שמור מעל "חודש ורשימה" (1.0) הוא חודש מלא, וממלא את המסך כולו.
        // רק בזמן גרירה / צביטה הגובה הוא בדיוק לפי האצבע.
        final savedFull = _liveZoom == null && rawZoom > 1.05;
        // מעבר לחודש מלא אין מה להגדיל - החודש ממלא את המסך
        final zoom = savedFull ? fullZoom : math.min(rawZoom, fullZoom);
        // חודש מלא = אין רשימה מתחת, והקשה על יום פותחת את החלון הצף
        final isFull =
            !widget.collapsible && (savedFull || zoom >= fullZoom - 0.05);
        final gridH = (c.maxHeight * fraction * zoom).clamp(
          minRow * weeksShown * 0.6,
          2400.0,
        );
        final rowH = (gridH - weekdayHeaderHeight(context)) / weeksShown;
        final expand = rowH >= minRow;
        // גרירה/צביטה: התוכן קפוא לפי גובה השורה שלפני הגרירה
        if (_liveZoom == null) {
          _frozenRowH = null;
          _lastRowH = expand ? rowH : null;
        } else {
          _frozenRowH ??= _lastRowH;
        }
        final gridHeight =
            expand ? gridH : minRow * weeksShown + weekdayHeaderHeight(context);

        final grid = Listener(
          onPointerDown: (e) => _pointers[e.pointer] = e.position,
          onPointerMove: (e) {
            if (!_pointers.containsKey(e.pointer)) return;
            _pointers[e.pointer] = e.position;
            if (_pointers.length != 2) return;
            final pts = _pointers.values.toList();
            final dist = (pts[0] - pts[1]).distance;
            if (_pinchStart == null) {
              _pinchStart = dist;
              final saved = services.settings.monthZoom;
              _zoomStart = _liveZoom ??
                  (saved > 1.05
                      ? (_fullZoom ?? 2.2)
                      : math.min(saved, _fullZoom ?? 2.2));
              return;
            }
            final z = (_zoomStart * dist / _pinchStart!).clamp(0.6, 2.2);
            setState(() => _liveZoom = z);
          },
          onPointerUp: _endPointer,
          onPointerCancel: _endPointer,
          child: SizedBox(
            height: gridHeight,
            child: PageView.builder(
              key: const ValueKey('month-pager'),
              controller: _pages,
              // לבחירה בהגדרות: מעבר בין חודשים בגלילה למעלה/למטה (כמו באייפון)
              scrollDirection:
                  services.settings.verticalMonthScroll && widget.weeks == null
                      ? Axis.vertical
                      : Axis.horizontal,
              onPageChanged: (p) {
                final start = _pageStart(p);
                final sel = cal.selected;
                final inRange = widget.weeks == null
                    ? (sel.year == start.year && sel.month == start.month)
                    : (!sel.isBefore(start) &&
                        sel.isBefore(start.addDays(7 * widget.weeks!)));
                if (inRange) return;
                // חודש שבו נמצא היום -> היום נבחר; אחרת היום הראשון בטווח
                final today = cal.today;
                final hasToday = widget.weeks == null
                    ? (today.year == start.year && today.month == start.month)
                    : (!today.isBefore(start) &&
                        today.isBefore(start.addDays(7 * widget.weeks!)));
                cal.select(hasToday ? today : start);
              },
              itemBuilder: (context, p) {
                final start = _pageStart(p);
                final first = widget.weeks == null ? weekStart(start) : start;
                final weeks =
                    widget.weeks ?? weeksInMonth(start.year, start.month);
                return WeeksGrid(
                  firstDay: first,
                  weeks: weeks,
                  monthOfInterest: widget.weeks == null ? start.month : null,
                  rowHeight: expand ? null : minRow,
                  frozenRowHeight: expand ? _frozenRowH : null,
                  onTapDay: (d) {
                    cal.select(d);
                    if (services.settings.tapOpensDay) {
                      cal.setView(CalendarViewKind.day);
                    } else if (widget.weeks == null &&
                        !widget.collapsible &&
                        isFull) {
                      // חודש מלא (אין רשימה מתחת): האירועים בחלון צף.
                      // בחודש ורשימה / שבוע ורשימה - הרשימה מתעדכנת, בלי חלון.
                      // החלון נפתח אחרי רגע קצר: הקשה שנייה (כפולה) מבטלת אותו
                      // ופותחת את ציר השעות
                      _popupTimer?.cancel();
                      _popupTimer = Timer(
                        const Duration(milliseconds: 360),
                        () {
                          if (mounted) showDayPopup(context, d);
                        },
                      );
                    }
                  },
                  onDoubleTapDay: (d) {
                    _popupTimer?.cancel();
                    cal.select(d);
                    cal.setView(CalendarViewKind.day);
                  },
                  onLongPressDay: (d) {
                    cal.select(d);
                    showDayActions(context, d);
                  },
                );
              },
            ),
          ),
        );

        final scroll = CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: grid),
            // ידית בין החודש לרשימה (כמו בסמסונג): גרירה למטה מגדילה את החודש,
            // למעלה מקטינה ומשאירה יותר מקום לאירועי היום
            if (widget.weeks == null || widget.collapsible)
              SliverToBoxAdapter(
                child: _MonthResizeHandle(
                  zoom: _liveZoom ?? zoom,
                  pixelsPerZoom: c.maxHeight * 0.70,
                  stateLabel: _stateLabel(zoom, fullZoom),
                  // המצב שאליו תוביל החלקה למעלה / למטה (נדרש ל-VoiceOver)
                  increasedLabel:
                      widget.collapsible ? 'חודש ורשימה' : 'חודש מלא',
                  decreasedLabel: widget.collapsible ||
                          _stateLabel(zoom, fullZoom) != 'חודש מלא'
                      ? 'שבוע אחד'
                      : 'חודש ורשימה',
                  onChanged: (z) => setState(() => _liveZoom = z),
                  onEnd: () => _snap(fullZoom),
                  onStep: (dir) => _step(dir, fullZoom),
                  // בחודש מלא שורת התאריך שייכת לרשימה (מתחת לקצה המסך) - אחרת
                  // היא בולטת חתוכה בתחתית החודש המלא
                  below: isFull ? null : dayDateHeader(context, cal.selected),
                ),
              )
            else
              const SliverToBoxAdapter(child: Divider(height: 1)),
            // חודש מלא = אין רשימה: רק אזור המחווה של המערכת מתחת לידית, כך
            // ששורת התאריך לא מציצה חתוכה בתחתית (והמסך לא נגלל)
            SliverToBoxAdapter(
              child: isFull && widget.weeks == null && !widget.collapsible
                  ? SizedBox(height: bottomGesture)
                  : DayItemsList(
                      date: cal.selected,
                      items: itemsForDay(services, cal.selected),
                      showDateHeader:
                          !(widget.weeks == null || widget.collapsible),
                      addButtonWhenEmpty: false,
                    ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: isFull && widget.weeks == null && !widget.collapsible
                    ? 0
                    : contentBottomPadding(context),
              ),
            ),
          ],
        );
        return scroll;
      },
    );
  }
}

/// יום / 3 ימים / שבוע: עמודות ימים עם רשימת פריטים לפי שעה.
class DaysColumnsView extends StatelessWidget {
  final int days;
  const DaysColumnsView({super.key, required this.days});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cal = services.calendar;
    final start = days == 7 ? weekStart(cal.selected) : cal.selected;
    final scheme = Theme.of(context).colorScheme;

    Widget nav() => Row(
          children: [
            IconButton(
              tooltip: days == 1 ? 'היום הקודם' : 'התקופה הקודמת',
              icon: const Icon(LucideIcons.chevronRight),
              onPressed: () => cal.jumpTo(cal.selected.addDays(-days)),
            ),
            Expanded(
              child: Text(
                days == 1
                    ? dayLongHe(start)
                    : '${dayShortHe(start)} - ${dayShortHe(start.addDays(days - 1))}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: days == 1 ? 'היום הבא' : 'התקופה הבאה',
              icon: const Icon(LucideIcons.chevronLeft),
              onPressed: () => cal.jumpTo(cal.selected.addDays(days)),
            ),
          ],
        );

    if (days <= 3) {
      return GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 200) return;
          // RTL: החלקה ימינה = קדימה בזמן
          cal.jumpTo(cal.selected.addDays(v > 0 ? days : -days));
        },
        child: ListView(
          padding: EdgeInsets.only(bottom: contentBottomPadding(context)),
          children: [
            nav(),
            for (var i = 0; i < days; i++)
              DayItemsList(
                date: start.addDays(i),
                items: itemsForDay(services, start.addDays(i)),
              ),
          ],
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.only(bottom: contentBottomPadding(context)),
      children: [
        nav(),
        for (var i = 0; i < 7; i++) ...[
          DayItemsList(
            date: start.addDays(i),
            items: itemsForDay(services, start.addDays(i)),
          ),
          Divider(height: 1, color: scheme.outline.withValues(alpha: 0.2)),
        ],
      ],
    );
  }
}

/// סדר יום: 60 ימים קדימה מהיום הנבחר, רק ימים עם פריטים.
class AgendaView extends StatelessWidget {
  const AgendaView({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final sel = services.calendar.selected;
    final today = services.calendar.today;
    // הסתרת ימים שעברו (הגדרה): סדר היום מתחיל מהיום
    final start =
        services.settings.hidePastEvents && sel.isBefore(today) ? today : sel;
    const span = 60;
    final events = services.repo.eventsInRange(start, start.addDays(span));
    final days = <(CivilDate, List<DayItem>)>[];
    for (var i = 0; i < span; i++) {
      final d = start.addDays(i);
      final items = itemsForDay(services, d, preloaded: events);
      if (items.isNotEmpty || i == 0) days.add((d, items));
    }
    // אין כלום בחודשיים הקרובים: כפתור לחיפוש בטווח רחב יותר (כמו בסמסונג)
    final empty = days.every((d) => d.$2.isEmpty);
    return ListView.builder(
      padding: EdgeInsets.only(bottom: contentBottomPadding(context)),
      itemCount: days.length + (empty ? 1 : 0),
      itemBuilder: (context, i) => i < days.length
          ? DayItemsList(date: days[i].$1, items: days[i].$2)
          : Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Column(
                children: [
                  const Text(
                    'אין אירועים בחודשיים הקרובים',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('agenda-wider-search'),
                    icon: const Icon(LucideIcons.search),
                    label: const Text('חיפוש בטווח רחב יותר'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SearchPage(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// תצוגת שנה: 12 חודשים מוקטנים. לחיצה על חודש פותחת אותו.
class YearView extends StatelessWidget {
  const YearView({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cal = services.calendar;
    final y = cal.selected.year;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.only(bottom: contentBottomPadding(context)),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'השנה הקודמת',
              icon: const Icon(LucideIcons.chevronRight),
              onPressed: () =>
                  cal.jumpTo(CivilDate(y - 1, cal.selected.month, 1)),
            ),
            Expanded(
              child: Text(
                '$y · ${gematriaYear(HebrewDate.fromCivil(CivilDate(y, 1, 1)).year)}-${gematriaYear(HebrewDate.fromCivil(CivilDate(y, 12, 31)).year)}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'השנה הבאה',
              icon: const Icon(LucideIcons.chevronLeft),
              onPressed: () =>
                  cal.jumpTo(CivilDate(y + 1, cal.selected.month, 1)),
            ),
          ],
        ),
        Wrap(
          children: [
            for (var m = 1; m <= 12; m++)
              FractionallySizedBox(
                widthFactor:
                    MediaQuery.sizeOf(context).width > 600 ? 1 / 4 : 1 / 2,
                child: Semantics(
                  button: true,
                  label: monthYearHe(y, m),
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () {
                      cal.jumpTo(CivilDate(y, m, 1));
                      cal.setView(CalendarViewKind.month);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: _MiniMonth(
                        year: y,
                        month: m,
                        today: cal.today,
                        accent: scheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// רבעון: שלושה חודשים זה לצד זה, נקודה צבעונית ביום עם אירועים,
/// והקשה על יום מציגה את סדר היום שלו מתחת.
class QuarterView extends StatelessWidget {
  const QuarterView({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cal = services.calendar;
    final sel = cal.selected;
    final scheme = Theme.of(context).colorScheme;
    // הרבעון מתחיל בחודש הנבחר
    final first = CivilDate(sel.year, sel.month, 1);
    CivilDate monthAt(int k) {
      final m0 = first.month - 1 + k;
      return CivilDate(first.year + m0 ~/ 12, m0 % 12 + 1, 1);
    }

    final end = monthAt(3);
    final events = services.repo.eventsInRange(first, end);
    // צבע ראשון לכל יום (לנקודה), ומספר הפריטים (לקורא המסך)
    final dots = <CivilDate, int>{};
    final counts = <CivilDate, int>{};
    for (var d = first; d.isBefore(end); d = d.addDays(1)) {
      final items = itemsForDay(
        services,
        d,
        preloaded: events,
        includeTasks: false,
      );
      final evs = items.whereType<EventItem>().toList();
      if (evs.isNotEmpty) {
        dots[d] = evs.first.color;
        counts[d] = evs.length;
      }
    }
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return ListView(
      padding: EdgeInsets.only(bottom: contentBottomPadding(context)),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'שלושת החודשים הקודמים',
              icon: const Icon(LucideIcons.chevronRight),
              onPressed: () =>
                  cal.jumpTo(CivilDate(monthAt(-3).year, monthAt(-3).month, 1)),
            ),
            Expanded(
              child: Text(
                '${gregorianMonthsHe[first.month - 1]} - ${gregorianMonthsHe[monthAt(2).month - 1]} ${monthAt(2).year}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'שלושת החודשים הבאים',
              icon: const Icon(LucideIcons.chevronLeft),
              onPressed: () => cal.jumpTo(CivilDate(end.year, end.month, 1)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Flex(
            // מסך צר מאוד: החודשים אחד מתחת לשני
            direction: narrow ? Axis.vertical : Axis.horizontal,
            mainAxisSize: narrow ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var k = 0; k < 3; k++)
                Flexible(
                  fit: narrow ? FlexFit.loose : FlexFit.tight,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: _MiniMonth(
                      year: monthAt(k).year,
                      month: monthAt(k).month,
                      today: cal.today,
                      accent: scheme.primary,
                      selected: sel,
                      dots: dots,
                      counts: counts,
                      onDay: cal.select,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(),
        DayItemsList(
          date: sel,
          items: itemsForDay(services, sel),
          addButtonWhenEmpty: false,
        ),
      ],
    );
  }
}

class _MiniMonth extends StatelessWidget {
  final int year, month;
  final CivilDate today;
  final Color accent;

  /// רבעון: יום נבחר, נקודות צבע, מספר אירועים, והקשה על יום
  final CivilDate? selected;
  final Map<CivilDate, int> dots;
  final Map<CivilDate, int> counts;
  final ValueChanged<CivilDate>? onDay;
  const _MiniMonth({
    required this.year,
    required this.month,
    required this.today,
    required this.accent,
    this.selected,
    this.dots = const {},
    this.counts = const {},
    this.onDay,
  });

  @override
  Widget build(BuildContext context) {
    final first = CivilDate(year, month, 1);
    final start = weekStart(first);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          gregorianMonthsHe[month - 1],
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        // שורת ימי השבוע (א׳-ש׳)
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    weekdayLettersHe[weekdayAt(i)].replaceAll('׳', ''),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(minScaleFactor: 1.0, maxScaleFactor: 1.2),
                    style: TextStyle(
                      fontSize: 9,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        // מספרי הימים מוגבלים בהגדלה (פי 1.2) - סקירה; לחיצה פותחת את החודש
        for (var w = 0; w < 6; w++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final d = start.addDays(w * 7 + i);
                      final inMonth = d.month == month;
                      final isToday = d == today;
                      final isSel = onDay != null && d == selected;
                      final cell = Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 1.5),
                        decoration: isToday
                            ? BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              )
                            : isSel
                                ? BoxDecoration(
                                    border:
                                        Border.all(color: accent, width: 1.5),
                                    shape: BoxShape.circle,
                                  )
                                : null,
                        child: Text(
                          inMonth ? '${d.day}' : '',
                          maxLines: 1,
                          softWrap: false,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(minScaleFactor: 1.0, maxScaleFactor: 1.2),
                          style: TextStyle(
                            fontSize: 10,
                            color:
                                isToday ? scheme.onPrimary : scheme.onSurface,
                          ),
                        ),
                      );
                      if (onDay == null || !inMonth) return cell;
                      final dot = dots[d];
                      final n = counts[d] ?? 0;
                      return Semantics(
                        button: true,
                        selected: isSel,
                        label:
                            '${d.day} ב${gregorianMonthsHe[month - 1]}${n == 0 ? '' : ', $n אירועים'}',
                        excludeSemantics: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => onDay!(d),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 30),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                cell,
                                Container(
                                  width: 4,
                                  height: 4,
                                  margin: const EdgeInsets.only(top: 1),
                                  decoration: BoxDecoration(
                                    color: dot == null
                                        ? Colors.transparent
                                        : Color(dot),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// בורר חודש ושנה מהיר.
class MonthYearPicker extends StatefulWidget {
  final CivilDate initial;
  const MonthYearPicker({super.key, required this.initial});
  @override
  State<MonthYearPicker> createState() => _MonthYearPickerState();
}

class _MonthYearPickerState extends State<MonthYearPicker> {
  late int year = widget.initial.year;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          IconButton(
            tooltip: 'השנה הקודמת',
            icon: const Icon(LucideIcons.chevronRight),
            onPressed: () => setState(() => year--),
          ),
          Expanded(child: Text('$year', textAlign: TextAlign.center)),
          IconButton(
            tooltip: 'השנה הבאה',
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => setState(() => year++),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (var m = 1; m <= 12; m++)
              ChoiceChip(
                label: Text(gregorianMonthsHe[m - 1]),
                selected:
                    year == widget.initial.year && m == widget.initial.month,
                selectedColor: scheme.primary.withValues(alpha: 0.14),
                onSelected: (_) =>
                    Navigator.of(context).pop(CivilDate(year, m, 1)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('ביטול'),
        ),
      ],
    );
  }
}

/// ידית גרירה בין תצוגת החודש לרשימת האירועים. נגישה גם ב-VoiceOver
/// (הגדלה / הקטנה בהחלקה למעלה ולמטה).
class _MonthResizeHandle extends StatefulWidget {
  final double zoom;
  final double pixelsPerZoom;
  final ValueChanged<double> onChanged;
  final VoidCallback onEnd;
  final String stateLabel;
  final String increasedLabel;
  final String decreasedLabel;
  final ValueChanged<int> onStep;

  /// שורת התאריך שמתחת לידית - גם היא נגררת: הפס דק (22), אבל האצבע
  /// תופסת גם את שורת התאריך (יחד יותר מ-44)
  final Widget? below;
  const _MonthResizeHandle({
    this.below,
    required this.zoom,
    required this.pixelsPerZoom,
    required this.onChanged,
    required this.onEnd,
    required this.stateLabel,
    required this.increasedLabel,
    required this.decreasedLabel,
    required this.onStep,
  });

  @override
  State<_MonthResizeHandle> createState() => _MonthResizeHandleState();
}

class _MonthResizeHandleState extends State<_MonthResizeHandle> {
  double? _start;
  double _dy = 0;

  void _set(double z) {
    final v = z.clamp(0.6, 2.2).toDouble();
    if (v != widget.zoom) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bar = Semantics(
      label: 'גובה החודש',
      value: widget.stateLabel,
      increasedValue: widget.increasedLabel,
      decreasedValue: widget.decreasedLabel,
      hint: 'החלקה למעלה או למטה: חודש מלא, חודש ורשימה, שבוע אחד',
      onIncrease: () => widget.onStep(1),
      onDecrease: () => widget.onStep(-1),
      child: SizedBox(
        height: zoomHandleHeight,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) {
        _start = widget.zoom;
        _dy = 0;
      },
      onVerticalDragUpdate: (d) {
        _dy += d.delta.dy;
        if (_start != null && widget.pixelsPerZoom > 0) {
          _set(_start! + _dy / widget.pixelsPerZoom);
        }
      },
      onVerticalDragEnd: (_) {
        _start = null;
        widget.onEnd();
      },
      onVerticalDragCancel: () {
        _start = null;
        widget.onEnd();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [bar, if (widget.below case final w?) w],
      ),
    );
  }
}

/// חלון צף עם אירועי היום (כמו בסמסונג): החלקה ימינה/שמאלה עוברת יום,
/// ובתחתית "אירוע חדש". חיצים גם לקורא המסך.
Future<void> showDayPopup(BuildContext context, CivilDate day) {
  const base = 1000;
  final pages = PageController(initialPage: base);
  return showDialog<void>(
    context: context,
    builder: (c) {
      final services = CalioScope.of(c);
      final scheme = Theme.of(c).colorScheme;
      final h = MediaQuery.sizeOf(c).height;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
          height: h * 0.6,
          child: PageView.builder(
            controller: pages,
            // RTL: החלקה שמאלה = היום הבא
            reverse: false,
            onPageChanged: (p) =>
                services.calendar.select(day.addDays(p - base)),
            itemBuilder: (c2, p) {
              final d = day.addDays(p - base);
              final heb = HebrewDate.fromCivil(d);
              void go(int dir) => pages.animateToPage(
                    p + dir,
                    duration: motion(c2, const Duration(milliseconds: 220)),
                    curve: Curves.easeOutCubic,
                  );
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'היום הקודם',
                          icon: const Icon(LucideIcons.chevronRight),
                          onPressed: () => go(-1),
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Column(
                              children: [
                                Text(
                                  dayLongHe(d),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                if (services.settings.showHebrewDate)
                                  Text(
                                    heb.format(withYear: false),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'היום הבא',
                          icon: const Icon(LucideIcons.chevronLeft),
                          onPressed: () => go(1),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 8),
                  Expanded(
                    // מתעדכן אחרי עריכה / מחיקה / גרירה מתוך החלון (לא נשאר ישן)
                    child: ListenableBuilder(
                      listenable: services.repo,
                      builder: (_, __) => ListView(
                        children: [
                          DayItemsList(
                            date: d,
                            items: itemsForDay(services, d),
                            showDateHeader: false,
                            timeBelow: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextButton.icon(
                      icon: const Icon(LucideIcons.plus),
                      label: const Text('אירוע חדש'),
                      onPressed: () {
                        Navigator.of(c).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => EventEditorPage(initialDate: d),
                            fullscreenDialog: true,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  ).whenComplete(pages.dispose);
}

/// גובה הידית בין החודש לרשימה (אזור המגע).
const double zoomHandleHeight = 22;
