import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../domain/models.dart';
import 'move_events_page.dart';
import 'stickers.dart';

/// איפה נוצר יומן חדש
enum CalendarHome { calio, iphone, google }

/// האם אפשר לשנות את שם/צבע היומן במקור (אייפון / Google), לא רק בקליאו.
bool canEditCalendarSource(AppServices s, CalendarInfo c) =>
    switch (c.provider) {
      'device' => s.device.canEditSource(c.id),
      'google' => s.google.connected,
      _ => false,
    };

bool canDeleteCalendar(AppServices s, CalendarInfo c) => switch (c.provider) {
      'local' => true,
      'device' => s.device.canEditSource(c.id),
      'google' =>
        s.google.connected && s.repo.setting('calprimary:${c.id}') != '1',
      _ => false,
    };

/// שומר שם וצבע: במקור (אם נבחר ואפשר) או רק בקליאו. מחזיר הודעת שגיאה או null.
Future<String?> saveCalendarLook(
  AppServices s,
  CalendarInfo c, {
  required String name,
  required int color,
  required bool toSource,
}) async {
  final local = c.copyWith(displayName: name, color: color);
  if (toSource && canEditCalendarSource(s, c)) {
    try {
      final ok = switch (c.provider) {
        'device' => await s.device.updateCalendarLook(
            c.id,
            name: name,
            color: color,
          ),
        'google' => await s.google
            .updateCalendarLook(c.id, name: name, color: color)
            .then((_) => true),
        _ => false,
      };
      if (!ok) throw Exception();
      s.repo.setCalendarCustomLook(c.id, false);
      s.repo.saveCalendar(local);
      return null;
    } catch (_) {
      s.repo.setCalendarCustomLook(c.id, true);
      s.repo.saveCalendar(local);
      return 'לא הצלחתי לשנות במקור - השינוי נשמר רק בקליאו';
    }
  }
  if (c.provider != 'local') s.repo.setCalendarCustomLook(c.id, true);
  s.repo.saveCalendar(local);
  return null;
}

const _alertChoices = <(int?, String)>[
  (null, 'לפי האירוע'),
  (0, 'בזמן האירוע'),
  (5, '5 דקות לפני'),
  (10, '10 דקות לפני'),
  (15, '15 דקות לפני'),
  (30, 'חצי שעה לפני'),
  (60, 'שעה לפני'),
  (120, 'שעתיים לפני'),
  (1440, 'יום לפני'),
];

/// עריכת יומן (או יומן חדש כש-[c] הוא null): שם, צבע, מדבקה, איפה לשנות,
/// התראות, תזכורת קבועה, יומן ברירת מחדל ומחיקה.
Future<void> showCalendarEditSheet(BuildContext context, CalendarInfo? c) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CalendarEditSheet(c),
    );

class _CalendarEditSheet extends StatefulWidget {
  final CalendarInfo? c;
  const _CalendarEditSheet(this.c);
  @override
  State<_CalendarEditSheet> createState() => _CalendarEditSheetState();
}

