import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../domain/models.dart';
import 'move_events_page.dart';

/// ניהול יומנים: שם, צבע, הסתרה/הצגה, סדר, הוספת יומן מקומי.
class CalendarsPage extends StatelessWidget {
  const CalendarsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ניהול יומנים'), actions: [
        IconButton(
          key: const ValueKey('move-events'),
          tooltip: 'העברת אירועים בין יומנים',
          icon: const Icon(LucideIcons.arrowLeftRight),
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const MoveEventsPage())),
        ),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: FloatingActionButton.extended(
        // צורת גלולה - לא עיגול (העיגול מתאים רק לפלוס בלי טקסט)
        shape: const StadiumBorder(),
        onPressed: () => _edit(context, null),
        icon: const Icon(LucideIcons.plus),
        label: const Text('יומן חדש'),
      ),
      body: ListenableBuilder(
        listenable: services.repo,
        builder: (context, _) {
          final cals = services.repo.calendars();
          return ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: cals.length,
            onReorder: (from, to) {
              final list = [...cals];
              final item = list.removeAt(from);
              list.insert(to > from ? to - 1 : to, item);
              for (var i = 0; i < list.length; i++) {
                services.repo.saveCalendar(list[i].copyWith(sortOrder: i));
              }
            },
            itemBuilder: (context, i) {
              final c = cals[i];
              return ListTile(
                key: ValueKey(c.id),
                leading: Icon(LucideIcons.calendar, color: Color(c.color)),
                title: Text(c.displayName),
                subtitle: Text(
                    '${colorName(c.color)}${c.writable ? '' : ' · לקריאה בלבד'}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Switch(
                    value: c.visible,
                    onChanged: (v) =>
                        services.repo.saveCalendar(c.copyWith(visible: v)),
                  ),
                  const Icon(LucideIcons.gripVertical,
                      semanticLabel: 'גרירה לשינוי סדר'),
                ]),
                onTap: () => _edit(context, c),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, CalendarInfo? c) async {
    final services = CalioScope.of(context);
    final name = TextEditingController(text: c?.displayName ?? '');
    var color = c?.color ?? eventPalette.first.value;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          // טקסט גדול / מקלדת: התוכן נגלל ולא נחתך
          scrollable: true,
          title: Text(c == null ? 'יומן חדש' : 'עריכת יומן'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'שם')),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in eventPalette)
                ChoiceChip(
                  avatar:
                      CircleAvatar(backgroundColor: Color(p.value), radius: 8),
                  label: Text(p.name),
                  selected: color == p.value,
                  onSelected: (_) => setState(() => color = p.value),
                ),
            ]),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('ביטול')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('שמירה')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    if (c == null) {
      services.repo.saveCalendar(CalendarInfo(
        id: 'local-${newId()}',
        provider: 'local',
        displayName: name.text.trim(),
        color: color,
        sortOrder: services.repo.calendars().length,
      ));
    } else {
      services.repo.saveCalendar(
          c.copyWith(displayName: name.text.trim(), color: color));
    }
  }
}
