import 'dart:io';

import '../../widgets/error_snack.dart';
import 'recurring_scope.dart';
import '../../widgets/time_wheel.dart';
import '../../widgets/date_picker_scale.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../domain/html_text.dart';
import '../../widgets/description_text.dart';
import 'checklist_section.dart';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart' show dangerColor;

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/quick_add.dart';
import '../../domain/recurrence.dart';
import '../../domain/templates.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';
import '../../integrations/links.dart';
import '../../domain/text_actions.dart';
import '../../integrations/location.dart';
import '../../widgets/place_field.dart';
import '../../integrations/privacy_lock.dart';
import '../../integrations/share.dart';
import '../../data/repositories.dart';
import '../../widgets/event_map.dart';
import 'attachments_section.dart';
import 'categories_ui.dart';
import 'illustrations.dart' show themeFor;
import 'stickers.dart';

/// יצירה ועריכה של אירוע. יצירה מהירה: כותרת בלבד ושמירה.
class EventEditorPage extends StatefulWidget {
  final CalEvent? existing;
  final CivilDate? initialDate;
  final DateTime? initialStart;

  /// סוף שנבחר בגרירה בציר השעות.
  final DateTime? initialEnd;

  /// פעולה מיד בפתיחה ('dup' / 'delete') - מסרגל הפעולות של מסך הצפייה.
  final String? initialAction;
  const EventEditorPage({
    super.key,
    this.existing,
    this.initialDate,
    this.initialStart,
    this.initialEnd,
    this.initialAction,
  });

  @override
  State<EventEditorPage> createState() => _EventEditorPageState();
}

class _EventEditorPageState extends State<EventEditorPage> {
  /// אירועים אחרים באותן שעות (לא כל-היום, ביומנים גלויים).
  List<CalEvent> _overlaps() {
    if (_allDay || !_end.isAfter(_start)) return const [];
    final services = CalioScope.of(context);
    final base = widget.existing;
    final s = _start.toUtc(), e = _end.toUtc();
    return services.repo
        .eventsInRange(
          CivilDate.fromDateTime(_start),
          CivilDate.fromDateTime(_end).addDays(1),
        )
        .where(
          (o) =>
              !o.allDay &&
              o.id != base?.id &&
              (o.seriesId ?? o.id) != (base?.seriesId ?? base?.id) &&
              (services.repo.calendar(o.calendarId)?.visible ?? true) &&
              o.startUtc!.isBefore(e) &&
              o.endUtc!.isAfter(s),
        )
        .toList();
  }

