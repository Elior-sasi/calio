import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../calendar/day_items.dart' show dupKey;

/// אירועים של Calio שיש להם עותק זהה (שם, התחלה וסוף) ביומן מבחוץ.
/// רק אירועים בודדים (לא סדרות), שנתיים אחורה ושנתיים קדימה.
List<(CalEvent local, CalendarInfo other)> findLocalDuplicates(
    AppServices s) {
  final cals = {for (final c in s.repo.calendars()) c.id: c};
  final today = CivilDate.fromDateTime(DateTime.now());
  final all = s.repo.eventsInRange(today.addDays(-730), today.addDays(730),
      includeHidden: true);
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

DateTime _start(CalEvent e) =>
    e.allDay ? e.startDate!.toLocalDateTime() : e.startUtc!.toLocal();

class DedupePage extends StatefulWidget {
  const DedupePage({super.key});
  @override
  State<DedupePage> createState() => _DedupePageState();
}

class _DedupePageState extends State<DedupePage> {
  List<(CalEvent, CalendarInfo)>? _items;
  final _off = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _items ??= findLocalDuplicates(CalioScope.of(context));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items!;
    final chosen = items.where((x) => !_off.contains(x.$1.id)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('ניקוי כפילויות')),
      body: items.isEmpty
          ? const Center(
              child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('אין אירועים כפולים', textAlign: TextAlign.center),
            ))
          : ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                      'נמצאו ${items.length} אירועים של Calio שקיימים גם ביומן אחר. '
                      'נמחקים רק העותקים של Calio, לסל המחזור (אפשר לשחזר).'),
                ),
                for (final (e, other) in items)
                  CheckboxListTile(
                    value: !_off.contains(e.id),
                    onChanged: (v) => setState(() =>
                        v! ? _off.remove(e.id) : _off.add(e.id)),
                    title: Text(e.title),
                    subtitle: Text([
                      e.allDay
                          ? dayLongHe(e.startDate!)
                          : '${dayLongHe(CivilDate.fromDateTime(_start(e)))} · ${hhmm(_start(e))}',
                      'גם ב: ${other.displayName}',
                    ].join('\n')),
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
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(
                                  '${chosen.length} עותקים הועברו לסל המחזור')));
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
