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
        : services.repo.searchEvents(_q.trim());
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'חיפוש אירועים', border: InputBorder.none),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      body: ListView(
        children: [
          if (_q.trim().length >= 2 && results.isEmpty)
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
        ],
      ),
    );
  }
}