  /// אזהרת חפיפה מתחת לשעות - מתעדכנת עם כל שינוי שעה.
  Widget _overlapBanner(BuildContext context) {
    final others = _overlaps();
    if (others.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final warn = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF2C14E)
        : const Color(0xFF8A5A00);
    final list = others
        .take(2)
        .map(
          (o) =>
              '${o.title} ${hhmm(o.startUtc!.toLocal())}-${hhmm(o.endUtc!.toLocal())}',
        )
        .join(', ');
    final more = others.length > 2 ? ' ועוד ${others.length - 2}' : '';
    final text = 'באותה שעה: $list$more';
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Semantics(
        liveRegion: true,
        container: true,
        label: 'אזהרה: $text',
        child: ExcludeSemantics(
          child: Container(
            key: const ValueKey('overlap-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: warn.withValues(alpha: 0.14),
              border: Border.all(color: warn.withValues(alpha: 0.6)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.triangleAlert, size: 18, color: warn),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(text, style: TextStyle(color: scheme.onSurface)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  late final TextEditingController _title;
  // הוספה מהירה: זמן שזוהה בכותרת (רק באירוע חדש, עד שמשנים תאריך/שעה ידנית)
  QuickAddResult? _quick;
  bool _manualTime = false;
  late final TextEditingController _location;

  /// תזכורות לפי מקום ("כשאגיע אל" / "כשאצא מ").
  List<GeoReminder> _geo = [];
  bool _geoLoaded = false;
  bool _geoHadAny = false;
  Place? _pickedPlace;

  /// המיקום כפי שנשמר באירוע (למפה בעורך בלי חיפוש בכל הקשה).
  late final String _savedLocation = widget.existing?.location?.trim() ?? '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_geoLoaded) return;
    _geoLoaded = true;
    final e = widget.existing;
    final services = CalioScope.of(context);
    // אירוע חדש: יומן ברירת המחדל מההגדרות (למשל "Calio" ב-iCloud)
    if (e == null && _calendarId == 'local-personal') {
      final def = services.settings.defaultCalendarId;
      if (def != null && (services.repo.calendar(def)?.writable ?? false)) {
        _calendarId = def;
      }
    }
    if (e == null && _reminders.isEmpty) {
      _reminders.addAll(
        _allDay
            ? services.settings.defaultAllDayReminders
            : services.settings.defaultReminders,
      );
    }
    // אירוע חוזר מיומן האייפון: החזרה מוצגת בעורך ואפשר לשנות אותה
    if (e != null && e.rrule == null) {
      _devRuleOrig = DeviceCalendarService.ruleOf(services.repo, e);
      if (Recurrence.decode(_devRuleOrig) case final rec?) {
        _repeat = rec.freq;
        _until = rec.until;
        _interval = rec.interval;
        _count = rec.count;
        _byDays = {...rec.byDays};
        _monthMode = rec.monthlyMode;
        _months = {...rec.months};
      }
    }
    if (e != null) {
      _autoTravel = services.repo.setting(
        'autotravel:${CalioRepository.metaKey(e)}',
      );
      if (_autoTravel == '') _autoTravel = null;
      _urgent =
          services.repo.setting('urgent:${CalioRepository.metaKey(e)}') == '1';
      _pause =
          services.repo.setting('pause:${CalioRepository.metaKey(e)}') == '1';
    }
    if (e != null) {
      _geo = GeoReminders.load(
        CalioScope.of(context).repo,
        CalioRepository.metaKey(e),
      );
      _geoHadAny = _geo.isNotEmpty;
    }
  }

  late final TextEditingController _description;
  String? _descHtml;
  late bool _allDay;
  late DateTime _start; // מקומי
  late DateTime _end;
  late String _calendarId;
  int? _color;
  RepeatFreq? _repeat;

  /// חוק החזרה המקורי של אירוע מיומן האייפון (לזיהוי שינוי)
  String? _devRuleOrig;

  /// שמירה באירוע חוזר מיומן האייפון: גם במופעים הבאים
  /// יומן האייפון, אירוע חוזר: 'one' / 'next' / 'all'
  String _devSpan = 'one';
  CivilDate? _until;
  int _interval = 1;
  bool _repeatFromTitle = false;
  int? _count;
  Set<int> _byDays = {};
  MonthlyMode _monthMode = MonthlyMode.day;
  Set<int> _months = {};
  final Set<int> _reminders = {};

  /// המשתמש שינה תזכורות (אחרת באירוע חדש מתחלפות ברירות המחדל עם "כל היום").
  bool _remindersTouched = false;

  /// התראה בולטת ("רגיש לזמן") לאירוע הזה.
  bool _urgent = false;

  /// לא להתריע בשבת ובחג (לאירוע הזה).
  bool _pause = false;
  String? _sticker;
  bool _countdown = false;
  bool _tentative = false;
  bool _private = false;
  List<Attendee> _att = [];
  final _newAttendee = TextEditingController();

  /// "עוד אפשרויות": סגור באירוע חדש, פתוח בעריכה.
  late bool _moreOpen = !_isNew;
  bool _templateUsed = false;
  List<String> _cats = [];
  late final TextEditingController _meeting;
  int? _travel;

  /// זמן נסיעה אוטומטי לפי Apple Maps: car / transit / walk (null = ידני)
  String? _autoTravel;
  bool _etaBusy = false;
  bool _createMeet = false;
  String? _error;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    if (widget.initialAction case final a?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _more(a);
      });
    }
    final e = widget.existing;
    _title = TextEditingController(text: e?.title ?? '');
    _location = TextEditingController(text: e?.location ?? '');
    // תיאור עם HTML (מ-Google): עריכה כטקסט רגיל; אם לא שונה - המקור נשמר
    _descHtml = e?.description != null && looksLikeHtml(e!.description!)
        ? e.description
        : null;
    _description = TextEditingController(
      text: _descHtml != null ? htmlToPlain(_descHtml!) : e?.description ?? '',
    );
    _allDay = e?.allDay ?? false;
    _color = e?.color;
    final rec = Recurrence.decode(e?.rrule);
    _repeat = rec?.freq;
    _until = rec?.until;
    _interval = rec?.interval ?? 1;
    _count = rec?.count;
    _byDays = {...?rec?.byDays};
    _monthMode = rec?.monthlyMode ?? MonthlyMode.day;
    _months = {...?rec?.months};
    _reminders.addAll(e?.reminders ?? const []);
    _sticker = e?.sticker;
    _countdown = e?.countdown ?? false;
    _tentative = e?.tentative ?? false;
    _private = e?.isPrivate ?? false;
    _att = [...?e?.attendees];
    _cats = [...?e?.categories];
    _meeting = TextEditingController(
      text: e?.meetingUrl == createMeetMarker ? '' : (e?.meetingUrl ?? ''),
    );
    _travel = e?.travelMinutes;
    _calendarId = e?.calendarId ?? 'local-personal';
    if (e != null && e.allDay) {
      _start = e.startDate!.toLocalDateTime().add(const Duration(hours: 9));
      _end = e.endDateExclusive!
          .addDays(-1)
          .toLocalDateTime()
          .add(const Duration(hours: 10));
    } else if (e != null) {
      _start = e.startUtc!.toLocal();
      _end = e.endUtc!.toLocal();
    } else if (widget.initialStart != null) {
      _start = widget.initialStart!;
      _end = widget.initialEnd ?? _start.add(const Duration(hours: 1));
    } else {
      final d = widget.initialDate ?? CivilDate.fromDateTime(DateTime.now());
      final now = DateTime.now();
      final hour =
          (d == CivilDate.fromDateTime(now)) ? (now.hour + 1).clamp(0, 23) : 9;
      _start = DateTime(d.year, d.month, d.day, hour);
      _end = _start.add(const Duration(hours: 1));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _meeting.dispose();
    _description.dispose();
    _newAttendee.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _onTitleChanged(String v) {
    if (!_isNew || _manualTime) return;
    final q = QuickAdd.parse(v, CivilDate.fromDateTime(DateTime.now()));
    setState(() {
      _quick = q.found ? q : null;
      // החזרה נכנסה מהכותרת ונמחקה ממנה - יוצאת גם מהאירוע
      if (_repeatFromTitle && q.repeat == null) {
        _repeat = null;
        _repeatFromTitle = false;
      }
      if (!q.found) return;
      // "כל יום שני" וכו' - החזרה נכנסת לאירוע
      if (q.repeat case final r?) {
        _repeatFromTitle = true;
        _repeat = r.freq;
        _interval = r.interval;
        _byDays = {...r.byDays};
        _monthMode = MonthlyMode.day;
        _months = {};
      }
      final d = q.date ?? CivilDate.fromDateTime(_start);
      if (q.hasTime) {
        _allDay = false;
        _start = DateTime(d.year, d.month, d.day, q.hour!, q.minute ?? 0);
        _end = _start.add(Duration(minutes: q.durationMinutes ?? 60));
      } else {
        final dur = _end.difference(_start);
        _start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute);
        _end = _start.add(dur);
      }
    });
  }

  Future<void> _pickDate({required bool start}) async {
    _manualTime = true;
    final current = start ? _start : _end;
    final d = await showDatePicker(
      builder: datePickerScale,
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      helpText: start ? 'תאריך התחלה' : 'תאריך סיום',
    );
    if (d == null) return;
    setState(() {
      if (start) {
        final dur = _end.difference(_start);
        _start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute);
        _end = _start.add(dur);
      } else {
        _end = DateTime(d.year, d.month, d.day, _end.hour, _end.minute);
      }
    });
  }

  Future<void> _pickTime({required bool start}) async {
    _manualTime = true;
    final current = start ? _start : _end;
    final t = await pickTime(
      context,
      initial: TimeOfDay.fromDateTime(current),
      title: start ? 'שעת התחלה' : 'שעת סיום',
    );
    if (t == null) return;
    setState(() {
      if (start) {
        final dur = _end.difference(_start);
        _start = DateTime(
          _start.year,
          _start.month,
          _start.day,
          t.hour,
          t.minute,
        );
        _end = _start.add(dur);
      } else {
        _end = DateTime(_end.year, _end.month, _end.day, t.hour, t.minute);
      }
    });
  }

  void _save() {
    // אירוע פרטי חדש לא נשמר ביומני האייפון/Google (שם אין נעילה) - ביומן האישי
    if (_private && _isNew && _remote(_calendarId) != null) {
      _calendarId = 'local-personal';
    }
    // בהוספה מהירה - הכותרת בלי מילות הזמן
    final title = (_quick != null &&
                !_manualTime &&
                CalioScope.of(context).settings.removeTimesFromTitle
            ? _quick!.title
            : _title.text)
        .trim();
    if (title.isEmpty) {
      setState(() => _error = 'נא להזין כותרת');
      return;
    }
    final startD = CivilDate.fromDateTime(_start);
    final endD = CivilDate.fromDateTime(_end);
    if (_allDay ? endD.isBefore(startD) : _end.isBefore(_start)) {
      setState(() => _error = 'הסיום לפני ההתחלה');
      return;
    }
    final loc = _location.text.trim().isEmpty ? null : _location.text.trim();
    final desc = _descHtml != null &&
            _description.text.trim() == htmlToPlain(_descHtml!)
        ? _descHtml
        : (_description.text.trim().isEmpty ? null : _description.text.trim());
    final base = widget.existing;
    final CalEvent e;
    if (_allDay) {
      e = base == null
          ? CalEvent.allDayEvent(
              calendarId: _calendarId,
              title: title,
              start: startD,
              endExclusive: endD.addDays(1),
              location: loc,
              description: desc,
              color: _color,
            )
          : base.copyWith(
              calendarId: _calendarId,
              title: title,
              allDay: true,
              startDate: startD,
              endDateExclusive: endD.addDays(1),
              location: loc,
              description: desc,
              color: _color,
              clearColor: _color == null,
            );
    } else {
      e = base == null
          ? CalEvent.timed(
              calendarId: _calendarId,
              title: title,
              start: _start,
              end: _end,
              location: loc,
              description: desc,
              color: _color,
            )
          : base.copyWith(
              calendarId: _calendarId,
              title: title,
              allDay: false,
              startUtc: _start.toUtc(),
              endUtc: _end.toUtc(),
              location: loc,
              description: desc,
              color: _color,
              clearColor: _color == null,
            );
    }
    final local = _remote(_calendarId) == null;
    final withExtras = e.copyWith(
      rrule: local && _repeat != null
          ? Recurrence(
              _repeat!,
              interval: _interval,
              until: _until,
              count: _until == null ? _count : null,
              byDays: _repeat == RepeatFreq.weekly ? _byDays : const {},
              monthlyMode: _monthMode,
              months: _months,
            ).encode()
          : null,
      clearRrule: !local || _repeat == null,
      reminders: (_reminders.toList()..sort()),
      sticker: _sticker,
      clearSticker: _sticker == null,
      countdown: _countdown,
      tentative: _tentative,
      categories: _cats,
      isPrivate: _private,
      attendees: _att,
      meetingUrl: _createMeet
          ? createMeetMarker
          : (_meeting.text.trim().isEmpty ? null : _meeting.text.trim()),
      clearMeetingUrl: !_createMeet && _meeting.text.trim().isEmpty,
      travelMinutes: local ? _travel : null,
      clearTravel: !local || _travel == null,
    );
    // חפיפה עם אירוע אחר מוצגת כבר בעורך (מתחת לשעות) - בלי חלון נוסף בשמירה
    if (base?.seriesId != null) {
      _saveOccurrence(withExtras, base!, startD);
      return;
    }
    if (_remote(_calendarId) == DeviceCalendarService.provider) {
      if (_repeat == RepeatFreq.hebrewMonthly ||
          _repeat == RepeatFreq.hebrewYearly) {
        setState(
          () => _error =
              'חזרה לפי התאריך העברי אפשרית רק ביומן של Calio - בחר יומן אחר או חזרה רגילה',
        );
        return;
      }
      // אירוע חוזר מהאייפון בלי שינוי בחזרה: רק המופע הזה או גם הבאים
      if (_devRuleOrig != null && _devRule() == _devRuleOrig) {
        askRecurringScope(
          context,
          save: true,
          subtitle: _scopeSubtitle(base),
        ).then((span) {
          if (span == null || !mounted) return;
          _devSpan = span;
          _persist(withExtras, base, startD);
        });
        return;
      }
    }
    _persist(withExtras, base, startD);
  }

  /// החזרה שנבחרה בעורך, בפורמט של Calio ('' = בלי חזרה).
  String _devRule() => _repeat == null
      ? ''
      : Recurrence(
          _repeat!,
          interval: _interval,
          until: _until,
          count: _until == null ? _count : null,
          byDays: _repeat == RepeatFreq.weekly ? _byDays : const {},
          monthlyMode: _monthMode,
          months: _months,
        ).encode();

  /// שורת המשנה בחלון "אירוע חוזר": הכותרת והתאריך של המופע.
  String _scopeSubtitle(CalEvent? e) {
    final d = e?.occurrenceDate ?? CivilDate.fromDateTime(_start);
    return '${_title.text.trim()} · ${dayLongHe(d)}';
  }

  /// עריכת מופע של אירוע חוזר: רק המופע הזה או כל הסדרה.
  Future<void> _saveOccurrence(
    CalEvent edited,
    CalEvent occ,
    CivilDate startD,
  ) async {
    final services = CalioScope.of(context);
    final navigator = Navigator.of(context);
    final scope = await askRecurringScope(
      context,
      save: true,
      subtitle: _scopeSubtitle(occ),
    );
    if (scope == null) return;
    final series = services.repo.event(occ.seriesId!);
    if (series == null) return;
    if (scope == 'one') {
      services.repo.skipOccurrence(series.id, occ.occurrenceDate);
      services.repo.saveEvent(_detached(edited.copyWith(clearRrule: true)));
    } else if (scope == 'next') {
      // הסדרה הישנה נגמרת יום לפני; סדרה חדשה מתחילה מהמופע הזה עם השינויים.
      // חזרה עם מספר פעמים: רק מה שנשאר
      final d = occ.occurrenceDate;
      var rrule = edited.rrule;
      final rec = Recurrence.decode(rrule);
      if (rec?.count != null && edited.rrule == series.rrule) {
        final done = rec!
            .occurrences(series.occurrenceDate, series.occurrenceDate, d)
            .length;
        rrule = rec.withEnd(count: (rec.count! - done).clamp(1, 9999)).encode();
      }
      services.repo.endSeriesBefore(series.id, d);
      services.repo.saveEvent(_detached(edited.copyWith(rrule: rrule)));
    } else {
      // הזזה יחסית: אותו הפרש בין המופע המקורי לערוך מוחל על הסדרה
      final CalEvent updated;
      if (edited.allDay) {
        final delta = edited.startDate!.fixed - occ.startDate!.fixed;
        final span = edited.endDateExclusive!.fixed - edited.startDate!.fixed;
        final ns = (series.allDay ? series.startDate! : series.occurrenceDate)
            .addDays(delta);
        updated = series.copyWith(
          allDay: true,
          startDate: ns,
          endDateExclusive: ns.addDays(span),
        );
      } else {
        final delta = edited.startUtc!.difference(occ.startUtc!);
        final dur = edited.endUtc!.difference(edited.startUtc!);
        final base = series.allDay
            ? series.startDate!.toLocalDateTime().toUtc()
            : series.startUtc!;
        updated = series.copyWith(
          allDay: false,
          startUtc: base.add(delta),
          endUtc: base.add(delta).add(dur),
        );
      }
      services.repo.saveEvent(
        updated.copyWith(
          title: edited.title,
          description: edited.description,
          location: edited.location,
          calendarId: edited.calendarId,
          color: edited.color,
          clearColor: edited.color == null,
          rrule: edited.rrule,
          clearRrule: edited.rrule == null,
          reminders: edited.reminders,
          sticker: edited.sticker,
          clearSticker: edited.sticker == null,
          countdown: edited.countdown,
          tentative: edited.tentative,
          categories: edited.categories,
          isPrivate: edited.isPrivate,
          meetingUrl: edited.meetingUrl,
          clearMeetingUrl: edited.meetingUrl == null,
          travelMinutes: edited.travelMinutes,
          clearTravel: edited.travelMinutes == null,
        ),
      );
    }
    services.calendar.select(startD);
    navigator.pop();
  }

  /// גיליון שמתעדכן יחד עם העורך (כל setState של העורך מרענן אותו).
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  Future<void> _sheet(String title, Widget Function(BuildContext) body) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (c, _, __) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                16 + MediaQuery.viewInsetsOf(c).bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: Theme.of(c).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    body(c),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('סיום'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  String _remindersText() {
    final parts = [
      for (final m in (_reminders.toList()..sort()))
        _reminderLabel(m, _allDay, start: _start),
      for (final g in _geo) g.label,
    ];
    if (parts.isEmpty) return 'בלי תזכורת';
    return parts.join(', ') + (_pause ? ' · לא בשבת ובחג' : '');
  }

  String _repeatSummary() {
    if (_repeat == null) return 'ללא';
    final r = Recurrence(
      _repeat!,
      interval: _interval,
      until: _until,
      count: _until == null ? _count : null,
      byDays: _repeat == RepeatFreq.weekly ? _byDays : const {},
      monthlyMode: _monthMode,
      months: _months,
    );
    return r.describe(CivilDate.fromDateTime(_start));
  }

  /// קיצורי החזרה לפי תאריך ההתחלה (כמו בסמסונג), ואחריהם "מותאם אישית".
  List<(String, Recurrence?)> _repeatPresets(CivilDate d) => [
        ('none', null),
        ('daily', const Recurrence(RepeatFreq.daily)),
        ('weekly', Recurrence(RepeatFreq.weekly, byDays: {d.weekday})),
        // כמו באייפון: "כל שבועיים" כקיצור (חוג, משמרות, משכורת)
        (
          'biweekly',
          Recurrence(RepeatFreq.weekly, interval: 2, byDays: {d.weekday}),
        ),
        (
          'weekdays',
          const Recurrence(RepeatFreq.weekly, byDays: {0, 1, 2, 3, 4})
        ),
        ('weekend', const Recurrence(RepeatFreq.weekly, byDays: {5, 6})),
        ('monthly', const Recurrence(RepeatFreq.monthly)),
        (
          'monthly-nth',
          const Recurrence(RepeatFreq.monthly,
              monthlyMode: MonthlyMode.nthWeekday),
        ),
        ('yearly', const Recurrence(RepeatFreq.yearly)),
        ('hebrew-monthly', const Recurrence(RepeatFreq.hebrewMonthly)),
        ('hebrew-yearly', const Recurrence(RepeatFreq.hebrewYearly)),
      ];

  Recurrence? _currentRepeat() => _repeat == null
      ? null
      : Recurrence(
          _repeat!,
          interval: _interval,
          until: _until,
          count: _until == null ? _count : null,
          byDays: _repeat == RepeatFreq.weekly ? _byDays : const {},
          monthlyMode: _monthMode,
          months: _repeat == RepeatFreq.monthly ? _months : const {},
        );

  /// מזהה הקיצור שמתאים לחזרה הנוכחית, או null (= מותאם אישית).
  String? _matchingPreset(CivilDate d) {
    final cur = _currentRepeat()?.withEnd().encode();
    for (final (id, r) in _repeatPresets(d)) {
      final enc = r?.withEnd().encode();
      if (enc == cur) return id;
      // שבועי בלי ימים = היום של תאריך ההתחלה
      if (id == 'weekly' &&
          cur != null &&
          _repeat == RepeatFreq.weekly &&
          _byDays.isEmpty &&
          _interval == 1) return id;
    }
    return null;
  }

  bool _customOpen = false;

  Future<void> _openRepeatSheet() {
    _repeatFromTitle = false; // נבחרה ידנית - הכותרת כבר לא קובעת אותה
    final d0 = CivilDate.fromDateTime(_start);
    _customOpen = _repeat != null && _matchingPreset(d0) == null;
    return _sheet('חזרה', (context) {
      final startD = CivilDate.fromDateTime(_start);
      final scheme = Theme.of(context).colorScheme;
      final selected = _customOpen ? null : _matchingPreset(startD);
      Widget tile(String id, String label, VoidCallback onTap, bool on) =>
          ListTile(
            key: ValueKey('repeat-$id'),
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            selected: on,
            trailing:
                on ? Icon(LucideIcons.check, color: scheme.primary) : null,
            onTap: onTap,
          );
      final cur = _currentRepeat();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (id, r) in _repeatPresets(startD))
            tile(
              id,
              r == null ? 'ללא חזרה' : r.describe(startD),
              () => setState(() {
                _customOpen = false;
                _repeat = r?.freq;
                _interval = r?.interval ?? 1;
                _byDays = {...?r?.byDays};
                _monthMode = r?.monthlyMode ?? MonthlyMode.day;
                _months = {};
              }),
              selected == id,
            ),
          const Divider(),
          ListTile(
            key: const ValueKey('repeat-custom'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.slidersHorizontal, color: scheme.primary),
            title: Text('מותאם אישית', style: TextStyle(color: scheme.primary)),
            selected: _customOpen,
            trailing: _customOpen
                ? Icon(LucideIcons.check, color: scheme.primary)
                : null,
            onTap: () => setState(() {
              _customOpen = true;
              _repeat ??= RepeatFreq.weekly;
            }),
          ),
          if (_customOpen) ...[
            Text('תדירות', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (f, l) in const [
                  (RepeatFreq.daily, 'יומי'),
                  (RepeatFreq.weekly, 'שבועי'),
                  (RepeatFreq.monthly, 'חודשי'),
                  (RepeatFreq.yearly, 'שנתי'),
                  (RepeatFreq.hebrewMonthly, 'חודשי עברי'),
                  (RepeatFreq.hebrewYearly, 'שנתי עברי'),
                ])
                  ChoiceChip(
                    key: ValueKey('freq-${f.name}'),
                    label: Text(l),
                    selected: _repeat == f,
                    onSelected: (_) => setState(() {
                      _repeat = f;
                      _interval = 1;
                      if (f != RepeatFreq.monthly && f != RepeatFreq.yearly) {
                        _monthMode = MonthlyMode.day;
                      }
                    }),
                  ),
              ],
            ),
            _repeatDetails(context),
          ],
          if (_repeat != null) ...[
            const Divider(),
            Text('משך', style: Theme.of(context).textTheme.labelLarge),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                _until == null ? 'ללא תאריך סיום' : 'עד ${dayLongHe(_until!)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_until != null)
                    IconButton(
                      tooltip: 'בלי סיום',
                      icon: const Icon(LucideIcons.x),
                      onPressed: () => setState(() => _until = null),
                    ),
                  IconButton(
                    tooltip: 'בחירת תאריך סיום',
                    icon: const Icon(LucideIcons.calendarX),
                    onPressed: () async {
                      final d = await showDatePicker(
                        builder: datePickerScale,
                        context: context,
                        initialDate: (_until ??
                                CivilDate.fromDateTime(_start).addDays(30))
                            .toLocalDateTime(),
                        firstDate: _start,
                        lastDate: DateTime(2200),
                      );
                      if (d != null)
                        setState(() => _until = CivilDate.fromDateTime(d));
                    },
                  ),
                ],
              ),
            ),
            if (_until == null) _countRow(),
          ],
          if (cur != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  cur.sentence(startD),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
        ],
      );
    });
  }

  /// תזכורת מותאמת: "X דקות/שעות/ימים/שבועות לפני", או "N ימים לפני בשעה".
  Future<void> _addCustomReminder() async {
    var exact = _allDay;
    var amount = 1;
    var unit = 60; // דקות ביחידה
    var days = 1;
    var time = const TimeOfDay(hour: 20, minute: 0);
    final m = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          // טקסט גדול / מקלדת: התוכן נגלל ולא נחתך
          scrollable: true,
          title: const Text('תזכורת מותאמת'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_allDay)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('לפני האירוע')),
                    ButtonSegment(value: true, label: Text('בשעה מסוימת')),
                  ],
                  selected: {exact},
                  onSelectionChanged: (v) => set(() => exact = v.first),
                ),
              const SizedBox(height: 12),
              if (!exact)
                Row(
                  children: [
                    SizedBox(
                      width: 72,
                      child: DropdownButtonFormField<int>(
                        initialValue: amount,
                        decoration: const InputDecoration(labelText: 'כמה'),
                        items: [
                          for (var i = 1; i <= 60; i++)
                            DropdownMenuItem(value: i, child: Text('$i')),
                        ],
                        onChanged: (v) => set(() => amount = v ?? amount),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: unit,
                        decoration: const InputDecoration(labelText: 'יחידה'),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('דקות')),
                          DropdownMenuItem(value: 60, child: Text('שעות')),
                          DropdownMenuItem(value: 1440, child: Text('ימים')),
                          DropdownMenuItem(value: 10080, child: Text('שבועות')),
                        ],
                        onChanged: (v) => set(() => unit = v ?? unit),
                      ),
                    ),
                  ],
                )
              else ...[
                DropdownButtonFormField<int>(
                  initialValue: days,
                  decoration: const InputDecoration(labelText: 'מתי'),
                  items: [
                    for (var d = 0; d <= 14; d++)
                      DropdownMenuItem(value: d, child: Text(_daysBefore(d))),
                  ],
                  onChanged: (v) => set(() => days = v ?? days),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.clock),
                  title: Text('בשעה ${_hm(time.hour * 60 + time.minute)}'),
                  onTap: () async {
                    final t = await pickTime(c, initial: time);
                    if (t != null) set(() => time = t);
                  },
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('ביטול'),
            ),
            FilledButton(
              onPressed: () {
                if (!exact) return Navigator.pop(c, amount * unit);
                final atMin = time.hour * 60 + time.minute;
                if (_allDay) {
                  // יחסית ל-9:00 ביום האירוע
                  return Navigator.pop(c, 9 * 60 - (atMin - days * 1440));
                }
                final day = DateTime(
                  _start.year,
                  _start.month,
                  _start.day,
                ).subtract(Duration(days: days));
                final at = day.add(Duration(minutes: atMin));
                final before = _start.difference(at).inMinutes;
                if (before < 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('השעה הזו אחרי תחילת האירוע')),
                  );
                  return;
                }
                Navigator.pop(c, before);
              },
              child: const Text('הוספה'),
            ),
          ],
        ),
      ),
    );
    if (m == null) return;
    setState(() {
      _remindersTouched = true;
      _reminders.add(m);
    });
  }

  Future<void> _openRemindersSheet() => _sheet('תזכורות', (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in {
              ...(_allDay
                  ? const [0, 1440, 2880, 10080]
                  : const [0, 5, 10, 15, 30, 60, 120, 1440]),
              ..._reminders,
            }.toList()
              ..sort())
              CheckboxListTile(
                key: ValueKey('reminder-$m'),
                contentPadding: EdgeInsets.zero,
                title: Text(_reminderLabel(m, _allDay, start: _start)),
                value: _reminders.contains(m),
                onChanged: (v) => setState(() {
                  _remindersTouched = true;
                  v == true ? _reminders.add(m) : _reminders.remove(m);
                }),
              ),
            ListTile(
              key: const ValueKey('custom-reminder'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                LucideIcons.plus,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                'תזכורת מותאמת...',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
              onTap: _addCustomReminder,
            ),
            // התראה בולטת (באנדרואיד: דחופה). באייפון שמותקן ב-Sideloadly
            // "רגיש לזמן" לא זמין בחשבון חינמי - שם דרך מצב ריכוז (בהגדרות).
            if (!Platform.isIOS)
              SwitchListTile(
                key: const ValueKey('urgent-alert'),
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(LucideIcons.bellRing),
                title: const Text('התראה בולטת'),
                subtitle: const Text('מגיעה גם במצב ריכוז (רגיש לזמן)'),
                value: _urgent,
                onChanged: (v) => setState(() => _urgent = v),
              ),
            // השהיית התראה (כמו בסמסונג): לא בשבתות ובחגים, לאירוע הזה
            SwitchListTile(
              key: const ValueKey('pause-holy'),
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(LucideIcons.bellOff),
              title: const Text('לא להתריע בשבת ובחג'),
              subtitle: const Text('למשל תזכורת יומית שלא צריך בשבת'),
              value: _pause,
              onChanged: (v) => setState(() => _pause = v),
            ),
            const Divider(),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'לפי מקום',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            for (final g in _geo)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.mapPin),
                title: Text(g.label),
                trailing: IconButton(
                  tooltip: 'הסרה',
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => setState(() => _geo.remove(g)),
                ),
              ),
            ListTile(
              key: const ValueKey('add-geo'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                LucideIcons.plus,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                'תזכורת כשאגיע למקום או אצא ממנו',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
              onTap: _addGeo,
            ),
          ],
        );
      });

  /// הוספת תזכורת לפי מקום: מקום, הגעה/יציאה, רדיוס.
  Future<void> _addGeo() async {
    final repo = CalioScope.of(context).repo;
    final ctrl = TextEditingController(text: _location.text);
    Place? place = _pickedPlace;
    if (place == null && _location.text.trim().isNotEmpty) {
      final c = repo.setting('geo:${_location.text.trim()}');
      if (c != null && !c.startsWith('-')) {
        final p = c.split(',');
        place = Place(
          _location.text.trim(),
          '',
          double.parse(p[0]),
          double.parse(p[1]),
        );
      }
    }
    var enter = true;
    var radius = 200;
    final added = await showModalBottomSheet<GeoReminder>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.viewInsetsOf(c).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'תזכורת לפי מקום',
                    style: Theme.of(c).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  PlaceField(
                    controller: ctrl,
                    onPicked: (p) => set(() => place = p),
                  ),
                  if (place == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'בחר מקום מהרשימה או "המיקום הנוכחי"',
                        style: TextStyle(
                          color: Theme.of(c).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: true, label: Text('כשאגיע')),
                      ButtonSegment(value: false, label: Text('כשאצא')),
                    ],
                    selected: {enter},
                    onSelectionChanged: (v) => set(() => enter = v.first),
                  ),
                  const SizedBox(height: 12),
                  Text('רדיוס', style: Theme.of(c).textTheme.labelLarge),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final r in const [100, 200, 500, 1000])
                        ChoiceChip(
                          label: Text(r >= 1000 ? '1 ק״מ' : '$r מ׳'),
                          selected: radius == r,
                          onSelected: (_) => set(() => radius = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'האייפון ישאל פעם אחת על הרשאת מיקום "תמיד" - כדי להזכיר גם כשהאפליקציה סגורה.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(c).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: place == null
                        ? null
                        : () => Navigator.pop(
                              c,
                              GeoReminder(
                                place!.name,
                                place!.lat,
                                place!.lon,
                                radius: radius,
                                onEnter: enter,
                              ),
                            ),
                    child: const Text('הוספה'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('ביטול'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    ctrl.dispose();
    if (added != null) setState(() => _geo.add(added));
  }

  /// פרטי חזרה: ימים בשבוע, סוג חזרה חודשית, חודשים, כל כמה.
  Widget _repeatDetails(BuildContext context) {
    final startD = CivilDate.fromDateTime(_start);
    final scheme = Theme.of(context).colorScheme;
    final unit = switch (_repeat!) {
      RepeatFreq.daily => 'ימים',
      RepeatFreq.weekly => 'שבועות',
      RepeatFreq.yearly || RepeatFreq.hebrewYearly => 'שנים',
      _ => 'חודשים',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        if (_repeat == RepeatFreq.weekly) ...[
          Text('בימים', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var d = 0; d < 7; d++)
                FilterChip(
                  key: ValueKey('byday-$d'),
                  label: Text(weekdayLettersHe[d]),
                  tooltip: 'יום ${weekdayNamesFull[d]}',
                  selected: _byDays.isEmpty
                      ? d == startD.weekday
                      : _byDays.contains(d),
                  selectedColor: scheme.primary.withValues(alpha: 0.14),
                  onSelected: (v) => setState(() {
                    if (_byDays.isEmpty) _byDays = {startD.weekday};
                    v ? _byDays.add(d) : _byDays.remove(d);
                    if (_byDays.isEmpty) _byDays = {startD.weekday};
                  }),
                ),
            ],
          ),
        ],
        if (_repeat == RepeatFreq.yearly)
          DropdownButtonFormField<MonthlyMode>(
            key: const ValueKey('yearly-mode'),
            isExpanded: true,
            initialValue: _monthMode,
            decoration: const InputDecoration(labelText: 'באיזה יום'),
            items: [
              for (final m in MonthlyMode.values)
                DropdownMenuItem(
                  value: m,
                  child: Text(Recurrence.yearlyLabel(m, startD)),
                ),
            ],
            onChanged: (v) => setState(() => _monthMode = v ?? _monthMode),
          ),
        if (_repeat == RepeatFreq.monthly) ...[
          DropdownButtonFormField<MonthlyMode>(
            key: const ValueKey('monthly-mode'),
            isExpanded: true,
            initialValue: _monthMode,
            decoration: const InputDecoration(labelText: 'באיזה יום'),
            items: [
              for (final m in MonthlyMode.values)
                DropdownMenuItem(
                  value: m,
                  child: Text(Recurrence.monthlyLabel(m, startD)),
                ),
            ],
            onChanged: (v) => setState(() => _monthMode = v ?? _monthMode),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('רק בחודשים מסוימים'),
            value: _months.isNotEmpty,
            onChanged: (v) => setState(() => _months = v ? {startD.month} : {}),
          ),
          if (_months.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var m = 1; m <= 12; m++)
                  FilterChip(
                    label: Text(monthNamesHeShort[m - 1]),
                    selected: _months.contains(m),
                    selectedColor: scheme.primary.withValues(alpha: 0.14),
                    onSelected: (v) => setState(() {
                      v ? _months.add(m) : _months.remove(m);
                      if (_months.isEmpty) _months = {startD.month};
                    }),
                  ),
              ],
            ),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_interval == 1 ? 'בכל פעם' : 'כל $_interval $unit'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'פחות',
                icon: const Icon(LucideIcons.minus),
                onPressed:
                    _interval > 1 ? () => setState(() => _interval--) : null,
              ),
              IconButton(
                tooltip: 'יותר',
                icon: const Icon(LucideIcons.plus),
                onPressed:
                    _interval < 30 ? () => setState(() => _interval++) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// משך: מספר פעמים (כשאין תאריך סיום).
  Widget _countRow() => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(_count == null ? 'בלי הגבלת פעמים' : '$_count פעמים'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'פחות פעמים',
              icon: const Icon(LucideIcons.minus),
              onPressed: _count == null
                  ? null
                  : () => setState(
                      () => _count = _count! <= 2 ? null : _count! - 1),
            ),
            IconButton(
              tooltip: 'הגבלת מספר פעמים',
              icon: const Icon(LucideIcons.plus),
              onPressed: () => setState(() => _count = (_count ?? 1) + 1),
            ),
          ],
        ),
      );

  Widget _lockedView(BuildContext context, CalEvent original) {
    Future<void> open() async {
      final navigator = Navigator.of(context);
      if (await CalioScope.of(context).privacy.unlock()) {
        navigator.pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => EventEditorPage(existing: original),
            fullscreenDialog: true,
          ),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'סגירה',
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(privateTitle),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.lock, size: 48),
              const SizedBox(height: 16),
              const Text(
                'האירוע הזה פרטי. הפרטים מוצגים רק אחרי זיהוי.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('unlock-private'),
                onPressed: open,
                icon: const Icon(Icons.face),
                label: const Text('הצגה (Face ID)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// אירוע מיומן לקריאה בלבד: מסך פרטים (כמו בסמסונג), לא עורך עם שדות נעולים.
  Widget _readOnlyView(BuildContext context) {
    final services = CalioScope.of(context);
    final e = widget.existing!;
    final cal = services.repo.calendar(e.calendarId);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sd =
        e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
    final ed = e.allDay
        ? e.endDateExclusive!.addDays(-1)
        : CivilDate.fromDateTime(e.endUtc!.toLocal());
    String day(CivilDate d) => services.settings.showHebrewDate
        ? '${dayLongHe(d)} · ${HebrewDate.fromCivil(d).format()}'
        : dayLongHe(d);
    final when = [
      day(sd),
      if (ed != sd) 'עד ${day(ed)}',
      if (e.allDay)
        'כל היום'
      else
        '${hhmm(e.startUtc!.toLocal())}-${hhmm(e.endUtc!.toLocal())}',
    ];
    Widget row(IconData icon, Widget child) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: scheme.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(child: child),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'סגירה',
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('פרטי אירוע'),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('event-more'),
            tooltip: 'עוד',
            icon: const Icon(LucideIcons.ellipsisVertical),
            onSelected: _more,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'text', child: Text('שיתוף (וואטסאפ ועוד)')),
              PopupMenuItem(
                value: 'ics',
                child: Text('שיתוף כקובץ יומן (ICS)'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(
              header: true,
              child: Text(e.title, style: theme.textTheme.headlineSmall),
            ),
            const SizedBox(height: 8),
            row(LucideIcons.calendarDays, Text(when.join('\n'))),
            if (cal != null)
              row(
                LucideIcons.calendar,
                Text(
                  '${cal.displayName} · לקריאה בלבד',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            if (e.location != null && e.location!.isNotEmpty)
              row(LucideIcons.mapPin, SelectableText(e.location!)),
            if (e.description != null && e.description!.trim().isNotEmpty)
              row(Icons.notes, DescriptionText(e.description!)),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              key: const ValueKey('duplicate-readonly'),
              onPressed: () => _more('dup'),
              icon: const Icon(Icons.copy),
              label: const Text('העתקה ליומן שלי (לעריכה)'),
            ),
          ],
        ),
      ),
    );
  }

  /// תבניות חכמות: אירוע קודם עם כותרת דומה - לחיצה ממלאת משך, מיקום, יומן,
  /// צבע, תזכורות וקטגוריות (התאריך נשאר).
  Widget _templates(BuildContext context) {
    final typed = (_quick != null &&
                !_manualTime &&
                CalioScope.of(context).settings.removeTimesFromTitle
            ? _quick!.title
            : _title.text)
        .trim();
    final list = CalioScope.of(context)
        .repo
        .similarEvents(typed)
        .where((e) => !e.isPrivate)
        .where((e) => e.title.trim() != typed || e.location != null)
        .toList();
    final saved = CalioScope.of(context)
        .settings
        .templates
        .where(
          (t) =>
              typed.isEmpty ||
              t.name.contains(typed) ||
              t.title.contains(typed),
        )
        .toList();
    if (list.isEmpty && saved.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in saved)
            ActionChip(
              avatar: Text(t.sticker ?? '⭐'),
              tooltip: 'תבנית שמורה',
              label: Text('${t.name} · ${t.timeLabel}'),
              onPressed: () => _applySaved(t),
            ),
          for (final e in list)
            ActionChip(
              avatar: const Icon(Icons.history, size: 16),
              tooltip: 'מילוי לפי אירוע קודם',
              label: Text(
                e.allDay
                    ? e.title
                    : '${e.title} · ${e.endUtc!.difference(e.startUtc!).inMinutes} דק׳',
              ),
              onPressed: () => _applyTemplate(e),
            ),
        ],
      ),
    );
  }

  void _applySaved(EventTemplate t) {
    setState(() {
      _templateUsed = true;
      _title.text = t.title;
      _quick = null;
      _manualTime = true;
      _allDay = t.allDay;
      final d = DateTime(_start.year, _start.month, _start.day);
      if (!t.allDay) {
        _start = d.add(Duration(minutes: t.startMinutes));
        _end = _start.add(Duration(minutes: t.durationMinutes));
      }
      if (t.location != null) _location.text = t.location!;
      if (t.calendarId != null &&
          (CalioScope.of(context).repo.calendar(t.calendarId!)?.writable ??
              false)) {
        _calendarId = t.calendarId!;
      }
      _color = t.color;
      _sticker = t.sticker;
      _reminders
        ..clear()
        ..addAll(t.reminders);
      _cats = [...t.categories];
    });
  }

  Future<void> _saveAsTemplate() async {
    final settings = CalioScope.of(context).settings;
    final name = TextEditingController(text: _title.text.trim());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('שמירה כתבנית'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'שם התבנית',
            hintText: 'למשל: משמרת בוקר',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('שמירה'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final t = EventTemplate(
      name: name.text.trim(),
      title: _title.text.trim().isEmpty ? name.text.trim() : _title.text.trim(),
      allDay: _allDay,
      startMinutes: _start.hour * 60 + _start.minute,
      durationMinutes: _end.difference(_start).inMinutes.clamp(5, 24 * 60),
      calendarId: _calendarId,
      color: _color,
      sticker: _sticker,
      location: _location.text.trim().isEmpty ? null : _location.text.trim(),
      reminders: [..._reminders],
      categories: [..._cats],
    );
    settings.update(
      (x) => x.templates = [...x.templates.where((o) => o.name != t.name), t],
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('התבנית "${t.name}" נשמרה')));
    }
  }

  void _applyTemplate(CalEvent t) {
    setState(() {
      _templateUsed = true;
      _moreOpen = true;
      _title.text = t.title;
      _quick = null;
      _manualTime = true;
      _allDay = t.allDay;
      if (!t.allDay) {
        _end = _start.add(t.endUtc!.difference(t.startUtc!));
      }
      if (t.location != null) _location.text = t.location!;
      if (t.description != null && _description.text.isEmpty) {
        _description.text = t.description!;
      }
      if (CalioScope.of(context).repo.calendar(t.calendarId)?.writable ??
          false) {
        _calendarId = t.calendarId;
      }
      _color = t.color;
      _sticker = t.sticker;
      _reminders
        ..clear()
        ..addAll(t.reminders);
      _cats = [...t.categories];
      _meeting.text =
          t.meetingUrl == createMeetMarker ? '' : (t.meetingUrl ?? '');
    });
  }

  String _catNames() {
    final all = {
      for (final c in CalioScope.of(context).repo.categories()) c.id: c.name,
    };
    return [
      for (final id in _cats)
        if (all[id] != null) all[id]!,
    ].join(', ');
  }

  /// אירוע חיצוני (Google / אייפון): "לא ודאי" וקטגוריות נשמרים מקומית.
  static void _remoteMeta(
    AppServices s,
    CalEvent e,
    CalEvent? base, {
    List<GeoReminder>? geo,
    bool? urgent,
    bool? pause,
  }) {
    var target =
        base != null && _remote(base.calendarId) == _remote(e.calendarId)
            ? s.repo.event(base.id)
            : null;
    if (target == null) {
      final d = e.allDay
          ? e.startDate!
          : CivilDate.fromDateTime(e.startUtc!.toLocal());
      for (final x in s.repo.eventsInRange(d, d.addDays(1))) {
        if (x.calendarId == e.calendarId &&
            x.title == e.title &&
            (e.allDay
                ? x.startDate == e.startDate
                : x.startUtc == e.startUtc)) {
          target = x;
          break;
        }
      }
    }
    if (target == null) return;
    // מדבקה: נשמרת ב-Calio (ליומן האייפון / Google אין שדה למדבקה)
    s.repo.setRemoteSticker(CalioRepository.metaKey(target), e.sticker);
    s.repo.setEventMeta(
      CalioRepository.metaKey(target),
      tentative: e.tentative,
      categories: e.categories,
      isPrivate: e.isPrivate,
    );
    if (geo != null) {
      GeoReminders.save(s.repo, CalioRepository.metaKey(target), geo, e.title);
    }
    if (urgent != null) {
      _saveUrgent(s, CalioRepository.metaKey(target), urgent, pause ?? false);
    }
  }

  static void _saveUrgent(
    AppServices s,
    String key,
    bool urgent, [
    bool pause = false,
  ]) {
    for (final (k, on) in [('urgent:$key', urgent), ('pause:$key', pause)]) {
      if (on) {
        s.repo.setSetting(k, '1');
      } else if (s.repo.setting(k) != null) {
        s.repo.setSetting(k, '0');
      }
    }
    s.reminders?.schedule();
  }

  /// אחרי כמה אירועים חדשים ברצף עם אותה תזכורת שונה - מציעים לשנות ברירת מחדל
  /// (כמו בסמסונג).
  void _offerDefaultReminder(
    AppServices s,
    ScaffoldMessengerState messenger,
    CalEvent e,
  ) {
    final st = s.settings;
    final defaults = e.allDay ? st.defaultAllDayReminders : st.defaultReminders;
    final now = (e.reminders.toList()..sort());
    if (now.join(',') == ([...defaults]..sort()).join(',')) {
      if (st.reminderStreakCount != 0) {
        st.update((x) {
          x.reminderStreak = '';
          x.reminderStreakCount = 0;
        });
      }
      return;
    }
    final key = '${e.allDay ? 'a' : 't'}:${now.join(',')}';
    final count = st.reminderStreak == key ? st.reminderStreakCount + 1 : 1;
    st.update((x) {
      x.reminderStreak = key;
      x.reminderStreakCount = count >= 3 ? 0 : count;
    });
    if (count < 3) return;
    final label = now.isEmpty
        ? 'בלי תזכורת'
        : now.map((m) => _reminderLabel(m, e.allDay)).join(', ');
    messenger.showSnackBar(
      SnackBar(
        // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text('לשנות את ברירת המחדל ל"$label"?'),
        action: SnackBarAction(
          label: 'שינוי',
          onPressed: () => st.update((x) {
            if (e.allDay) {
              x.defaultAllDayReminders = now;
            } else {
              x.defaultReminders = now;
            }
          }),
        ),
      ),
    );
  }

  /// הספק החיצוני של יומן (device / google), או null ליומן מקומי.
  static String? _remote(String calendarId) {
    for (final p in [
      DeviceCalendarService.provider,
      GoogleCalendarService.provider,
    ]) {
      if (calendarId.startsWith('$p:')) return p;
    }
    return null;
  }

  static Future<void> _saveRemoteWith(
    AppServices s,
    String provider,
    CalEvent e,
  ) =>
      provider == GoogleCalendarService.provider
          ? s.google.saveToGoogle(e)
          : s.device.saveToDevice(e);

  Future<void> _saveRemote(String provider, CalEvent e) {
    final s = CalioScope.of(context);
    if (provider == GoogleCalendarService.provider) {
      return s.google.saveToGoogle(e);
    }
    // יומן האייפון: חזרה (רק כשהשתנתה או באירוע חדש), "גם הבאים", ומיקום עם קואורדינטות
    final rule = _devRule();
    final existingDevice = e.providerEventId != null;
    final ruleChanged =
        existingDevice ? rule != (_devRuleOrig ?? '') : rule.isNotEmpty;
    final place = _pickedPlace;
    return s.device.saveToDevice(
      e,
      rrule: ruleChanged ? rule : null,
      span: _devSpan,
      lat: place != null && e.location == place.label ? place.lat : null,
      lon: place != null && e.location == place.label ? place.lon : null,
    );
  }

  Future<void> _deleteRemote(CalEvent e) {
    final s = CalioScope.of(context);
    return _remote(e.calendarId) == GoogleCalendarService.provider
        ? s.google.deleteFromGoogle(e)
        : s.device.deleteFromDevice(e);
  }

  /// שמירה ליעד הנכון: מסד מקומי, יומן המכשיר או Google, כולל העברה ביניהם.
  Future<void> _persist(CalEvent e, CalEvent? base, CivilDate startD) async {
    final services = CalioScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final to = _remote(e.calendarId);
    final from = base == null ? null : _remote(base.calendarId);
    try {
      if (to != null) {
        await _saveRemote(to, from == to ? e : _detached(e));
        _remoteMeta(
          services,
          e,
          base,
          geo: _geo.isNotEmpty || _geoHadAny ? _geo : null,
          urgent: _urgent,
          pause: _pause,
        );
        if (base != null && from == null) services.repo.trashEvent(base.id);
        if (base != null && from != null && from != to)
          await _deleteRemote(base);
      } else if (from != null) {
        services.repo.saveEvent(_detached(e));
        await _deleteRemote(base!);
      } else {
        services.repo.saveEvent(e);
        // זמן נסיעה אוטומטי: מתעדכן בכל חזרה לאפליקציה לפי המיקום והתנועה
        services.repo.setSetting(
          'autotravel:${CalioRepository.metaKey(e)}',
          _autoTravel ?? '',
        );
        if (_geo.isNotEmpty || _geoHadAny) {
          GeoReminders.save(
            services.repo,
            CalioRepository.metaKey(e),
            _geo,
            e.title,
          );
        }
        _saveUrgent(services, CalioRepository.metaKey(e), _urgent, _pause);
      }
      services.calendar.select(startD);
      navigator.pop();
      if (base == null) _offerDefaultReminder(services, messenger, e);
      // אירוע מקומי עם משתתפים חדשים: שליחת הזמנה כקובץ יומן
      final newPeople = e.attendees.where(
        (a) => !(base?.attendees.any((b) => b.email == a.email) ?? false),
      );
      if (to == null && newPeople.isNotEmpty) {
        messenger.showSnackBar(
          SnackBar(
            // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
            persist: false,
            content: const Text('לשלוח הזמנה למשתתפים?'),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: 'שליחה',
              onPressed: () => ShareService.shareIcs([e], name: 'invite'),
            ),
          ),
        );
        return;
      }
      // ביטול עריכה: החזרת הגרסה הקודמת
      if (base != null && to == from) {
        messenger.showSnackBar(
          SnackBar(
            // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
            persist: false,
            duration: const Duration(seconds: 5),
            content: Text('"${e.title}" נשמר'),
            action: SnackBarAction(
              label: 'ביטול',
              onPressed: () {
                if (to == null) {
                  services.repo.saveEvent(base);
                } else {
                  _saveRemoteWith(services, to, base);
                }
              },
            ),
          ),
        );
      }
    } catch (err) {
      showErrorSnack(messenger, services, 'השמירה נכשלה', err);
    }
  }

  /// עותק חדש בלי קשר למקור (מזהה חדש, בלי מזהה ספק).
  CalEvent _detached(CalEvent e) => CalEvent(
        id: newId(),
        calendarId: e.calendarId,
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
        rrule: e.rrule,
        reminders: e.reminders,
        sticker: e.sticker,
        countdown: e.countdown,
        meetingUrl: e.meetingUrl,
        travelMinutes: e.travelMinutes,
        tentative: e.tentative,
        categories: e.categories,
        isPrivate: e.isPrivate,
      );

  Future<void> _delete() async {
    final services = CalioScope.of(context);
    final e = widget.existing!;
    if (e.seriesId != null || e.isRecurring) {
      final navigator = Navigator.of(context);
      final scope = await askRecurringScope(
        context,
        save: false,
        subtitle: _scopeSubtitle(e),
      );
      if (scope == null) return;
      final sid = e.seriesId ?? e.id;
      final d = e.occurrenceDate;
      switch (scope) {
        case 'one':
          services.repo.skipOccurrence(sid, d);
        case 'next':
          services.repo.endSeriesBefore(sid, d);
        default:
          services.repo.trashEvent(sid);
      }
      navigator.pop();
      return;
    }
    if (_remote(e.calendarId) != null) {
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      // אירוע חוזר מיומן האייפון: רק המופע הזה או גם הבאים
      var span = 'one';
      if (_remote(e.calendarId) == DeviceCalendarService.provider &&
          DeviceCalendarService.ruleOf(services.repo, e) != null) {
        final picked = await askRecurringScope(
          context,
          save: false,
          subtitle: _scopeSubtitle(e),
        );
        if (picked == null) return;
        span = picked;
      }
      try {
        // עותק בסל המחזור לפני המחיקה מהמקור - אפשר לשחזר 30 יום
        services.repo.trashRemoteCopy(e);
        await (span != 'one'
            ? services.device.deleteFromDevice(e, span: span)
            : _deleteRemote(e));
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(content: Text('"${e.title}" הועבר לסל המחזור')),
        );
      } catch (err) {
        messenger.showSnackBar(SnackBar(content: Text('המחיקה נכשלה: $err')));
      }
      return;
    }
    services.repo.trashEvent(e.id);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
        persist: false,
        duration: const Duration(seconds: 5),
        content: Text('"${e.title}" הועבר לסל המחזור'),
        action: SnackBarAction(
          label: 'ביטול',
          onPressed: () => services.repo.restoreEvent(e.id),
        ),
      ),
    );
  }

  Future<void> _more(String action) async {
    final services = CalioScope.of(context);
    final e = widget.existing!;
    switch (action) {
      case 'text':
        await ShareService.shareText(e);
      case 'ics':
        await ShareService.shareIcs([e], name: 'event');
      case 'dup':
        _duplicate();
      case 'delete':
        await _delete();
      case 'task':
        final navigator = Navigator.of(context);
        final messenger = ScaffoldMessenger.of(context);
        final task = CalTask(
          id: newId(),
          title: e.sticker == null ? e.title : '${e.sticker} ${e.title}',
          notes: e.description,
          dueDate: e.occurrenceDate,
          updatedAt: DateTime.now().toUtc(),
        );
        services.repo.saveTask(task);
        services.repo.trashEvent(e.id);
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
            persist: false,
            duration: const Duration(seconds: 5),
            content: Text('"${e.title}" הומר למשימה'),
            action: SnackBarAction(
              label: 'ביטול',
              onPressed: () {
                services.repo.trashTask(task.id);
                services.repo.restoreEvent(e.id);
              },
            ),
          ),
        );
    }
  }

  void _duplicate() {
    final services = CalioScope.of(context);
    final src = widget.existing!;
    // מיומן לקריאה בלבד - העותק נכנס ליומן האישי
    final e = (services.repo.calendar(src.calendarId)?.writable ?? true)
        ? src
        : src.copyWith(calendarId: 'local-personal');
    final copy = e.allDay
        ? CalEvent.allDayEvent(
            calendarId: e.calendarId,
            title: e.title,
            start: e.startDate!,
            endExclusive: e.endDateExclusive,
            location: e.location,
            description: e.description,
            color: e.color,
          )
        : CalEvent.timed(
            calendarId: e.calendarId,
            title: e.title,
            start: e.startUtc!,
            end: e.endUtc!,
            location: e.location,
            description: e.description,
            color: e.color,
          );
    final remote = _remote(copy.calendarId);
    if (remote != null) {
      _saveRemote(remote, copy);
    } else {
      services.repo.saveEvent(copy);
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(const SnackBar(content: Text('האירוע שוכפל')));
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final writable =
        services.repo.calendars().where((c) => c.writable).toList();
    // אירוע מיומן לקריאה בלבד (למשל חגים מנויים ביומן האייפון) - צפייה בלבד.
    final readOnly = widget.existing != null &&
        !(services.repo.calendar(widget.existing!.calendarId)?.writable ??
            true);
    // אירוע פרטי נעול: קודם Face ID, ואז העורך עם הפרטים האמיתיים
    final masked =
        widget.existing == null ? null : originalOfMasked(widget.existing!);
    if (masked != null) return _lockedView(context, masked);
    if (readOnly) return _readOnlyView(context);
    final startD = CivilDate.fromDateTime(_start);
    final endD = CivilDate.fromDateTime(_end);

    // התחלה וסיום זה לצד זה (כמו בסמסונג): תאריך, שעה גדולה, תאריך עברי.
    // כל חלק לחיץ בנפרד ונקרא ב-VoiceOver בשלמותו.
    Widget side(String label, DateTime value, CivilDate d, bool start) {
      final scheme = Theme.of(context).colorScheme;
      final accent = TextStyle(color: scheme.primary);
      return Expanded(
        child: Column(
          children: [
            Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            InkWell(
              key: ValueKey(start ? 'start-date' : 'end-date'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _pickDate(start: start),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 88),
                child: Semantics(
                  button: true,
                  label: '$label: ${dayLongHe(d)}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            dayShortHe(d),
                            maxLines: 1,
                            style: accent,
                          ),
                        ),
                        if (services.settings.showHebrewDate)
                          Text(
                            HebrewDate.fromCivil(d).format(withYear: false),
                            maxLines: 1,
                            style: accent.copyWith(fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (!_allDay)
              InkWell(
                key: ValueKey(start ? 'start-time' : 'end-time'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => _pickTime(start: start),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 88,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          hhmm(value),
                          maxLines: 1,
                          semanticsLabel: 'שעת $label ${hhmm(value)}',
                          // כמו בסמסונג (17-18): השעה ברורה בלי לדחוק את הטופס
                          style: accent.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // כרטיס מעוגל (כמו בסמסונג): קבוצת שדות עם קו דק ביניהם
    // כמו בסמסונג: בלי כרטיסים - שורות עם סמל וקו דק ביניהן (וגם אחרי הקבוצה)
    Widget card(List<Widget> children) => DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.2),
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: Theme.of(context)
                          .colorScheme
                          .outline
                          .withValues(alpha: 0.2),
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        );

    Widget dateRows(CivilDate startD, CivilDate endD) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              side('התחלה', _start, startD, true),
              ExcludeSemantics(
                child: Icon(
                  LucideIcons.arrowLeft,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              side('סיום', _end, endD, false),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'סגירה',
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.of(context).pop(),
        ),
        // כותרת מוקטנת אם צריך - לא נחתכת ל"עריכ..."
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(_isNew ? 'אירוע חדש' : 'עריכת אירוע'),
        ),
        actions: [
          if (!_isNew)
            PopupMenuButton<String>(
              key: const ValueKey('event-more'),
              tooltip: 'עוד',
              icon: const Icon(LucideIcons.ellipsisVertical),
              onSelected: _more,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'dup', child: Text('שכפול')),
                if (!readOnly)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'מחיקה',
                      style: TextStyle(color: dangerColor(context)),
                    ),
                  ),
                const PopupMenuItem(
                  value: 'text',
                  child: Text('שיתוף (וואטסאפ ועוד)'),
                ),
                const PopupMenuItem(
                  value: 'ics',
                  child: Text('שיתוף כקובץ יומן (ICS)'),
                ),
                if (_remote(widget.existing!.calendarId) == null &&
                    widget.existing!.seriesId == null)
                  const PopupMenuItem(
                    value: 'task',
                    child: Text('המרה למשימה'),
                  ),
              ],
            ),
          if (!readOnly)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton(
                key: const ValueKey('save-event'),
                onPressed: _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('שמירה', maxLines: 1, softWrap: false),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_rsvp(context) case final r?) r,
            if (readOnly)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'יומן לקריאה בלבד - אי אפשר לערוך את האירוע הזה.',
                  style: TextStyle(
                    color: scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            TextField(
              key: const ValueKey('event-title'),
              controller: _title,
              autofocus: _isNew,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: _onTitleChanged,
              style: Theme.of(context).textTheme.titleLarge,
              decoration: InputDecoration(
                // כרטיס מעוגל בלי קו (כמו בסמסונג); "כותרת" בלי משפט לדוגמה
                hintText: 'כותרת',
                // רמז אפור באותו גודל כמו הכותרת (כמו בסמסונג)
                hintStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Theme.of(context)
                          .inputDecorationTheme
                          .hintStyle
                          ?.color,
                    ),
                border: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: scheme.outline.withValues(alpha: 0.2),
                  ),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: scheme.outline.withValues(alpha: 0.2),
                  ),
                ),
                errorText: _error,
                // נקודת צבע ליד הכותרת (כמו בסמסונג) - צבע ומדבקה
                suffixIcon: Semantics(
                  button: true,
                  label:
                      'צבע: ${_color == null ? 'לפי היומן' : colorName(_color!)}${_sticker == null ? '' : ', מדבקה $_sticker'}. שינוי',
                  excludeSemantics: true,
                  child: InkWell(
                    key: const ValueKey('color-sticker'),
                    customBorder: const CircleBorder(),
                    onTap: _pickColorSticker,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        // המדבקה כתמונה (כמו בשאר האפליקציה), לא אימוג׳י
                        child: _sticker != null
                            ? StickerImage(_sticker!, size: 30, semantic: false)
                            : Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(_color ?? _calendarColor()),
                                  border: Border.all(
                                    color: scheme.outline,
                                    width: 1,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_quick != null && !_manualTime)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(LucideIcons.sparkles, size: 16, color: scheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '"${_quick!.title}" · ${dayLongHe(CivilDate.fromDateTime(_start))}${_quick!.hasTime ? ' · ${hhmm(_start)}' : ''}${_quick!.repeat != null ? ' · ${_quick!.repeat!.describe(CivilDate.fromDateTime(_start))}' : ''}',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    // ביטול הזיהוי: הכותרת נשארת כמו שנכתבה (כמו בסמסונג)
                    IconButton(
                      tooltip: 'בלי זיהוי שעה',
                      icon: const Icon(LucideIcons.x, size: 18),
                      onPressed: () => setState(() {
                        _quick = null;
                        _manualTime = true;
                        // החזרה שנכנסה מהכותרת יוצאת גם היא
                        if (_repeatFromTitle) {
                          _repeat = null;
                          _repeatFromTitle = false;
                        }
                      }),
                    ),
                  ],
                ),
              ),
            // הצעת מדבקה לפי הכותרת (כמו בסמסונג): "טיסה" -> ✈️
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _title,
              builder: (context, v, _) {
                final th = _sticker == null ? themeFor(v.text) : null;
                if (th == null) return const SizedBox.shrink();
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ActionChip(
                      key: const ValueKey('sticker-suggest'),
                      avatar: StickerImage(th.emoji, size: 20),
                      label: const Text('הוספת מדבקה'),
                      tooltip: 'הוספת המדבקה ${th.emoji} לאירוע',
                      onPressed: () => setState(() => _sticker = th.emoji),
                    ),
                  ),
                );
              },
            ),
            if (_isNew && !_templateUsed) _templates(context),
            const SizedBox(height: 8),
            card([
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('כל היום'),
                value: _allDay,
                onChanged: (v) => setState(() {
                  _allDay = v;
                  // אירוע חדש: ברירות המחדל של "כל היום" / אירוע בשעה
                  if (_isNew && !_remindersTouched) {
                    final st = CalioScope.of(context).settings;
                    _reminders
                      ..clear()
                      ..addAll(
                        v ? st.defaultAllDayReminders : st.defaultReminders,
                      );
                  }
                }),
              ),
              dateRows(startD, endD),
              _overlapBanner(context),
            ]),
            const SizedBox(height: 8),
            // תזכורות, חזרה ויומן - תמיד גלויים, כשורות עם הערך בצד (כמו בסמסונג)
            card([
              ListTile(
                key: const ValueKey('reminders-row'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.bell, color: scheme.onSurfaceVariant),
                // הערך הוא השורה (כמו בסמסונג); VoiceOver: "תזכורות: ..."
                title: Text(
                  _remindersText(),
                  semanticsLabel: 'תזכורות: ${_remindersText()}',
                ),
                onTap: _openRemindersSheet,
              ),
              // חזרה: ביומן של Calio וגם ביומני האייפון (לא ב-Google)
              if (_remote(_calendarId) != GoogleCalendarService.provider)
                ListTile(
                  key: const ValueKey('repeat-row'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    LucideIcons.repeat,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(
                    _repeat == null ? 'ללא חזרה' : _repeatSummary(),
                    semanticsLabel: 'חזרה: ${_repeatSummary()}',
                  ),
                  onTap: _openRepeatSheet,
                ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: writable.any((c) => c.id == _calendarId)
                    ? _calendarId
                    : writable.first.id,
                decoration: const InputDecoration(
                  labelText: 'יומן',
                  border: InputBorder.none,
                  prefixIcon: Icon(LucideIcons.calendar),
                ),
                items: [
                  for (final c in writable)
                    DropdownMenuItem(
                      value: c.id,
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.circle,
                            size: 14,
                            color: Color(c.color),
                          ),
                          const SizedBox(width: 8),
                          Text(c.displayName),
                        ],
                      ),
                    ),
                ],
                onChanged: (v) =>
                    setState(() => _calendarId = v ?? _calendarId),
              ),
            ]),
            const SizedBox(height: 8),
            card([
              PlaceField(
                controller: _location,
                border: InputBorder.none,
                onPicked: (p) => setState(() => _pickedPlace = p),
              ),
              // מפה קטנה של המקום שנבחר, עם X להסרת המיקום (כמו בסמסונג)
              // רק למקום שנבחר מהרשימה או למיקום השמור - לא בכל הקשה
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _location,
                builder: (context, v, _) => v.text.trim().isEmpty ||
                        (_pickedPlace?.label != v.text &&
                            v.text != _savedLocation)
                    ? const SizedBox.shrink()
                    : EventMap(
                        key: ValueKey('editor-map-${v.text.trim()}'),
                        place: v.text.trim(),
                        height: 110,
                        navigate: false,
                        onRemove: () => setState(() {
                          _location.clear();
                          _pickedPlace = null;
                        }),
                      ),
              ),
            ]),
            const SizedBox(height: 4),
            // עורך מקוצר: באירוע חדש רק הבסיס; השאר תחת "עוד אפשרויות"
            if (!_moreOpen)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('more-options'),
                  onPressed: () => setState(() => _moreOpen = true),
                  icon: const Icon(LucideIcons.chevronDown),
                  label: const Text('עוד אפשרויות'),
                ),
              ),
            if (_moreOpen) ...[
              const SizedBox(height: 8),
              ListTile(
                key: const ValueKey('categories'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.tag, color: scheme.onSurfaceVariant),
                title: const Text('קטגוריות'),
                subtitle: Text(_catNames().isEmpty ? 'ללא' : _catNames()),
                onTap: () async {
                  final v = await pickCategories(context, _cats);
                  if (v != null) setState(() => _cats = v);
                },
              ),
              SwitchListTile(
                key: const ValueKey('tentative'),
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  Icons.help_outline,
                  color: scheme.onSurfaceVariant,
                ),
                title: const Text('לא ודאי'),
                subtitle: const Text('אירוע זמני - מסומן בפס מקווקו'),
                value: _tentative,
                onChanged: (v) => setState(() => _tentative = v),
              ),
              SwitchListTile(
                key: const ValueKey('private'),
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  LucideIcons.lock,
                  color: scheme.onSurfaceVariant,
                ),
                title: const Text('אירוע פרטי'),
                subtitle: const Text(
                  'בלוח ובהתראות מופיע "אירוע פרטי". הפרטים נפתחים ב-Face ID',
                ),
                value: _private,
                onChanged: (v) async {
                  // ביטול פרטיות דורש זיהוי
                  if (!v && !await CalioScope.of(context).privacy.unlock()) {
                    return;
                  }
                  setState(() => _private = v);
                },
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(LucideIcons.hourglass),
                title: const Text('ספירה לאחור'),
                subtitle: const Text('מציג כמה ימים נשארו עד האירוע'),
                value: _countdown,
                onChanged: (v) => setState(() => _countdown = v),
              ),
              _travelRow(context),
              const SizedBox(height: 12),
              _attendeesSection(context),
              const SizedBox(height: 12),
              // רשימת תיוג - לאירוע קיים (נשמרת מיד, בלי "שמירה")
              if (widget.existing != null) ...[
                ChecklistSection(
                  repo: CalioScope.of(context).repo,
                  event: widget.existing!,
                ),
                const SizedBox(height: 12),
              ],
              ListTile(
                key: const ValueKey('save-template'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.bookmarkPlus),
                title: const Text('שמירה כתבנית'),
                subtitle: const Text('להוספה מהירה של אירוע כזה בפעם הבאה'),
                onTap: _saveAsTemplate,
              ),
              if (widget.existing != null) _contactTile(context),
              if (widget.existing != null)
                AttachmentsSection(event: widget.existing!)
              else
                Text(
                  'אפשר לצרף קבצים אחרי השמירה',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              const SizedBox(height: 12),
              _meetingSection(context),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'תיאור'),
                minLines: 2,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
              ),
            ],
          ],
        ),
      ),
    );
  }

  int _calendarColor() {
    final cal = CalioScope.of(context).repo.calendar(_calendarId);
    return cal?.color ?? eventPalette.first.value;
  }

  Future<void> _pickColorSticker() async {
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          void update(VoidCallback f) {
            setState(f);
            setSheet(() {});
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // כותרת ו"סיום" קבועים למעלה (לא נגללים עם המדבקות) - כמו
                // "שמירה" בעורך; הבחירה נשמרת מיד
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'צבע ומדבקה',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                      FilledButton(
                        key: const ValueKey('color-sheet-close'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 44),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text('סיום'),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'צבע',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('לפי היומן'),
                              selected: _color == null,
                              selectedColor: scheme.primary.withValues(
                                alpha: 0.14,
                              ),
                              onSelected: (_) => update(() => _color = null),
                            ),
                            for (final c in eventPalette)
                              ChoiceChip(
                                avatar: CircleAvatar(
                                  backgroundColor: Color(c.value),
                                  radius: 8,
                                ),
                                label: Text(c.name),
                                selected: _color == c.value,
                                selectedColor: scheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                onSelected: (_) =>
                                    update(() => _color = c.value),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'מדבקה',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ChoiceChip(
                            label: const Text('ללא'),
                            selected: _sticker == null,
                            onSelected: (_) => update(() => _sticker = null),
                          ),
                        ),
                        const SizedBox(height: 8),
                        StickerPicker(
                          selected: [if (_sticker != null) _sticker!],
                          onTap: (e) => update(() => _sticker = e),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _modeOf(int v) => switch (v) {
        -2 => 'transit',
        -3 => 'walk',
        _ => 'car',
      };

  /// זמן נסיעה מהמיקום הנוכחי ליעד, לפי שעת האירוע (Apple Maps)
  Future<void> _computeEta(String mode, String dest) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _etaBusy = true);
    final place = _pickedPlace;
    final m = await LocationService.eta(
      lat: place != null && dest == place.label ? place.lat : null,
      lon: place != null && dest == place.label ? place.lon : null,
      address: dest,
      arrival: _start,
      mode: mode,
    );
    if (!mounted) return;
    setState(() {
      _etaBusy = false;
      if (m != null) {
        _autoTravel = mode;
        _travel = m;
      }
    });
    if (m == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'לא נמצא מסלול - בדוק את המיקום, או אשר גישה למיקום בהגדרות',
          ),
        ),
      );
    }
  }

  /// ניווט ליעד וזמן נסיעה להתראת יציאה (סעיף 8). מוצג רק כשיש מיקום.
  Widget _travelRow(BuildContext context) {
    final settings = CalioScope.of(context).settings;
    if (!settings.transitEnabled) return const SizedBox.shrink();
    final local = _remote(_calendarId) == null;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _location,
      builder: (context, v, _) {
        final dest = v.text.trim();
        if (dest.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.navigation),
                label: const Text('ניווט'),
                onPressed: () => showNavigationChooser(context, dest),
              ),
              if (local && !_allDay)
                DropdownButton<int>(
                  value: switch (_autoTravel) {
                    'car' => -1,
                    'transit' => -2,
                    'walk' => -3,
                    _ => const [
                        0,
                        10,
                        15,
                        20,
                        30,
                        45,
                        60,
                        90,
                      ].contains(_travel ?? 0)
                          ? _travel ?? 0
                          : 0,
                  },
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final m in const [0, 10, 15, 20, 30, 45, 60, 90])
                      DropdownMenuItem(
                        value: m,
                        child: Text(
                          m == 0
                              ? 'בלי זמן נסיעה'
                              : 'נסיעה $m דק׳ - תזכורת יציאה',
                        ),
                      ),
                    // אוטומטי לפי המפה (Apple Maps) - באייפון בלבד
                    if (defaultTargetPlatform == TargetPlatform.iOS)
                      for (final (v, l) in const [
                        (-1, 'ברכב'),
                        (-2, 'בתחבורה ציבורית'),
                        (-3, 'ברגל'),
                      ])
                        DropdownMenuItem(
                          value: v,
                          child: Text(
                            _autoTravel == _modeOf(v) && _travel != null
                                ? 'הגיע הזמן לצאת - $l ($_travel דק׳)'
                                : 'הגיע הזמן לצאת - $l, לפי המפה',
                          ),
                        ),
                  ],
                  onChanged: (m) {
                    if (m != null && m < 0) {
                      _computeEta(_modeOf(m), dest);
                      return;
                    }
                    setState(() {
                      _autoTravel = null;
                      _travel = (m ?? 0) == 0 ? null : m;
                    });
                  },
                ),
              if (_etaBusy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        );
      },
    );
  }

  /// איש קשר מקושר (מקומית): התקשרות / וואטסאפ מתוך האירוע.
  Widget _contactTile(BuildContext context) {
    final repo = CalioScope.of(context).repo;
    final key = CalioRepository.metaKey(widget.existing!);
    final c = repo.linkedContact(key);
    return ListTile(
      key: const ValueKey('linked-contact'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(LucideIcons.user),
      title: Text(c == null ? 'קישור איש קשר' : c.name),
      subtitle: Text(
        c == null
            ? 'להתקשרות ולוואטסאפ ישר מהאירוע'
            : (c.phone ?? 'אין מספר טלפון'),
      ),
      trailing: c == null
          ? null
          : IconButton(
              tooltip: 'ביטול הקישור',
              icon: const Icon(LucideIcons.x),
              onPressed: () => setState(() => repo.setLinkedContact(key, null)),
            ),
      onTap: () async {
        try {
          final r = await const MethodChannel('calio/contacts')
              .invokeMapMethod<String, Object?>('pick');
          if (r == null) return;
          setState(
            () => repo.setLinkedContact(
              key,
              LinkedContact('${r['name'] ?? ''}', r['phone'] as String?),
            ),
          );
        } on MissingPluginException {
          // לא זמין בפלטפורמה הזו
        }
      },
    );
  }

  /// משתתפים: ב-Google ההזמנות נשלחות במייל בשמירה; באירוע מקומי - שליחת
  /// הזמנה כקובץ יומן; ביומן האייפון - תצוגה בלבד.
  Widget _attendeesSection(BuildContext context) {
    final remote = _remote(_calendarId);
    final canEdit = remote != DeviceCalendarService.provider;
    final scheme = Theme.of(context).colorScheme;
    void add() {
      final v = _newAttendee.text.trim();
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) return;
      if (_att.any((a) => a.email.toLowerCase() == v.toLowerCase())) return;
      setState(() {
        _att = [..._att, Attendee(v)];
        _newAttendee.clear();
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('משתתפים', style: Theme.of(context).textTheme.labelLarge),
        for (final a in _att)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(
                switch (a.status) {
                  'accepted' => LucideIcons.circleCheck,
                  'declined' => LucideIcons.circleX,
                  'tentative' => Icons.help_outline,
                  _ => LucideIcons.circle,
                },
                color: scheme.onSurfaceVariant),
            title: Text(a.display + (a.self ? ' (אני)' : '')),
            subtitle: Text(
              '${a.statusLabel}${a.organizer ? ' · מארגן/ת' : ''}',
            ),
            trailing: canEdit && !a.self
                ? IconButton(
                    tooltip: 'הסרת ${a.display}',
                    icon: const Icon(LucideIcons.x),
                    onPressed: () => setState(
                      () => _att = _att.where((x) => x != a).toList(),
                    ),
                  )
                : null,
          ),
        if (canEdit)
          TextField(
            key: const ValueKey('attendee-email'),
            controller: _newAttendee,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => add(),
            decoration: InputDecoration(
              labelText: 'הוספת משתתף (מייל)',
              helperText: remote == GoogleCalendarService.provider
                  ? 'Google ישלח הזמנה במייל בשמירה'
                  : 'אחרי השמירה אפשר לשלוח הזמנה כקובץ יומן',
              // טקסט גדול: ההסבר יורד שורה ולא נחתך
              helperMaxLines: 4,
              suffixIcon: IconButton(
                tooltip: 'הוספה',
                icon: const Icon(LucideIcons.userPlus),
                onPressed: add,
              ),
            ),
          )
        else if (_att.isEmpty)
          Text('אין משתתפים', style: TextStyle(color: scheme.onSurfaceVariant)),
        // שליחת הזמנה מכל יומן (גם iCloud): וואטסאפ לאיש קשר או קובץ יומן
        if (widget.existing != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('send-invite'),
              icon: const Icon(LucideIcons.send),
              label: const Text('שליחת הזמנה'),
              onPressed: () => sendInvite(context, widget.existing!),
            ),
          ),
      ],
    );
  }

  /// תשובה להזמנה ב-Google: מגיע / אולי / לא מגיע.
  Widget? _rsvp(BuildContext context) {
    final e = widget.existing;
    if (e == null || e.myResponse == null) return null;
    // iCloud / Exchange באייפון: אפל לא מאפשרת לכתוב תשובה, אז פותחים את מסך האירוע של אפל
    if (_remote(e.calendarId) == DeviceCalendarService.provider) {
      if (!Platform.isIOS) return null;
      final mine = e.myResponse;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('מגיע/ה?', style: Theme.of(context).textTheme.labelLarge),
            if (mine != null && mine != 'needsAction')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(switch (mine) {
                  'accepted' => 'ענית: כן',
                  'declined' => 'ענית: לא',
                  _ => 'ענית: אולי',
                }),
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: const ValueKey('rsvp-native'),
              icon: const Icon(LucideIcons.mailCheck),
              label: const Text('לענות להזמנה'),
              onPressed: () async {
                final ok = await CalioScope.of(context).device.showNative(e);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('לא נמצא האירוע ביומן של המכשיר'),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      );
    }
    if (_remote(e.calendarId) != GoogleCalendarService.provider) return null;
    Future<void> answer(String status, {String? comment}) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await CalioScope.of(context)
            .google
            .respond(e, status, comment: comment);
        setState(
          () => _att = [
            for (final a in _att)
              a.self
                  ? Attendee(
                      a.email,
                      name: a.name,
                      status: status,
                      self: true,
                      organizer: a.organizer,
                    )
                  : a,
          ],
        );
        messenger.showSnackBar(
          const SnackBar(content: Text('התשובה נשלחה למארגן')),
        );
      } catch (err) {
        messenger.showSnackBar(SnackBar(content: Text('לא נשלח: $err')));
      }
    }

    final mine = _att.where((a) => a.self).map((a) => a.status).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('מגיע/ה?', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            key: const ValueKey('rsvp'),
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'accepted', label: Text('כן')),
              ButtonSegment(value: 'tentative', label: Text('אולי')),
              ButtonSegment(value: 'declined', label: Text('לא')),
            ],
            selected: {if (mine != null && mine != 'needsAction') mine},
            onSelectionChanged: (v) {
              if (v.isNotEmpty) answer(v.first);
            },
          ),
          // להציע זמן אחר (כמו בסמסונג): "אולי" עם הערה למארגן
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('propose-time'),
              icon: const Icon(LucideIcons.clock),
              label: const Text('להציע זמן אחר'),
              onPressed: () async {
                final d = await showDatePicker(
                  builder: datePickerScale,
                  context: context,
                  initialDate: _start,
                  firstDate: DateTime.now().subtract(const Duration(days: 1)),
                  lastDate: DateTime(2200),
                  helpText: 'תאריך מוצע',
                );
                if (d == null || !context.mounted) return;
                final t = await pickTime(
                  context,
                  initial: TimeOfDay.fromDateTime(_start),
                  title: 'שעה מוצעת',
                );
                if (t == null) return;
                final at = DateTime(d.year, d.month, d.day, t.hour, t.minute);
                await answer(
                  'tentative',
                  comment:
                      'מציע/ה זמן אחר: ${dayLongHe(CivilDate.fromDateTime(at))} בשעה ${hhmm(at)}',
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// קישור לפגישה מקוונת: הדבקה של Zoom/Teams, או יצירת Google Meet ביומן Google.
  Widget _meetingSection(BuildContext context) {
    final isGoogle = _remote(_calendarId) == 'google';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isGoogle && _meeting.text.trim().isEmpty)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(LucideIcons.video),
            title: const Text('הוספת Google Meet'),
            subtitle: const Text('קישור לשיחת וידאו ייווצר בשמירה'),
            value: _createMeet,
            onChanged: (v) => setState(() => _createMeet = v),
          ),
        if (!_createMeet)
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _meeting,
            builder: (context, v, _) {
              final url = v.text.trim();
              return TextField(
                controller: _meeting,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'קישור לפגישה',
                  hintText: 'Zoom, Meet, Teams',
                  prefixIcon: const Icon(LucideIcons.video),
                  suffixIcon: url.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'הצטרפות ב-${meetingServiceName(url)}',
                          icon: const Icon(LucideIcons.externalLink),
                          onPressed: () => Links.open(url),
                        ),
                ),
              );
            },
          ),
      ],
    );
  }
}

