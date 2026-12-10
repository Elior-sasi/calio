import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/zmanim.dart' show isShabbatTitle;
import '../calendar/day_items.dart' show dupKey, isBirthdayCalendar;

/// אירועים של Calio שיש להם עותק זהה (שם, התחלה וסוף) ביומן מבחוץ.
/// רק אירועים בודדים (לא סדרות), שנתיים אחורה ושנתיים קדימה.
List<(CalEvent local, CalendarInfo other)> findLocalDuplicates(AppServices s) {
  final cals = {for (final c in s.repo.calendars()) c.id: c};
  final today = CivilDate.fromDateTime(DateTime.now());
  final all = s.repo.eventsInRange(
    today.addDays(-730),
    today.addDays(730),
    includeHidden: true,
  );
  final external = <String, CalendarInfo>{};
  for (final e in all) {
    final c = cals[e.calendarId];
    if (c == null || c.provider == 'local' || c.provider == 'hebcal') continue;
    external.putIfAbsent(dupKey(e), () => c);
  }
  final seen = <String>{};
  final out = <(CalEvent, CalendarInfo)>[];
  for (final e in all) {
    if (cals[e.calendarId]?.provider != 'local' || e.isRecurring) continue;
    if (!seen.add(e.id)) continue;
    final other = external[dupKey(e)];
    if (other != null) out.add((e, other));
  }
  out.sort((a, b) => _start(a.$1).compareTo(_start(b.$1)));
  return out;
}

/// יומן חיצוני שמכפיל דברים ש-Calio כבר מציגה בעצמה.
class DuplicatingCalendar {
  final CalendarInfo calendar;
  final int shabbat, birthdays, holidays, total;
  const DuplicatingCalendar(
    this.calendar,
    this.shabbat,
    this.birthdays,
    this.holidays,
    this.total,
  );
  int get dups => shabbat + birthdays + holidays;
  String get what => [
        if (shabbat > 0) '$shabbat זמני שבת וחג',
        if (birthdays > 0) '$birthdays ימי הולדת',
        if (holidays > 0) '$holidays חגים',
      ].join(', ');
}

String _norm(String t) =>
    t.replaceAll(RegExp(r'[^\u05D0-\u05EAa-zA-Z0-9]+'), ' ').trim();

/// יומנים גלויים (לא של Calio) שרוב מה שבהם - או לפחות 3 - כבר מוצג ב-Calio:
/// זמני שבת וחג, ימי הולדת (כשימי ההולדת מאנשי הקשר פעילים) וחגים. שנה קדימה.
List<DuplicatingCalendar> findDuplicatingCalendars(
  AppServices s, {
  bool hiddenOnly = false,
}) {
  final today = CivilDate.fromDateTime(DateTime.now());
  final events = s.repo.eventsInRange(
    today.addDays(-30),
    today.addDays(365),
    includeHidden: hiddenOnly,
  );
  final out = <DuplicatingCalendar>[];
  for (final c in s.repo.calendars()) {
    if (c.visible == hiddenOnly) continue;
    if (c.provider == 'local' || c.provider == 'hebcal') continue;
    if (c.id == 'birthdays:contacts') continue;
    if (s.repo.setting('hidedups:${c.id}') == '1') continue;
    final mine = events.where((e) => e.calendarId == c.id).toList();
    var sh = 0, bd = 0, ho = 0;
    for (final e in mine) {
      if (isShabbatTitle(e.title)) {
        sh++;
      } else if (s.birthdays.enabled && isBirthdayCalendar(c)) {
        bd++;
      } else if (e.allDay) {
        final t = _norm(e.title);
        final hol =
            s.dayInfo(e.occurrenceDate).holidays.map((h) => _norm(h.title));
        if (t.isNotEmpty && hol.any((h) => h.contains(t) || t.contains(h))) {
          ho++;
        }
      }
    }
    final d = DuplicatingCalendar(c, sh, bd, ho, mine.length);
    if (d.dups >= 3 || (d.dups > 0 && d.dups * 2 >= mine.length)) out.add(d);
  }
  out.sort((a, b) => b.dups.compareTo(a.dups));
  return out;
}

