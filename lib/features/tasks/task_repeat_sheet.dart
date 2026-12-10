import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/recurrence.dart';
import '../../domain/task_repeat.dart';
import '../../widgets/date_picker_scale.dart';

/// תוצאת בחירת חזרה: [repeat] null = "לא חוזר". הגיליון מחזיר null אם בוטל.
class RepeatChoice {
  final TaskRepeat? repeat;
  const RepeatChoice(this.repeat);
}

/// חזרה למשימה: קיצורים לפי התאריך, ו"התאמה אישית" (כל N, ימים, סיום,
/// לפי לוח קבוע או מיום הביצוע, דילוג על שבת וחג).
Future<RepeatChoice?> showTaskRepeatSheet(
  BuildContext context, {
  required TaskRepeat? current,
  required CivilDate due,
}) {
  return showModalBottomSheet<RepeatChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RepeatSheet(current: current, due: due),
  );
}

class _RepeatSheet extends StatefulWidget {
  final TaskRepeat? current;
  final CivilDate due;
  const _RepeatSheet({required this.current, required this.due});
  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

enum _End { never, date, count }

class _RepeatSheetState extends State<_RepeatSheet> {
  late bool _custom;
  late RepeatFreq _freq;
  late int _interval;
  late Set<int> _days;
  late _End _end;
  CivilDate? _until;
  late int _count;
  late bool _fromDone;
  late bool _skipHoly;

  List<(String, Recurrence?)> get _presets {
    final d = widget.due;
    return [
      ('none', null),
      ('daily', const Recurrence(RepeatFreq.daily)),
      ('weekly', Recurrence(RepeatFreq.weekly, byDays: {d.weekday})),
      (
        'biweekly',
        Recurrence(RepeatFreq.weekly, interval: 2, byDays: {d.weekday}),
      ),
      (
        'weekdays',
        const Recurrence(RepeatFreq.weekly, byDays: {0, 1, 2, 3, 4}),
      ),
      ('monthly', const Recurrence(RepeatFreq.monthly)),
      ('yearly', const Recurrence(RepeatFreq.yearly)),
      ('hebrew-yearly', const Recurrence(RepeatFreq.hebrewYearly)),
    ];
  }

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    final r = c?.rule;
    _freq = r?.freq ?? RepeatFreq.weekly;
    _interval = r?.interval ?? 1;
    _days = {...?r?.byDays};
    if (_days.isEmpty) _days = {widget.due.weekday};
    _until = r?.until;
    _count = r?.count ?? 10;
    _end = r?.until != null
        ? _End.date
        : r?.count != null
            ? _End.count
            : _End.never;
    _fromDone = c?.fromCompletion ?? false;
    _skipHoly = c?.skipHoly ?? false;
    _custom = c != null && _matching() == null;
  }

  /// מזהה הקיצור שמתאים לחזרה הנוכחית, או null.
  String? _matching() {
    final c = widget.current;
    if (c == null) return 'none';
    if (c.fromCompletion || c.skipHoly) return null;
    final enc = c.rule.encode();
    for (final (id, r) in _presets) {
      if (r != null && r.encode() == enc) return id;
    }
    return null;
  }

  TaskRepeat _built() {
    final weekly = _freq == RepeatFreq.weekly && !_fromDone;
    return TaskRepeat(
      Recurrence(
        _freq,
        interval: _interval,
        byDays: weekly ? _days : const {},
        until: _end == _End.date ? _until : null,
        count: _end == _End.count ? _count : null,
      ),
      fromCompletion: _fromDone,
      skipHoly: _skipHoly,
    );
  }

  String _unit(RepeatFreq f, int n) => switch (f) {
        RepeatFreq.daily => n == 1 ? 'יום' : 'ימים',
        RepeatFreq.weekly => n == 1 ? 'שבוע' : 'שבועות',
        RepeatFreq.monthly ||
        RepeatFreq.hebrewMonthly =>
          n == 1 ? 'חודש' : 'חודשים',
        RepeatFreq.yearly => n == 1 ? 'שנה' : 'שנים',
        RepeatFreq.hebrewYearly => n == 1 ? 'שנה עברית' : 'שנים עבריות',
      };

