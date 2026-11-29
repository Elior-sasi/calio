import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/availability.dart';
import '../../domain/hebrew_date.dart';

/// שליחת זמינות (כמו ב-Outlook): בוחרים חלונות פנויים ושולחים בוואטסאפ / מייל.
class AvailabilityPage extends StatefulWidget {
  const AvailabilityPage({super.key});

  @override
  State<AvailabilityPage> createState() => _AvailabilityPageState();
}

class _AvailabilityPageState extends State<AvailabilityPage> {
  int _days = 7;
  int _startHour = 9;
  int _endHour = 18;
  int _min = 60;
  final Set<int> _chosen = {};
  List<FreeSlot> _slots = [];

  void _compute() {
    final s = CalioScope.of(context);
    final t = s.calendar.today;
    final visible = {
      for (final c in s.repo.calendars())
        if (c.visible) c.id
    };
    final events = s.repo
        .eventsInRange(t, t.addDays(_days))
        .where((e) => visible.contains(e.calendarId))
        .toList();
    _slots = Availability.freeSlots(events, t,
        days: _days,
        startHour: _startHour,
        endHour: _endHour,
        minMinutes: _min,
        now: DateTime.now());
    _chosen
      ..clear()
      ..addAll(List.generate(_slots.length.clamp(0, 6), (i) => i));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _compute();
  }

  String _label(FreeSlot f) =>
      '${dayShortHe(CivilDate.fromDateTime(f.start))} ${hhmm(f.start)}-${hhmm(f.end)}';

  String _text() => [
        'הזמנים שנוחים לי:',
        for (final i in _chosen.toList()..sort()) '• ${_label(_slots[i])}',
        'מה מתאים לך?',
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    Widget choice<T>(String title, T value, List<T> values,
            String Function(T) label, void Function(T) set) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<T>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: title),
            items: [
              for (final v in values)
                DropdownMenuItem(value: v, child: Text(label(v))),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                set(v);
                _compute();
              });
            },
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('שליחת זמינות')),
      bottomNavigationBar: _chosen.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  key: const ValueKey('share-availability'),
                  onPressed: () =>
                      SharePlus.instance.share(ShareParams(text: _text())),
                  icon: const Icon(LucideIcons.share2),
                  label: Text('שליחת ${_chosen.length} זמנים'),
                ),
              ),
            ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'הזמנים הפנויים מחושבים לפי כל היומנים המוצגים. מסמנים מה לשלוח, והטקסט נשלח בוואטסאפ, מייל או כל אפליקציה.'),
        const SizedBox(height: 12),
        choice<int>('טווח', _days, const [3, 7, 14], (v) => '$v ימים',
            (v) => _days = v),
        Row(children: [
          Expanded(
              child: choice<int>(
                  'משעה',
                  _startHour,
                  const [7, 8, 9, 10, 12, 14, 16],
                  (v) => '$v:00',
                  (v) => _startHour = v)),
          const SizedBox(width: 12),
          Expanded(
              child: choice<int>(
                  'עד שעה',
                  _endHour,
                  const [14, 16, 17, 18, 20, 22],
                  (v) => '$v:00',
                  (v) => _endHour = v)),
        ]),
        choice<int>(
            'חלון קצר ביותר',
            _min,
            const [30, 60, 90, 120],
            (v) => v < 60 ? '$v דקות' : '${v / 60} שעות'.replaceAll('.0', ''),
            (v) => _min = v),
        if (_slots.isEmpty)
          const Padding(
              padding: EdgeInsets.all(16),
              child: Text('אין חלונות פנויים בטווח הזה.')),
        for (var i = 0; i < _slots.length; i++)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _chosen.contains(i),
            onChanged: (v) =>
                setState(() => v == true ? _chosen.add(i) : _chosen.remove(i)),
            title: Text(_label(_slots[i])),
          ),
      ]),
    );
  }
}