class _CalendarEditSheetState extends State<_CalendarEditSheet> {
  late final _name = TextEditingController(text: widget.c?.displayName ?? '');
  late int _color = widget.c?.color ?? eventPalette.first.value;
  String? _sticker;
  late bool _toSource;
  bool? _notify;
  int? _alert;
  late bool _isDefault;
  CalendarHome _home = CalendarHome.calio;
  bool _stickersOpen = false;
  bool _busy = false;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = CalioScope.of(context);
    final c = widget.c;
    _sticker = c == null ? null : s.repo.calendarSticker(c.id);
    _toSource = c != null &&
        canEditCalendarSource(s, c) &&
        !s.repo.calendarCustomLook(c.id);
    _notify = c == null ? null : s.repo.calendarNotify(c.id);
    _alert = c == null ? null : s.repo.calendarDefaultAlert(c.id);
    _isDefault = c != null && s.settings.defaultCalendarId == c.id;
    if (c == null && s.device.canCreate && s.device.connected) {
      _home = CalendarHome.iphone;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = CalioScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    var c = widget.c;
    String? error;
    if (c == null) {
      // יומן חדש
      String? id;
      try {
        id = switch (_home) {
          CalendarHome.iphone => await s.device.createCalendar(name, _color),
          CalendarHome.google => await s.google.createCalendar(name, _color),
          CalendarHome.calio => null,
        };
      } catch (_) {
        error = 'לא הצלחתי ליצור את היומן במקור - נוצר בקליאו';
      }
      c = CalendarInfo(
        id: id ?? 'local-${newId()}',
        provider: id == null
            ? 'local'
            : (_home == CalendarHome.google ? 'google' : 'device'),
        displayName: name,
        color: _color,
        sortOrder: s.repo.calendars().length,
      );
      s.repo.saveCalendar(c);
    } else {
      error = await saveCalendarLook(
        s,
        c,
        name: name,
        color: _color,
        toSource: _toSource,
      );
    }
    s.repo.setCalendarSticker(c.id, _sticker);
    s.repo.setCalendarNotify(c.id, _notify);
    s.repo.setCalendarDefaultAlert(c.id, _alert);
    final id = c.id;
    if (_isDefault) {
      s.settings.update((x) => x.defaultCalendarId = id);
    } else if (s.settings.defaultCalendarId == id) {
      s.settings.update((x) => x.defaultCalendarId = null);
    }
    s.reminders?.schedule();
    if (widget.c == null && c.provider != 'local') {
      // היומן החדש יגיע עם הסנכרון הבא
      if (c.provider == 'device') s.device.scheduleSync();
      if (c.provider == 'google') s.google.sync();
    }
    nav.pop();
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _delete() async {
    final s = CalioScope.of(context);
    final c = widget.c!;
    final n = s.repo.calendarEventCount(c.id);
    final where = switch (c.provider) {
      'device' => ' גם מהאייפון',
      'google' => s.repo.setting('calrole:${c.id}') == 'owner'
          ? ' גם מ-Google'
          : ' מהרשימה שלך ב-Google',
      _ => '',
    };
    final choice = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('למחוק את "${c.displayName}"?'),
        content: Text(
          n == 0
              ? 'היומן יימחק$where. אי אפשר לבטל.'
              : 'ביומן יש $n אירועים. אפשר להעביר אותם קודם ליומן אחר. מחיקה תמחק את היומן ואת האירועים$where, ואי אפשר לבטל.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('ביטול'),
          ),
          if (n > 0)
            TextButton(
              onPressed: () => Navigator.pop(d, 'move'),
              child: const Text('העברת האירועים'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(d).colorScheme.error,
              foregroundColor: Theme.of(d).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(d, 'delete'),
            child: const Text('מחיקה'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'move') {
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => MoveEventsPage(from: c.id)),
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    var ok = true;
    try {
      ok = switch (c.provider) {
        'device' => await s.device.deleteCalendar(c.id),
        'google' => await s.google.deleteCalendar(c.id).then((_) => true),
        _ => true,
      };
    } catch (_) {
      ok = false;
    }
    if (ok) {
      s.repo.removeCalendar(c.id);
      if (s.settings.defaultCalendarId == c.id) {
        s.settings.update((x) => x.defaultCalendarId = null);
      }
    }
    nav.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? 'היומן נמחק' : 'לא הצלחתי למחוק את היומן')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final c = widget.c;
    final canSource = c != null && canEditCalendarSource(s, c);
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(t, style: text.labelLarge),
        );
    final sourceName = c?.provider == 'google' ? 'Google' : 'האייפון';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  c == null ? 'יומן חדש' : 'עריכת יומן',
                  style: text.titleLarge,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('cal-name'),
                controller: _name,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'שם',
                  border: OutlineInputBorder(),
                ),
              ),
              label('צבע'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in eventPalette)
                    Semantics(
                      button: true,
                      selected: _color == p.value,
                      label: 'צבע ${p.name}',
                      excludeSemantics: true,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _color = p.value),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Color(p.value),
                            shape: BoxShape.circle,
                            border: _color == p.value
                                ? Border.all(color: scheme.onSurface, width: 3)
                                : null,
                          ),
                          // הבחירה מסומנת גם בסימן, לא רק במסגרת
                          child: _color == p.value
                              ? const Icon(
                                  LucideIcons.check,
                                  color: Colors.black,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              label('מדבקה ליומן'),
              Text(
                'לאירועים ביומן שאין להם מדבקה משלהם',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (_sticker != null) ...[
                    StickerImage(_sticker!, size: 36),
                    const SizedBox(width: 8),
                  ],
                  TextButton(
                    key: const ValueKey('cal-sticker'),
                    onPressed: () =>
                        setState(() => _stickersOpen = !_stickersOpen),
                    child: Text(_sticker == null ? 'בחירת מדבקה' : 'החלפה'),
                  ),
                  if (_sticker != null)
                    TextButton(
                      onPressed: () => setState(() => _sticker = null),
                      child: const Text('בלי מדבקה'),
                    ),
                ],
              ),
              if (_stickersOpen)
                StickerPicker(
                  selected: [if (_sticker != null) _sticker!],
                  onTap: (e) => setState(() {
                    _sticker = e;
                    _stickersOpen = false;
                  }),
                ),
              if (c == null) ...[
                label('איפה ליצור'),
                RadioGroup<CalendarHome>(
                  groupValue: _home,
                  onChanged: (v) => setState(() => _home = v ?? _home),
                  child: Column(
                    children: [
                      if (s.device.canCreate && s.device.connected)
                        const RadioListTile(
                          contentPadding: EdgeInsets.zero,
                          value: CalendarHome.iphone,
                          title: Text('באייפון (iCloud)'),
                          subtitle: Text('מופיע גם ביומן של אפל'),
                        ),
                      if (s.google.connected)
                        RadioListTile(
                          contentPadding: EdgeInsets.zero,
                          value: CalendarHome.google,
                          title: const Text('ב-Google'),
                          subtitle: Text(s.google.account ?? ''),
                        ),
                      const RadioListTile(
                        contentPadding: EdgeInsets.zero,
                        value: CalendarHome.calio,
                        title: Text('רק בקליאו'),
                      ),
                    ],
                  ),
                ),
              ] else if (c.provider != 'local') ...[
                label('איפה לשנות את השם והצבע'),
                if (canSource)
                  RadioGroup<bool>(
                    groupValue: _toSource,
                    onChanged: (v) => setState(() => _toSource = v ?? true),
                    child: Column(
                      children: [
                        RadioListTile(
                          key: const ValueKey('cal-to-source'),
                          contentPadding: EdgeInsets.zero,
                          value: true,
                          title: Text('גם ב$sourceName'),
                          subtitle: c.provider == 'google'
                              ? const Text('השם משתנה רק אצלך, לא אצל משתפים')
                              : null,
                        ),
                        const RadioListTile(
                          contentPadding: EdgeInsets.zero,
                          value: false,
                          title: Text('רק בקליאו'),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    'את היומן הזה אי אפשר לשנות במקור (חגים, ימי הולדת או מינוי) - השינוי נשמר בקליאו',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
              ],
              label('התראות'),
              DropdownButtonFormField<bool?>(
                key: const ValueKey('cal-notify'),
                initialValue: _notify,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(
                    value: null,
                    child: Text('לפי ההגדרה הכללית'),
                  ),
                  DropdownMenuItem(value: true, child: Text('להתריע')),
                  DropdownMenuItem(
                    value: false,
                    child: Text('בלי התראות מהיומן הזה'),
                  ),
                ],
                onChanged: (v) => setState(() => _notify = v),
              ),
              label('תזכורת קבועה'),
              Text(
                'לאירועים ביומן שאין להם תזכורת משלהם',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<int?>(
                key: const ValueKey('cal-alert'),
                initialValue: _alert,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: [
                  for (final (m, t) in _alertChoices)
                    DropdownMenuItem(value: m, child: Text(t)),
                ],
                onChanged: (v) => setState(() => _alert = v),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const ValueKey('cal-default'),
                contentPadding: EdgeInsets.zero,
                value: _isDefault,
                onChanged: (v) => setState(() => _isDefault = v),
                secondary: Icon(LucideIcons.star, color: scheme.primary),
                title: const Text('יומן ברירת המחדל'),
                subtitle: const Text('לאירועים חדשים'),
              ),
              if (c != null)
                OutlinedButton.icon(
                  key: const ValueKey('cal-solo'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () {
                    toggleSoloCalendar(s, c.id);
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(LucideIcons.eye),
                  label: Text(
                    soloCalendarId(s) == c.id
                        ? 'הצגת כל היומנים'
                        : 'הצגת רק היומן הזה',
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('cal-save'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: _busy ? null : _save,
                child: Text(c == null ? 'יצירה' : 'שמירה'),
              ),
              if (c != null && canDeleteCalendar(s, c)) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const ValueKey('cal-delete'),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.error,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(LucideIcons.trash2),
                  label: const Text('מחיקת היומן'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "רק היומן הזה": מציג רק את היומן ומכבה זמנית את השאר; שוב (או "הצגת הכול")
/// מחזיר את המצב הקודם.
String? soloCalendarId(AppServices s) => s.repo.setting('solo.id');

void toggleSoloCalendar(AppServices s, String id) {
  final repo = s.repo;
  final cur = repo.setting('solo.id');
  if (cur != null) {
    // שחזור
    final prev = repo.setting('solo.prev') ?? '';
    final on = prev.split(',').where((x) => x.isNotEmpty).toSet();
    for (final c in repo.calendars()) {
      if (c.provider == 'hebcal' || c.provider == 'birthdays') continue;
      repo.saveCalendar(c.copyWith(visible: on.contains(c.id)));
    }
    repo.removeSetting('solo.id');
    repo.removeSetting('solo.prev');
    if (cur == id) return;
  }
  final cals = repo.calendars().where(
        (c) => c.provider != 'hebcal' && c.provider != 'birthdays',
      );
  repo.setSetting(
    'solo.prev',
    [
      for (final c in cals)
        if (c.visible) c.id,
    ].join(','),
  );
  repo.setSetting('solo.id', id);
  for (final c in cals) {
    repo.saveCalendar(c.copyWith(visible: c.id == id));
  }
}