  Widget _stepper({
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
    int min = 1,
    int max = 99,
  }) =>
      Semantics(
        label: label,
        value: '$value',
        increasedValue: '${value < max ? value + 1 : value}',
        decreasedValue: '${value > min ? value - 1 : value}',
        onIncrease: value < max ? () => onChanged(value + 1) : null,
        onDecrease: value > min ? () => onChanged(value - 1) : null,
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.outlined(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: value > min ? () => onChanged(value - 1) : null,
                icon: const Icon(LucideIcons.minus),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton.outlined(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: value < max ? () => onChanged(value + 1) : null,
                icon: const Icon(LucideIcons.plus),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final selected = _custom ? null : _matching();
    Widget check(bool on) =>
        on ? Icon(LucideIcons.check, color: scheme.primary) : const SizedBox();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text('חזרה', style: text.titleLarge),
              ),
              const SizedBox(height: 4),
              for (final (id, r) in _presets)
                ListTile(
                  key: ValueKey('trep-$id'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(r == null ? 'לא חוזר' : r.describe(widget.due)),
                  selected: selected == id,
                  trailing: check(selected == id),
                  onTap: () => Navigator.pop(
                    context,
                    RepeatChoice(r == null ? null : TaskRepeat(r)),
                  ),
                ),
              const Divider(),
              ListTile(
                key: const ValueKey('trep-custom'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  LucideIcons.slidersHorizontal,
                  color: scheme.primary,
                ),
                title: Text(
                  'התאמה אישית',
                  style: TextStyle(color: scheme.primary),
                ),
                selected: _custom,
                trailing: check(_custom),
                onTap: () => setState(() => _custom = true),
              ),
              if (_custom) ..._customSection(context),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _customSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    Widget label(String s) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(s, style: text.labelLarge),
        );
    final built = _built();
    return [
      label('חוזר כל'),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          _stepper(
            label: 'כל כמה',
            value: _interval,
            onChanged: (v) => setState(() => _interval = v),
          ),
          for (final f in const [
            RepeatFreq.daily,
            RepeatFreq.weekly,
            RepeatFreq.monthly,
            RepeatFreq.yearly,
            RepeatFreq.hebrewYearly,
          ])
            ChoiceChip(
              key: ValueKey('trep-freq-${f.name}'),
              label: Text(_unit(f, _interval)),
              selected: _freq == f,
              onSelected: (_) => setState(() => _freq = f),
            ),
        ],
      ),
      if (_freq == RepeatFreq.weekly && !_fromDone) ...[
        label('בימים'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var d = 0; d < 7; d++)
              FilterChip(
                key: ValueKey('trep-day-$d'),
                label: Text(weekdayLettersHe[d]),
                tooltip: 'יום ${weekdayNamesHe[d]}',
                selected: _days.contains(d),
                showCheckmark: false,
                onSelected: (on) => setState(() {
                  if (on) {
                    _days.add(d);
                  } else if (_days.length > 1) {
                    _days.remove(d);
                  }
                }),
              ),
          ],
        ),
      ],
      label('מסתיים'),
      RadioGroup<_End>(
        groupValue: _end,
        onChanged: (v) => setState(() {
          _end = v ?? _end;
          if (_end == _End.date) _until ??= widget.due.addDays(30);
        }),
        child: Column(
          children: [
            const RadioListTile(
              contentPadding: EdgeInsets.zero,
              value: _End.never,
              title: Text('אף פעם'),
            ),
            RadioListTile(
              contentPadding: EdgeInsets.zero,
              value: _End.date,
              title: Text(
                _end == _End.date && _until != null
                    ? 'עד ${dayLongHe(_until!)}'
                    : 'בתאריך',
              ),
              secondary: _end == _End.date
                  ? IconButton(
                      tooltip: 'בחירת תאריך סיום',
                      icon: const Icon(LucideIcons.calendarX),
                      onPressed: () async {
                        final d = await showDatePicker(
                          builder: datePickerScale,
                          context: context,
                          initialDate: (_until ?? widget.due.addDays(30))
                              .toLocalDateTime(),
                          firstDate: widget.due.toLocalDateTime(),
                          lastDate: DateTime(2200),
                          helpText: 'עד תאריך',
                        );
                        if (d != null) {
                          setState(() => _until = CivilDate.fromDateTime(d));
                        }
                      },
                    )
                  : null,
            ),
            RadioListTile(
              contentPadding: EdgeInsets.zero,
              value: _End.count,
              title: Text(
                _end == _End.count ? 'אחרי $_count פעמים' : 'אחרי מספר פעמים',
              ),
            ),
            if (_end == _End.count)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _stepper(
                  label: 'מספר פעמים',
                  value: _count,
                  min: 2,
                  max: 999,
                  onChanged: (v) => setState(() => _count = v),
                ),
              ),
          ],
        ),
      ),
      label('כשמסמנים "בוצע"'),
      RadioGroup<bool>(
        groupValue: _fromDone,
        onChanged: (v) => setState(() => _fromDone = v ?? _fromDone),
        child: Column(
          children: [
            RadioListTile(
              key: const ValueKey('trep-fixed'),
              contentPadding: EdgeInsets.zero,
              value: false,
              title: const Text('לפי לוח קבוע'),
              subtitle: const Text(
                'הבאה במועד הבא בלוח, גם אם סיימתי מוקדם או באיחור',
              ),
            ),
            RadioListTile(
              key: const ValueKey('trep-fromdone'),
              contentPadding: EdgeInsets.zero,
              value: true,
              title: const Text('מיום הביצוע'),
              subtitle: Text(
                'הבאה ${_interval == 1 ? '' : '$_interval '}${_unit(_freq, _interval)} אחרי שסיימתי',
              ),
            ),
          ],
        ),
      ),
      CheckboxListTile(
        key: const ValueKey('trep-holy'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _skipHoly,
        onChanged: (v) => setState(() => _skipHoly = v ?? false),
        title: const Text('לדלג על שבת וחג'),
        subtitle: const Text('מועד שנופל בשבת או בחג עובר ליום החול הבא'),
      ),
      Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'המשימה תחזור ${built.describe(widget.due)}',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const ValueKey('trep-done'),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: () => Navigator.pop(context, RepeatChoice(built)),
        child: const Text('סיום'),
      ),
    ];
  }
}
