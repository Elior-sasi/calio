import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../data/repositories.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/recurrence.dart';
import '../../domain/text_actions.dart';
import '../../integrations/geocode.dart';
import '../../integrations/links.dart';
import '../../integrations/privacy_lock.dart';
import '../../integrations/share.dart';
import 'attachments_section.dart';
import 'day_items.dart';
import 'illustrations.dart';
import 'event_actions.dart';
import 'event_editor.dart';
import 'multi_date_picker.dart';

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

Future<void> _editor(BuildContext context, CalEvent e, [String? action]) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => EventEditorPage(existing: e, initialAction: action),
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
    final sd =
        e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
    final ed = e.allDay
        ? e.endDateExclusive!.addDays(-1)
        : CivilDate.fromDateTime(e.endUtc!.toLocal());
    final cats = categoriesOf(s, e);
    // כמו בסמסונג: שורה עם סמל, וקו דק מתחת לכל שורה
    final divider = BorderSide(color: scheme.outline.withValues(alpha: 0.2));
    Widget row(IconData icon, Widget child) => Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: divider)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 14),
            Expanded(child: child),
          ]),
        );
    void act(String a) {
      Navigator.pop(context);
      _editor(hostContext, e, a);
    }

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
            // איור לפי שם האירוע (קישוטי)
            if (s.settings.showIllustrations)
              if (themeFor(e.title) case final th?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: EventIllustration(
                      icon: th.icon,
                      color: tunedColor(e.color ?? cal?.color ?? 0xFF419CF5,
                          s.settings.colorIntensity),
                      height: 96,
                      radius: 16),
                ),
            Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(border: Border(bottom: divider)),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                              e.sticker == null
                                  ? e.title
                                  : '${e.sticker} ${e.title}',
                              style: theme.textTheme.headlineSmall),
                        ),
                      ),
                      // נקודת הצבע בצד (כמו בסמסונג)
                      Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(top: 8, right: 10),
                        decoration: BoxDecoration(
                            color: Color(e.color ?? cal?.color ?? 0xFF419CF5),
                            shape: BoxShape.circle),
                      ),
                    ])),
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
              row(
                  LucideIcons.calendar,
                  Text([
                    cal.displayName + (writable ? '' : ' · לקריאה בלבד'),
                    // אותו אירוע ביומנים נוספים (אוחד בלוח)
                    for (final o in duplicateCalendarsOf(s, e))
                      'גם ב: ${o.displayName}',
                  ].join('\n'))),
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
                    onTap: () => Links.navigate(e.location!, s.settings.navApp),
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
                      child:
                          Text('הצטרפות ב-${meetingServiceName(e.joinUrl!)}'),
                    ),
                  )),
            if (e.attendees.isNotEmpty)
              row(
                  LucideIcons.users,
                  Text(e.attendees
                      .map((a) => '${a.display} - ${a.statusLabel}')
                      .join('\n'))),
            if (e.reminders.isNotEmpty)
              row(
                  LucideIcons.bell,
                  Text((e.reminders.toList()..sort())
                      .map((m) => reminderLabel(m, e.allDay))
                      .join('\n'))),
            if (e.location != null && e.location!.trim().isNotEmpty)
              EventMap(place: e.location!),
            if (s.repo.linkedContact(CalioRepository.metaKey(e)) case final lc?)
              row(
                  LucideIcons.user,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(lc.name),
                        if (lc.phone != null)
                          ActionButtons(actions: [
                            TextAction(TextActionKind.phone, lc.phone!)
                          ]),
                      ])),
            // תמונות וקבצים מצורפים (כמו בסמסונג): ממוזערות, לחיצה מגדילה
            if (s.repo.attachments(CalioRepository.metaKey(e)) case final atts
                when atts.isNotEmpty)
              row(
                  LucideIcons.paperclip,
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final a in atts)
                      Semantics(
                        button: true,
                        label: a.isImage ? 'תמונה ${a.name}' : 'קובץ ${a.name}',
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => openAttachment(context, a),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: a.isImage
                                ? Image.file(File(a.path),
                                    width: 72,
                                    height: 72,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox(
                                            width: 72,
                                            height: 72,
                                            child: Icon(LucideIcons.image)))
                                : Container(
                                    width: 72,
                                    height: 72,
                                    color: scheme.surfaceContainerHighest,
                                    padding: const EdgeInsets.all(4),
                                    child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(LucideIcons.fileText),
                                          Text(a.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 10)),
                                        ]),
                                  ),
                          ),
                        ),
                      ),
                  ])),
            if (e.description != null && e.description!.trim().isNotEmpty)
              row(
                  Icons.notes,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(e.description!.trim()),
                        ActionButtons(actions: TextActions.find(e.description)),
                      ])),
            // ספירה לאחור באפור (כמו בסמסונג: "5 ימים נותרו")
            if (sd.isAfter(s.calendar.today))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                    sd.fixed - s.calendar.today.fixed == 1
                        ? 'מחר'
                        : 'עוד ${sd.fixed - s.calendar.today.fixed} ימים',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ),
            const SizedBox(height: 16),
            // סרגל פעולות (כמו בסמסונג): שכפול, עריכה, שיתוף, מחיקה, עוד
            Row(children: [
              _ActionItem(
                  icon: LucideIcons.copy,
                  label: 'שכפול',
                  onTap: () => act('dup')),
              _ActionItem(
                  key: const ValueKey('preview-edit'),
                  icon: writable ? LucideIcons.pencil : Icons.copy,
                  label: writable ? 'עריכה' : 'פרטים',
                  onTap: edit),
              _ActionItem(
                  icon: LucideIcons.share2,
                  label: 'שיתוף',
                  onTap: () => ShareService.shareText(e)),
              if (writable)
                _ActionItem(
                    icon: LucideIcons.trash2,
                    label: 'מחיקה',
                    onTap: () => act('delete')),
              _ActionItem(
                  icon: LucideIcons.ellipsisVertical,
                  label: 'עוד',
                  onTap: () {
                    Navigator.pop(context);
                    showEventQuickActions(hostContext, e);
                  }),
            ]),
          ],
        ),
      ),
    );
  }
}

