import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/recurrence.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';
import '../../integrations/links.dart';
import '../../integrations/privacy_lock.dart';
import '../../integrations/share.dart';
import 'day_items.dart';
import 'event_actions.dart';
import 'event_editor.dart';

/// פתיחת אירוע: תצוגה מקדימה (כמו בגוגל), ועריכה בכפתור.
/// אירוע פרטי נעול נפתח ישר למסך הנעילה.
Future<void> openEvent(BuildContext context, CalEvent e) {
  if (originalOfMasked(e) != null) return _editor(context, e);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => EventPreview(event: e, hostContext: context),
  );
}

Future<void> _editor(BuildContext context, CalEvent e) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => EventEditorPage(existing: e),
      fullscreenDialog: true,
    ));

class EventPreview extends StatelessWidget {
  final CalEvent event;
  final BuildContext hostContext;
  const EventPreview(
      {super.key, required this.event, required this.hostContext});

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context);
    final e = event;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cal = s.repo.calendar(e.calendarId);
    final writable = cal?.writable ?? true;
    final sd = e.allDay
        ? e.startDate!
        : CivilDate.fromDateTime(e.startUtc!.toLocal());
    final ed = e.allDay
        ? e.endDateExclusive!.addDays(-1)
        : CivilDate.fromDateTime(e.endUtc!.toLocal());
    final cats = categoriesOf(s, e);
    Widget row(IconData icon, Widget child) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(child: child),
          ]),
        );
    void edit() {
      Navigator.pop(context);
      _editor(hostContext, e);
    }

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.92,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.only(top: 8, left: 10),
                decoration: BoxDecoration(
                    color: Color(e.color ?? cal?.color ?? 0xFF419CF5),
                    borderRadius: BorderRadius.circular(4)),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                      e.sticker == null ? e.title : '${e.sticker} ${e.title}',
                      style: theme.textTheme.headlineSmall),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            row(
                LucideIcons.clock,
                Text([
                  dayLongHe(sd) +
                      (s.settings.showHebrewDate
                          ? ' · ${HebrewDate.fromCivil(sd).format(withYear: false)}'
                          : ''),
                  if (ed != sd) 'עד ${dayLongHe(ed)}',
                  e.allDay
                      ? 'כל היום'
                      : '${hhmm(e.startUtc!.toLocal())}-${hhmm(e.endUtc!.toLocal())}',
                  if (e.isRecurring)
                    Recurrence.decode(e.rrule)!.describe(e.occurrenceDate),
                ].join('\n'))),
            if (cal != null)
              row(LucideIcons.calendar,
                  Text(cal.displayName + (writable ? '' : ' · לקריאה בלבד'))),
            if (e.tentative || cats.isNotEmpty)
              row(
                  LucideIcons.tag,
                  Text([
                    if (e.tentative) 'לא ודאי',
                    ...cats.map((c) => c.name),
                  ].join(' · '))),
            if (e.location != null && e.location!.trim().isNotEmpty)
              row(
                  LucideIcons.mapPin,
                  InkWell(
                    onTap: () =>
                        Links.navigate(e.location!, s.settings.navApp),
                    child: Text(e.location!,
                        style: TextStyle(
                            color: scheme.primary,
                            decoration: TextDecoration.underline)),
                  )),
            if (e.joinUrl != null)
              row(
                  LucideIcons.video,
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonal(
                      onPressed: () => Links.open(e.joinUrl!),
                      child: Text(
                          'הצטרפות ב-${meetingServiceName(e.joinUrl!)}'),
                    ),
                  )),
            if (e.attendees.isNotEmpty)
              row(
                  LucideIcons.users,
                  Text(e.attendees
                      .map((a) => '${a.display} - ${a.statusLabel}')
                      .join('\n'))),
            if (e.reminders.isNotEmpty)
              row(LucideIcons.bell,
                  Text('${e.reminders.length} תזכורות')),
            if (e.description != null && e.description!.trim().isNotEmpty)
              row(Icons.notes, SelectableText(e.description!.trim())),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                key: const ValueKey('preview-edit'),
                onPressed: edit,
                icon: Icon(writable ? LucideIcons.pencil : Icons.copy),
                label: Text(writable ? 'עריכה' : 'פרטים והעתקה'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  showEventQuickActions(hostContext, e);
                },
                icon: const Icon(LucideIcons.calendarPlus),
                label: const Text('העתקה / העברה'),
              ),
              OutlinedButton.icon(
                onPressed: () => ShareService.shareText(e),
                icon: const Icon(LucideIcons.share2),
                label: const Text('שיתוף'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// לחיצה ארוכה על אירוע ברשימה (כמו בסמסונג): העתקה או העברה ליום אחר.
Future<void> showEventQuickActions(BuildContext context, CalEvent e) async {
  final s = CalioScope.of(context);
  final cal = s.repo.calendar(e.calendarId);
  final canMove = EventActions.canMoveDays(e, cal);
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(e.title,
              style: Theme.of(c).textTheme.titleMedium, maxLines: 2),
        ),
        ListTile(
          leading: const Icon(Icons.copy),
          title: const Text('העתקה ליום אחר'),
          onTap: () => Navigator.pop(c, 'copy'),
        ),
        if (canMove)
          ListTile(
            leading: const Icon(LucideIcons.arrowLeftRight),
            title: const Text('העברה ליום אחר'),
            onTap: () => Navigator.pop(c, 'move'),
          ),
        ListTile(
          leading: const Icon(LucideIcons.calendarPlus),
          title: const Text('העתקה למחר'),
          onTap: () => Navigator.pop(c, 'tomorrow'),
        ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  final from = e.allDay
      ? e.startDate!
      : CivilDate.fromDateTime(e.startUtc!.toLocal());
  CivilDate? to;
  if (choice == 'tomorrow') {
    to = from.addDays(1);
  } else {
    final d = await showDatePicker(
      context: context,
      initialDate: from.addDays(1).toLocalDateTime(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2200),
      helpText: choice == 'move' ? 'העברה לתאריך' : 'העתקה לתאריך',
    );
    if (d == null) return;
    to = CivilDate.fromDateTime(d);
  }
  if (!context.mounted) return;
  final days = Duration(days: to.fixed - from.fixed);
  if (choice == 'move') {
    await EventActions.shift(context, e, start: days, end: days);
  } else {
    await EventActions.copyShifted(context, e, days);
  }
}
