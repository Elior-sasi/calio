import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../calendar/day_items.dart'
    show
        isBirthdayCalendar,
        dupKey,
        replacedBirthday,
        shortBirthdayTitle,
        HolidayItem,
        showDayItemSheet;
import '../../domain/holidays.dart' show Holiday;
import '../calendar/event_preview.dart';
import '../calendar/stickers.dart';

/// חיפוש בכל היומנים (כותרת, תיאור, מיקום), עם חיפושים אחרונים, הצעות
/// מוכנות וסינון לפי צבע / מדבקה (כמו בסמסונג).
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

/// הצעה מוכנה: רשימת תוצאות בלי טקסט חיפוש.
enum _Suggestion {
  next('הפגישה הבאה', LucideIcons.clock),
  holidays('החגים הקרובים', LucideIcons.star),
  birthdays('ימי הולדת קרובים', LucideIcons.cake),
  week('השבוע', LucideIcons.calendarDays);

  final String label;
  final IconData icon;
  const _Suggestion(this.label, this.icon);
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  String _q = '';
  _Suggestion? _suggestion;
  int? _color;
  String? _sticker;

  /// טווח: 0 = הכל, 1 = השבוע, 2 = החודש, 3 = השנה
  int _range = 0;
  String? _calId;
  late bool _futureOnly = CalioScope.of(context).settings.hidePastEvents;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _remember(String q) {
    final t = q.trim();
    if (t.length < 2) return;
    final s = CalioScope.of(context).settings;
    if (!s.showRecentSearches) return;
    s.update(
      (x) => x.recentSearches = [
        t,
        ...x.recentSearches.where((r) => r != t),
      ].take(8).toList(),
    );
  }

  void _setQuery(String v) => setState(() {
        _ctrl.text = v;
        _q = v;
        _suggestion = null;
        _color = null;
        _sticker = null;
        _range = 0;
        _calId = null;
      });