/// פעם אחת: יומנים שהוסתרו בעבר בגלל כפילויות (ההסתרה הישנה הסתירה את כל
/// היומן) - חוזרים להיות מוצגים, ורק הכפילויות שלהם מוסתרות. מחזיר את שמותיהם.
List<String> restoreHiddenDuplicating(AppServices s) {
  if (s.repo.setting('migr.hidedups') == '1') return const [];
  // עוד לא נטענו אירועים (לפני סנכרון ראשון) - ננסה בפעם הבאה
  final today = CivilDate.fromDateTime(DateTime.now());
  if (s.repo
      .eventsInRange(today, today.addDays(60), includeHidden: true)
      .isEmpty) {
    return const [];
  }
  s.repo.setSetting('migr.hidedups', '1');
  final names = <String>[];
  for (final d in findDuplicatingCalendars(s, hiddenOnly: true)) {
    s.repo.setSetting('hidedups:${d.calendar.id}', '1');
    s.repo.saveCalendar(d.calendar.copyWith(visible: true));
    names.add(d.calendar.displayName);
  }
  return names;
}

DateTime _start(CalEvent e) =>
    e.allDay ? e.startDate!.toLocalDateTime() : e.startUtc!.toLocal();

class DedupePage extends StatefulWidget {
  const DedupePage({super.key});
  @override
  State<DedupePage> createState() => _DedupePageState();
}

class _DedupePageState extends State<DedupePage> {
  List<(CalEvent, CalendarInfo)>? _items;
  List<DuplicatingCalendar>? _cals;
  final _off = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = CalioScope.of(context);
    _items ??= findLocalDuplicates(s);
    _cals ??= findDuplicatingCalendars(s);
  }

  List<Widget> _calendarSection(BuildContext context) {
    final cals = _cals!;
    if (cals.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Semantics(
          header: true,
          child: Text(
            'יומנים שמכפילים',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          'יומנים חיצוניים עם דברים ש-Calio כבר מציגה בעצמה. '
          '"הסתרת כפילויות" מסתירה רק אותם (זמני שבת, חגים, ימי הולדת) - '
          'שאר האירועים של היומן נשארים, ולא נמחק כלום מהאייפון.',
        ),
      ),
      for (final d in cals)
        ListTile(
          leading: Icon(Icons.circle, color: Color(d.calendar.color), size: 16),
          title: Text(d.calendar.displayName),
          subtitle: Text('${d.what} (מתוך ${d.total} אירועים)'),
          trailing: TextButton(
            onPressed: () {
              final s = CalioScope.of(context);
              // רק הכפילויות (זמני שבת, חגים, ימי הולדת) - שאר האירועים נשארים
              s.repo.setSettingAndNotify('hidedups:${d.calendar.id}', '1');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  persist: false,
                  content: Text(
                    'הכפילויות מ"${d.calendar.displayName}" הוסתרו. שאר האירועים שלו נשארים',
                  ),
                  action: SnackBarAction(
                    label: 'ביטול',
                    onPressed: () => s.repo.setSettingAndNotify(
                      'hidedups:${d.calendar.id}',
                      '',
                    ),
                  ),
                ),
              );
              setState(() {
                _cals = findDuplicatingCalendars(s);
                _items = findLocalDuplicates(s);
              });
            },
            child: const Text('הסתרת כפילויות'),
          ),
        ),
      const Divider(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final items = _items!;
    final chosen = items.where((x) => !_off.contains(x.$1.id)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('ניקוי כפילויות')),
      body: items.isEmpty && _cals!.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('אין אירועים כפולים', textAlign: TextAlign.center),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                ..._calendarSection(context),
                if (items.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text(
                      'נמצאו ${items.length} אירועים של Calio שקיימים גם ביומן אחר. '
                      'נמחקים רק העותקים של Calio, לסל המחזור (אפשר לשחזר).',
                    ),
                  ),
                for (final (e, other) in items)
                  CheckboxListTile(
                    value: !_off.contains(e.id),
                    onChanged: (v) =>
                        setState(() => v! ? _off.remove(e.id) : _off.add(e.id)),
                    title: Text(e.title),
                    subtitle: Text(
                      [
                        e.allDay
                            ? dayLongHe(e.startDate!)
                            : '${dayLongHe(CivilDate.fromDateTime(_start(e)))} · ${hhmm(_start(e))}',
                        'גם ב: ${other.displayName}',
                      ].join('\n'),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  key: const ValueKey('dedupe-delete'),
                  icon: const Icon(LucideIcons.trash2),
                  label: Text('מחיקת ${chosen.length} העותקים של Calio'),
                  onPressed: chosen.isEmpty
                      ? null
                      : () {
                          final s = CalioScope.of(context);
                          for (final (e, _) in chosen) {
                            s.repo.trashEvent(e.id);
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${chosen.length} עותקים הועברו לסל המחזור',
                              ),
                            ),
                          );
                          setState(() {
                            _items = findLocalDuplicates(s);
                            _off.clear();
                          });
                        },
                ),
              ),
            ),
    );
  }
}
