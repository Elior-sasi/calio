import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';

/// העברת אירועים מיומן ליומן (כמו בסמסונג): מקומי, יומן האייפון/המכשיר ו-Google.
/// אירועים עתידיים (ומהשבוע האחרון); אירוע מועבר נמחק מהיומן המקורי.
class MoveEventsPage extends StatefulWidget {
  const MoveEventsPage({super.key, this.from, this.to});

  /// בחירה מראש (למשל מהיומן האישי ליומן "Calio" ב-iCloud)
  final String? from;
  final String? to;

  @override
  State<MoveEventsPage> createState() => _MoveEventsPageState();
}

class _MoveEventsPageState extends State<MoveEventsPage> {
  late String? _from = widget.from;
  late String? _to = widget.to;
  bool _busy = false;
  String? _result;
  final Set<String> _chosen = {};

  static String? _remote(String calId) {
    for (final p in [
      DeviceCalendarService.provider,
      GoogleCalendarService.provider,
    ]) {
      if (calId.startsWith('$p:')) return p;
    }
    return null;
  }

  List<CalEvent> _events(AppServices s) {
    if (_from == null) return const [];
    final t = s.calendar.today;
    return s.repo
        .eventsInRange(t.addDays(-7), t.addDays(366))
        .where((e) => e.calendarId == _from && e.seriesId == null)
        .toList();
  }

  CalEvent _copy(CalEvent e, String to) => CalEvent(
        id: newId(),
        calendarId: to,
        title: e.title,
        description: e.description,
        location: e.location,
        allDay: e.allDay,
        startUtc: e.startUtc,
        endUtc: e.endUtc,
        startDate: e.startDate,
        endDateExclusive: e.endDateExclusive,
        timezone: e.timezone,
        color: e.color,
        updatedAt: DateTime.now().toUtc(),
        rrule: _remote(to) == null ? e.rrule : null,
        exdates: e.exdates,
        reminders: e.reminders,
        sticker: e.sticker,
        countdown: e.countdown,
        meetingUrl: e.meetingUrl,
        travelMinutes: e.travelMinutes,
        tentative: e.tentative,
        categories: e.categories,
        isPrivate: e.isPrivate,
      );

  Future<void> _move(AppServices s, List<CalEvent> list) async {
    setState(() {
      _busy = true;
      _result = null;
    });
    var ok = 0, failed = 0;
    final to = _to!;
    // מחיקה מיומן האייפון - בסוף, בפעולה אחת (אם נכשלת - המקור נשאר, לא נמחק חלקית)
    final devDelete = <CalEvent>[];
    for (final e in list.where((e) => _chosen.contains(e.id))) {
      try {
        final from = _remote(e.calendarId), dest = _remote(to);
        if (from == null && dest == null) {
          s.repo.saveEvent(e.copyWith(calendarId: to));
        } else {
          final c = _copy(e, to);
          if (dest == GoogleCalendarService.provider) {
            await s.google.saveToGoogle(c);
          } else if (dest == DeviceCalendarService.provider) {
            await s.device.saveToDevice(c);
          } else {
            s.repo.saveEvent(c);
          }
          if (from == null) {
            s.repo.trashEvent(e.id);
          } else {
            s.repo.trashRemoteCopy(e);
            if (from == GoogleCalendarService.provider) {
              await s.google.deleteFromGoogle(e);
            } else {
              devDelete.add(e);
            }
          }
        }
        ok++;
      } catch (_) {
        failed++;
      }
    }
    var deleteFailed = false;
    try {
      await s.device.deleteManyFromDevice(devDelete);
    } catch (_) {
      deleteFailed = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _chosen.clear();
      _result = 'הועברו $ok אירועים${failed > 0 ? ', $failed נכשלו' : ''}.'
          '${deleteFailed ? ' המחיקה מיומן האייפון נכשלה - המקור נשאר, לא נמחק כלום.' : ''}'
          ' אפשר לשחזר מהמקור דרך סל המחזור.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context);
    final writable = s.repo
        .calendars()
        .where(
          (c) =>
              c.writable && c.provider != 'hebcal' && c.provider != 'birthdays',
        )
        .toList();
    final list = _events(s);
    return Scaffold(
      appBar: AppBar(title: const Text('העברת אירועים בין יומנים')),
      bottomNavigationBar: _chosen.isEmpty || _to == null || _to == _from
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _move(s, list),
                  icon: const Icon(LucideIcons.arrowLeftRight),
                  label: Text('העברת ${_chosen.length} אירועים'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _from,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'מיומן'),
            items: [
              for (final c in writable)
                DropdownMenuItem(value: c.id, child: Text(c.displayName)),
            ],
            onChanged: (v) => setState(() {
              _from = v;
              _chosen
                ..clear()
                ..addAll(_events(s).map((e) => e.id));
            }),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _to,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'ליומן'),
            items: [
              for (final c in writable.where((c) => c.id != _from))
                DropdownMenuItem(value: c.id, child: Text(c.displayName)),
            ],
            onChanged: (v) => setState(() => _to = v),
          ),
          const SizedBox(height: 8),
          const Text(
            'מועברים אירועים מהשבוע האחרון והלאה. אירוע חוזר שעובר ל-Google או ליומן האייפון נשמר כאירוע בודד.',
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_result != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Semantics(liveRegion: true, child: Text(_result!)),
            ),
          if (list.isNotEmpty)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('הכל (${list.length})'),
              value: _chosen.length == list.length,
              onChanged: (v) => setState(() {
                _chosen.clear();
                if (v == true) _chosen.addAll(list.map((e) => e.id));
              }),
            ),
          for (final e in list)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _chosen.contains(e.id),
              onChanged: (v) => setState(
                () => v == true ? _chosen.add(e.id) : _chosen.remove(e.id),
              ),
              title: Text(e.title),
              subtitle: Text(
                e.allDay
                    ? dayLongHe(e.startDate!)
                    : '${dayLongHe(CivilDate.fromDateTime(e.startUtc!.toLocal()))} ${_hm(e.startUtc!.toLocal())}',
              ),
            ),
        ],
      ),
    );
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