String reminderLabel(int m, bool allDay, {DateTime? start}) =>
    _reminderLabel(m, allDay, start: start);

String _hm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

String _daysBefore(int d) => switch (d) {
      0 => 'ביום עצמו',
      1 => 'יום לפני',
      2 => 'יומיים לפני',
      _ => '$d ימים לפני',
    };

/// תיאור תזכורת. כל היום: דקות לפני 9:00 של היום (כמו "ביום עצמו 9:00").
/// אירוע בשעה: דקות לפני ההתחלה; עם [start] גם "יום לפני ב-20:00".
String _reminderLabel(int m, bool allDay, {DateTime? start}) {
  if (allDay) {
    final t = 9 * 60 - m; // דקות מתחילת היום (שלילי = ימים קודמים)
    final dayOff = (t / 1440).floor();
    final time = t - dayOff * 1440;
    return '${_daysBefore(-dayOff)} ב-${_hm(time)}';
  }
  switch (m) {
    case 0:
      return 'בזמן האירוע';
    case 60:
      return 'שעה לפני';
    case 120:
      return 'שעתיים לפני';
    case 1440:
      return 'יום לפני';
    case 10080:
      return 'שבוע לפני';
  }
  if (m % 10080 == 0) return '${m ~/ 10080} שבועות לפני';
  if (m % 1440 == 0) return '${m ~/ 1440} ימים לפני';
  if (start != null && m >= 720) {
    final at = start.subtract(Duration(minutes: m));
    final days = DateTime(
      start.year,
      start.month,
      start.day,
    ).difference(DateTime(at.year, at.month, at.day)).inDays;
    return '${_daysBefore(days)} ב-${_hm(at.hour * 60 + at.minute)}';
  }
  if (m % 60 == 0) return '${m ~/ 60} שעות לפני';
  if (m > 60) return '${m ~/ 60} שע׳ ו-${m % 60} דק׳ לפני';
  return '$m דקות לפני';
}