  List<CalEvent> _suggested(AppServices services) {
    final today = services.calendar.today;
    final now = DateTime.now();
    bool visible(CalEvent e) =>
        (services.repo.calendar(e.calendarId)?.visible ?? true) &&
        (!e.isPrivate || services.privacy.unlocked);
    switch (_suggestion!) {
      case _Suggestion.next:
        final next = services.repo
            .eventsInRange(today, today.addDays(60))
            .where(
              (e) =>
                  visible(e) &&
                  !e.allDay &&
                  !isBirthdayCalendar(services.repo.calendar(e.calendarId)) &&
                  e.endUtc!.toLocal().isAfter(now),
            )
            .take(1);
        return next.toList();
      case _Suggestion.birthdays:
        return services.repo
            .eventsInRange(today, today.addDays(366))
            .where(
              (e) =>
                  visible(e) &&
                  isBirthdayCalendar(services.repo.calendar(e.calendarId)) &&
                  !replacedBirthday(services, e),
            )
            .take(30)
            .toList();
      case _Suggestion.week:
        return services.repo
            .eventsInRange(today, today.addDays(7))
            .where(visible)
            .toList();
      case _Suggestion.holidays:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final today = services.calendar.today;
    final q = _q.trim();
    var results = _suggestion != null
        ? _suggested(services)
        : q.length < 2
            ? const <CalEvent>[]
            : services.repo
                .searchEvents(q)
                // אירוע פרטי לא נחשף בחיפוש כשהנעילה סגורה
                .where((e) => !e.isPrivate || services.privacy.unlocked)
                // כמו בלוח: ימי ההולדת של Calio (מאנשי הקשר) מחליפים את
                // יומן ימי ההולדת של האייפון - אחרת כל יום הולדת מופיע פעמיים
                .where((e) => !replacedBirthday(services, e))
                .toList();
    CivilDate dayOf(CalEvent e) =>
        e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
    // צבעים ומדבקות שמופיעים בתוצאות - לסינון
    int colorOf(CalEvent e) =>
        e.color ?? services.repo.calendar(e.calendarId)?.color ?? 0xFF419CF5;
    final colors = {for (final e in results) colorOf(e)}.toList();
    final stickers = {
      for (final e in results)
        if (e.sticker != null) e.sticker!,
    }.toList();
    final calIds = {for (final e in results) e.calendarId}.toList();
    // השבוע מתחיל ביום ראשון
    final weekStart = today.addDays(-(today.weekday % 7));
    bool inRange(CalEvent e) {
      final d = dayOf(e);
      return switch (_range) {
        1 => !d.isBefore(weekStart) && d.isBefore(weekStart.addDays(7)),
        2 => d.year == today.year && d.month == today.month,
        3 => d.year == today.year,
        _ => true,
      };
    }

    results = results
        .where(
          (e) =>
              inRange(e) &&
              (_calId == null || e.calendarId == _calId) &&
              (_color == null || colorOf(e) == _color) &&
              (_sticker == null || e.sticker == _sticker) &&
              (!_futureOnly || !dayOf(e).isBefore(today)),
        )
        .toList();
    // סדר: קודם הקרובים מהיום והלאה, ואחריהם מה שעבר (מהקרוב לרחוק).
    // אותו אירוע מכמה יומנים (למשל יום הולדת מאנשי הקשר ומהאייפון) - פעם אחת
    if (_suggestion == null) {
      final seen = <String>{};
      results = [
        for (final e in results)
          if (services.repo.calendar(e.calendarId)?.visible ?? true)
            if (seen.add(dupKey(e))) e,
      ];
      int rank(CalEvent e) => dayOf(e).fixed - today.fixed;
      results.sort((a, b) {
        final ra = rank(a), rb = rank(b);
        if ((ra >= 0) != (rb >= 0)) return ra >= 0 ? -1 : 1;
        return ra >= 0 ? ra.compareTo(rb) : rb.compareTo(ra);
      });
    }
    final tasks = q.length < 2 || _suggestion != null
        ? const <CalTask>[]
        : services.repo.tasks().where((t) => t.title.contains(q)).toList();
    // חגים (מהלוח העברי, לא אירועים שמורים): ההצעה "החגים הקרובים",
    // וגם בחיפוש מילה ("פורים") - המועד הקרוב בשנה הקרובה
    String norm(String x) =>
        x.replaceAll(RegExp('[״"]'), '"').replaceAll(RegExp("[׳']"), "'");
    final nq = norm(q);
    bool holidayInRange(CivilDate d) => switch (_range) {
          1 => d.isBefore(weekStart.addDays(7)),
          2 => d.year == today.year && d.month == today.month,
          3 => d.year == today.year,
          _ => true,
        };
    final holidays = _suggestion == _Suggestion.holidays
        ? [
            for (var i = 0; i < 120; i++)
              for (final h in services.dayInfo(today.addDays(i)).holidays)
                (today.addDays(i), h),
          ].take(25).toList()
        : q.length >= 2 && _suggestion == null
            ? [
                for (var i = 0; i < 385; i++)
                  if (holidayInRange(today.addDays(i)))
                    for (final h in services.dayInfo(today.addDays(i)).holidays)
                      if (norm(h.title).contains(nq)) (today.addDays(i), h),
              ].take(10).toList()
            : const <(CivilDate, Holiday)>[];
    final empty = q.length < 2 && _suggestion == null;
    return Scaffold(
      appBar: AppBar(
        // הטקסט צמוד לחץ, באותו קו עם הכפתורים והתוצאות
        titleSpacing: 0,
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: _suggestion?.label ?? 'חיפוש אירועים ומשימות',
            border: InputBorder.none,
          ),
          onChanged: (v) => setState(() {
            _q = v;
            _suggestion = null;
          }),
          onSubmitted: _remember,
        ),
        actions: [
          if (!empty)
            IconButton(
              tooltip: 'ניקוי',
              icon: const Icon(LucideIcons.x),
              onPressed: () => _setQuery(''),
            ),
        ],
      ),
      body: ListView(
        children: [
          if (empty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                'הצעות',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final sg in _Suggestion.values)
                    ActionChip(
                      avatar: Icon(sg.icon, size: 18),
                      label: Text(sg.label),
                      onPressed: () => setState(() {
                        _suggestion = sg;
                        _ctrl.clear();
                        _q = '';
                      }),
                    ),
                ],
              ),
            ),
            if (services.settings.showRecentSearches &&
                services.settings.recentSearches.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'חיפושים אחרונים',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => services.settings.update(
                        (x) => x.recentSearches = [],
                      ),
                      child: const Text('ניקוי הכל'),
                    ),
                  ],
                ),
              ),
              for (final r in services.settings.recentSearches)
                ListTile(
                  leading: const Icon(LucideIcons.history),
                  title: Text(r),
                  onTap: () => _setQuery(r),
                  trailing: IconButton(
                    tooltip: 'הסרת "$r"',
                    icon: const Icon(LucideIcons.x),
                    onPressed: () => services.settings.update(
                      (x) => x.recentSearches =
                          x.recentSearches.where((y) => y != r).toList(),
                    ),
                  ),
                ),
            ],
          ],
          // סינון: עתידיים, צבע, מדבקה
          if (!empty && _suggestion != _Suggestion.holidays)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('רק מהיום והלאה'),
                    selected: _futureOnly,
                    onSelected: (v) => setState(() => _futureOnly = v),
                  ),
                  if (_suggestion == null)
                    for (final (i, label) in const [
                      (1, 'השבוע'),
                      (2, 'החודש'),
                      (3, 'השנה'),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 6),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: _range == i,
                          onSelected: (v) => setState(() => _range = v ? i : 0),
                        ),
                      ),
                  if (calIds.length > 1)
                    for (final id in calIds)
                      if (services.repo.calendar(id) case final cal?)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: ChoiceChip(
                            avatar: Icon(
                              LucideIcons.circle,
                              size: 12,
                              color: Color(cal.color),
                            ),
                            label: Text(cal.displayName),
                            tooltip: 'רק מהיומן ${cal.displayName}',
                            selected: _calId == id,
                            onSelected: (v) =>
                                setState(() => _calId = v ? id : null),
                          ),
                        ),
                  if (colors.length > 1)
                    for (final c in colors)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 6),
                        child: Semantics(
                          button: true,
                          selected: _color == c,
                          label: 'סינון לפי צבע',
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () =>
                                setState(() => _color = _color == c ? null : c),
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: Color(c),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _color == c
                                      ? scheme.onSurface
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  for (final st in stickers)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: ChoiceChip(
                        label: StickerImage(st, size: 22),
                        tooltip: 'סינון לפי מדבקה',
                        selected: _sticker == st,
                        onSelected: (v) =>
                            setState(() => _sticker = v ? st : null),
                      ),
                    ),
                ],
              ),
            ),
          if (!empty && results.isEmpty && tasks.isEmpty && holidays.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('לא נמצאו תוצאות')),
            ),
          // חג: נפתח החלון שלו (כמו אירוע), ולא רק קפיצה ליום
          for (final (d, h) in holidays)
            _ResultRow(
              mark: const Icon(LucideIcons.star, size: 18),
              title: Text(h.title),
              subtitle:
                  '${dayLongHe(d)}\n${HebrewDate.fromCivil(d).format(withYear: false)}',
              onTap: () {
                services.calendar.select(d);
                showDayItemSheet(
                  context,
                  HolidayItem(h.title, h.category),
                  date: d,
                );
              },
            ),
          for (final e in results)
            _ResultRow(
              mark: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Color(colorOf(e)),
                  shape: BoxShape.circle,
                ),
              ),
              // יום הולדת: אותו ניסוח מקוצר כמו ברשימת היום ("שם · עברי")
              // מדבקה כתמונה ליד השם (לא אימוג׳י בטקסט)
              title: isBirthdayCalendar(services.repo.calendar(e.calendarId))
                  ? Text(shortBirthdayTitle(e.title))
                  : Builder(
                      builder: (_) {
                        final (lead, plain) = splitLeadingSticker(e.title);
                        final st = e.sticker ??
                            lead ??
                            services.repo.calendarSticker(e.calendarId);
                        return Text.rich(
                          TextSpan(
                            children: [
                              if (st != null)
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 6,
                                    ),
                                    child: StickerImage(st, size: 24),
                                  ),
                                ),
                              TextSpan(text: plain),
                            ],
                          ),
                        );
                      },
                    ),
              subtitle: e.allDay
                  ? dayLongHe(e.startDate!)
                  : '${dayLongHe(CivilDate.fromDateTime(e.startUtc!.toLocal()))} · ${hhmm(e.startUtc!.toLocal())}',
              onTap: () {
                _remember(q);
                openEvent(context, e);
              },
            ),
          for (final t in tasks)
            CheckboxListTile(
              value: t.done,
              onChanged: (v) {
                services.tasks.setDone(t, v ?? false);
                setState(() {});
              },
              title: Text(t.title),
              subtitle: Text(
                t.dueDate == null
                    ? 'משימה'
                    : 'משימה · ${dayLongHe(t.dueDate!)}',
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
        ],
      ),
    );
  }
}

/// שורת תוצאה: השם מתחיל בקו של הכפתורים שמעל; הסימן (כוכב / צבע היומן)
/// בצד השני, בגובה שורת השם.
class _ResultRow extends StatelessWidget {
  final Widget mark;
  final Widget title;
  final String subtitle;
  final VoidCallback onTap;
  const _ResultRow({
    required this.mark,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context);
    final lineH = MediaQuery.textScalerOf(context)
        .scale(th.textTheme.bodyLarge?.fontSize ?? 16);
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DefaultTextStyle.merge(
                        style: th.textTheme.bodyLarge,
                        child: title,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: th.textTheme.bodyMedium?.copyWith(
                          color: th.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: lineH * 1.25,
                  child: Center(child: ExcludeSemantics(child: mark)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
