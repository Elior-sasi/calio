import 'package:flutter/material.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../calendar/event_editor.dart';

/// חיפוש בכל היומנים (כותרת, תיאור, מיקום).
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final results = _q.trim().length < 2
        ? const <CalEvent>[]
        : services.repo
            .searchEvents(_q.trim())
            // אירוע פרטי לא נחשף בחיפוש כשהנעילה סגורה
            .where((e) => !e.isPrivate || services.privacy.unlocked)
            .toList();
    final tasks = _q.trim().length < 2
        ? const <CalTask>[]
        : services.repo
            .tasks()
            .where((t) => t.title.contains(_q.trim()))
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'חיפוש אירועים ומשימות', border: InputBorder.none),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      body: ListView(
        children: [
          if (_q.trim().length >= 2 && results.isEmpty && tasks.isEmpty)
            const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('לא נמצאו תוצאות'))),
          for (final e in results)
            ListTile(
              title: Text(e.title),
              subtitle: Text(e.allDay
                  ? dayLongHe(e.startDate!)
                  : '${dayLongHe(CivilDate.fromDateTime(e.startUtc!.toLocal()))} · ${hhmm(e.startUtc!.toLocal())}'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => EventEditorPage(existing: e),
                fullscreenDialog: true,
              )),
            ),
          for (final t in tasks)
            CheckboxListTile(
              value: t.done,
              onChanged: (v) {
                services.tasks.setDone(t, v ?? false);
                setState(() {});
              },
              title: Text(t.title),
              subtitle: Text(t.dueDate == null
                  ? 'משימה'
                  : 'משימה · ${dayLongHe(t.dueDate!)}'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
        ],
      ),
    );
  }
}