class _ActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionItem(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22),
                  const SizedBox(height: 4),
                  FittedBox(
                      fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
                ],
              ),
            ),
          ),
        ),
      );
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
        ListTile(
          key: const ValueKey('copy-multi'),
          leading: const Icon(LucideIcons.calendarRange),
          title: const Text('העתקה לכמה ימים'),
          subtitle: const Text('למשל משמרות לא קבועות'),
          onTap: () => Navigator.pop(c, 'multi'),
        ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  final from =
      e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
  if (choice == 'multi') {
    final dates = await pickMultipleDates(context, from);
    if (dates == null || dates.isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    var ok = 0;
    for (final d in dates.toList()..sort((a, b) => a.fixed - b.fixed)) {
      if (!context.mounted) break;
      if (await EventActions.copyShifted(
          context, e, Duration(days: d.fixed - from.fixed),
          quiet: true)) {
        ok++;
      }
    }
    messenger.showSnackBar(SnackBar(
        content: Text('"${e.title}" הועתק ל-$ok ימים'
            '${ok < dates.length ? ' (${dates.length - ok} נכשלו)' : ''}')));
    return;
  }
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

/// כפתורי פעולה: התקשרות / וואטסאפ / מייל / קישור.
class ActionButtons extends StatelessWidget {
  final List<TextAction> actions;
  const ActionButtons({super.key, required this.actions});

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final buttons = <Widget>[];
    for (final a in actions.take(6)) {
      switch (a.kind) {
        case TextActionKind.phone:
          buttons.add(FilledButton.tonalIcon(
            onPressed: () => Links.open(a.uri.toString()),
            icon: const Icon(LucideIcons.phone, size: 18),
            label: Text('התקשרות ${a.value}'),
          ));
          if (a.whatsappNumber != null && !a.value.startsWith('*')) {
            buttons.add(FilledButton.tonalIcon(
              onPressed: () => Links.open('https://wa.me/${a.whatsappNumber}'),
              icon: const Icon(LucideIcons.messageCircle, size: 18),
              label: const Text('וואטסאפ'),
            ));
          }
        case TextActionKind.email:
          buttons.add(FilledButton.tonalIcon(
            onPressed: () => Links.open(a.uri.toString()),
            icon: const Icon(LucideIcons.mail, size: 18),
            label: Text('מייל ל-${a.value}'),
          ));
        case TextActionKind.link:
          buttons.add(FilledButton.tonalIcon(
            onPressed: () => Links.open(a.uri.toString()),
            icon: const Icon(LucideIcons.externalLink, size: 18),
            label: Text(
                'פתיחת ${a.value.length > 28 ? '${a.value.substring(0, 28)}…' : a.value}'),
          ));
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
    );
  }
}

/// מפה קטנה של המיקום (OpenStreetMap). לחיצה פותחת ניווט.
class EventMap extends StatefulWidget {
  final String place;
  const EventMap({super.key, required this.place});

  @override
  State<EventMap> createState() => _EventMapState();
}

class _EventMapState extends State<EventMap> {
  Future<(double, double)?>? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _f ??= Geocoder.lookup(CalioScope.of(context).repo, widget.place);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(double, double)?>(
      future: _f,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return const SizedBox.shrink();
        final at = LatLng(p.$1, p.$2);
        final s = CalioScope.of(context);
        return Semantics(
          button: true,
          label: 'מפה של ${widget.place}. ניווט',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 150,
                child: Stack(children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: at,
                      initialZoom: 15,
                      interactionOptions:
                          const InteractionOptions(flags: InteractiveFlag.none),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.eliorsasi.calio',
                      ),
                      MarkerLayer(markers: [
                        Marker(
                          point: at,
                          width: 36,
                          height: 36,
                          child: const Icon(LucideIcons.mapPin,
                              size: 34, color: Color(0xFFE53935)),
                        ),
                      ]),
                    ],
                  ),
                  Positioned.fill(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () =>
                            Links.navigate(widget.place, s.settings.navApp),
                      ),
                    ),
                  ),
                  const PositionedDirectional(
                    bottom: 2,
                    start: 6,
                    child: Text('© OpenStreetMap',
                        style: TextStyle(fontSize: 10, color: Colors.black54)),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
