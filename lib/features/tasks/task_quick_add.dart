import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/quick_add.dart';
import '../../domain/task_repeat.dart';
import '../../widgets/date_picker_scale.dart';
import '../../widgets/time_wheel.dart';
import 'task_repeat_sheet.dart';

/// משימה חדשה מהיומן: שורה אחת מעל המקלדת. מבינה משפט ("לקנות חלב מחר ב-10",
/// "להוציא זבל כל יום שני ב-20") ומסמנת בו את מה שזוהה; מתחת - שבבים לתאריך,
/// לשעה ולחזרה. Enter שומר, והשורה נשארת פתוחה למשימה הבאה.
Future<void> showNewTaskSheet(BuildContext context, CivilDate day) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => QuickTaskRow(day: day),
    );

/// הבקר של השדה: צובע את מילות הזמן שזוהו.
class _MarkedController extends TextEditingController {
  List<(int, int)> spans = const [];
  Color mark = Colors.transparent;
  Color onMark = Colors.black;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final t = text;
    final lead = t.length - t.trimLeft().length;
    if (spans.isEmpty || value.composing.isValid && withComposing) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final out = <InlineSpan>[];
    var at = 0;
    for (final (a0, b0) in spans) {
      final a = a0 + lead, b = b0 + lead;
      if (a < at || b > t.length) continue;
      if (a > at) out.add(TextSpan(text: t.substring(at, a)));
      out.add(
        TextSpan(
          text: t.substring(a, b),
          style: TextStyle(backgroundColor: mark, color: onMark),
        ),
      );
      at = b;
    }
    if (at < t.length) out.add(TextSpan(text: t.substring(at)));
    return TextSpan(style: style, children: out);
  }
}

class QuickTaskRow extends StatefulWidget {
  final CivilDate day;
  const QuickTaskRow({super.key, required this.day});
  @override
  State<QuickTaskRow> createState() => _QuickTaskRowState();
}

class _QuickTaskRowState extends State<QuickTaskRow> {
  final _ctrl = _MarkedController();
  final _focus = FocusNode();
  QuickAddResult? _q;

  // מה שנבחר בשבבים גובר על מה שזוהה במשפט
  CivilDate? _date;
  int? _time; // דקות מחצות
  bool _timeSet = false; // נבחר ידנית (גם "בלי שעה")
  RepeatChoice? _repeat;
  String? _added;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_parse);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  CivilDate get _today => CalioScope.of(context).calendar.today;

  void _parse() {
    final t = _ctrl.text.trim();
    final q = t.isEmpty ? null : QuickAdd.parse(t, _today);
    _ctrl.spans = q?.spans ?? const [];
    setState(() => _q = q);
  }

  CivilDate get _effDate => _date ?? _q?.date ?? widget.day;
  int? get _effTime => _timeSet
      ? _time
      : (_q?.hasTime ?? false)
          ? _q!.hour! * 60 + (_q!.minute ?? 0)
          : null;
  TaskRepeat? get _effRepeat => _repeat != null
      ? _repeat!.repeat
      : _q?.repeat == null
          ? null
          : TaskRepeat(_q!.repeat!);

  String _hm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  Future<void> _save() async {
    final raw = _ctrl.text.trim();
    if (raw.isEmpty) return;
    final services = CalioScope.of(context);
    final title =
        (_q?.title.trim().isNotEmpty ?? false) ? _q!.title.trim() : raw;
    final task = CalTask.create(title, due: _effDate);
    // השעה והחזרה נשמרות לפני היצירה - כך הן עוברות גם למזהה מהמקור
    services.repo.setTaskTime(task.id, _effTime);
    final rep = _effRepeat;
    if (rep != null) services.repo.setTaskRepeat(task.id, rep);
    final when = [
      _effDate == _today ? 'היום' : dayShortHe(_effDate),
      if (_effTime != null) _hm(_effTime!),
      if (rep != null) rep.describe(_effDate),
    ].join(' · ');
    setState(() {
      _added = 'נוספה: $title · $when';
      _ctrl.clear();
      _date = null;
      _time = null;
      _timeSet = false;
      _repeat = null;
    });
    _focus.requestFocus();
    await services.tasks.create(task);
    services.reminders?.schedule();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      builder: datePickerScale,
      context: context,
      initialDate: _effDate.toLocalDateTime(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      helpText: 'תאריך יעד',
    );
    if (d != null) setState(() => _date = CivilDate.fromDateTime(d));
  }

  Future<void> _pickTime() async {
    final cur = _effTime ?? 9 * 60;
    final t = await pickTime(
      context,
      initial: TimeOfDay(hour: cur ~/ 60, minute: cur % 60),
      title: 'שעת המשימה',
    );
    if (t != null) {
      setState(() {
        _time = t.hour * 60 + t.minute;
        _timeSet = true;
      });
    }
  }

  Future<void> _pickRepeat() async {
    final r = await showTaskRepeatSheet(
      context,
      current: _effRepeat,
      due: _effDate,
    );
    if (r != null) setState(() => _repeat = r);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    _ctrl.mark = scheme.primaryContainer;
    _ctrl.onMark = scheme.onPrimaryContainer;
    final time = _effTime;
    final rep = _effRepeat;
    Widget chip({
      required Key key,
      required IconData icon,
      required String label,
      required String semantics,
      required bool on,
      required VoidCallback onTap,
      VoidCallback? onClear,
    }) =>
        Semantics(
          button: true,
          label: semantics,
          excludeSemantics: true,
          onTap: onTap,
          customSemanticsActions: onClear == null
              ? null
              : {const CustomSemanticsAction(label: 'הסרה'): onClear},
          child: InputChip(
            key: key,
            avatar: Icon(icon, size: 18),
            label: Text(label),
            selected: on,
            showCheckmark: false,
            onPressed: onTap,
            onDeleted: onClear,
            deleteButtonTooltipMessage: 'הסרה',
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('new-task-field'),
                      controller: _ctrl,
                      focusNode: _focus,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 3,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _save(),
                      decoration: const InputDecoration(
                        labelText: 'משימה חדשה',
                        hintText: 'לקנות חלב מחר ב-10',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey('new-task-save'),
                    tooltip: 'הוספה',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: _save,
                    icon: const Icon(LucideIcons.arrowUp),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  chip(
                    key: const ValueKey('new-task-date'),
                    icon: LucideIcons.calendar,
                    label: _effDate == _today ? 'היום' : dayShortHe(_effDate),
                    semantics: 'תאריך: ${dayLongHe(_effDate)}',
                    on: true,
                    onTap: _pickDate,
                  ),
                  chip(
                    key: const ValueKey('new-task-time'),
                    icon: LucideIcons.clock,
                    label: time == null ? 'שעה' : _hm(time),
                    semantics: time == null ? 'שעה: בלי' : 'שעה: ${_hm(time)}',
                    on: time != null,
                    onTap: _pickTime,
                    onClear: time == null
                        ? null
                        : () => setState(() {
                              _time = null;
                              _timeSet = true;
                            }),
                  ),
                  chip(
                    key: const ValueKey('new-task-repeat'),
                    icon: LucideIcons.repeat,
                    label: rep == null ? 'חזרה' : rep.describe(_effDate),
                    semantics: rep == null
                        ? 'חזרה: לא חוזרת'
                        : 'חזרה: ${rep.describe(_effDate)}',
                    on: rep != null,
                    onTap: _pickRepeat,
                    onClear: rep == null
                        ? null
                        : () => setState(
                              () => _repeat = const RepeatChoice(null),
                            ),
                  ),
                ],
              ),
              if (_added != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.check,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '$_added · אפשר להקליד את הבאה',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