/// טקסט הזמנה קצר: שם, מתי, איפה וקישור לפגישה.
String inviteText(CalEvent e) {
  final day =
      e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
  final when = e.allDay
      ? '${dayLongHe(day)}, כל היום'
      : '${dayLongHe(day)}, ${hhmm(e.startUtc!.toLocal())}-${hhmm(e.endUtc!.toLocal())}';
  return [
    'הזמנה: ${e.title}',
    when,
    if (e.location?.trim().isNotEmpty ?? false) e.location!.trim(),
    if (e.joinUrl case final u?) u,
  ].join('\n');
}

/// שליחת הזמנה: בוואטסאפ לאיש קשר (טקסט) או כקובץ יומן לכל אפליקציה.
Future<void> sendInvite(BuildContext context, CalEvent e) async {
  final messenger = ScaffoldMessenger.of(context);
  final how = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      // טקסט גדול: נגלל ולא נחתך
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('invite-whatsapp'),
              leading: const Icon(LucideIcons.messageCircle),
              title: const Text('בוואטסאפ לאיש קשר'),
              subtitle: const Text('הודעה עם השם, השעה והמקום'),
              onTap: () => Navigator.pop(c, 'wa'),
            ),
            ListTile(
              key: const ValueKey('invite-file'),
              leading: const Icon(LucideIcons.calendarPlus),
              title: const Text('קובץ הזמנה'),
              subtitle: const Text('נכנס ללוח של המוזמן בלחיצה - בכל אפליקציה'),
              onTap: () => Navigator.pop(c, 'ics'),
            ),
            ListTile(
              key: const ValueKey('invite-text'),
              leading: const Icon(LucideIcons.share2),
              title: const Text('שיתוף כטקסט'),
              onTap: () => Navigator.pop(c, 'text'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (how == 'text') {
    await ShareService.shareText(e);
  } else if (how == 'ics') {
    await ShareService.shareIcs([e], name: 'invite');
  } else if (how == 'wa') {
    try {
      final r = await const MethodChannel('calio/contacts')
          .invokeMapMethod<String, Object?>('pick');
      final phone = r?['phone'] as String?;
      if (r == null) return;
      if (phone == null || phone.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('לאיש הקשר אין מספר טלפון')),
        );
        return;
      }
      final num = TextAction(TextActionKind.phone, phone).whatsappNumber;
      await Links.open(
        'https://wa.me/$num?text=${Uri.encodeComponent(inviteText(e))}',
      );
    } on MissingPluginException {
      // לא זמין בפלטפורמה הזו
    }
  }
}
