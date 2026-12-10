import 'package:flutter/material.dart';

import '../../widgets/time_wheel.dart';
import '../../widgets/date_picker_scale.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart' show dangerColor;

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../domain/quick_add.dart';
import '../../domain/task_repeat.dart';
import '../../integrations/reminders.dart' show taskAlertMinutes;
import '../../widgets/page_header.dart';
import '../calendar/event_editor.dart';
import '../shell/home_shell.dart';
import 'task_repeat_sheet.dart';

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});
  @override
  State<TasksPage> createState() => TasksPageState();
}

class TasksPageState extends State<TasksPage> {
  final _quick = TextEditingController();
  final _focus = FocusNode();
  bool _showCompleted = true;

  /// מצב בחירה מרובה (לחיצה ארוכה על משימה).
  final Set<String> _sel = {};
  bool get _selecting => _sel.isNotEmpty;

  /// מחיקה עם אישור למשימה חוזרת (נמחקת כל הסדרה, גם במקור).
  Future<bool> _confirmTrash(List<CalTask> list) async {
    final services = CalioScope.of(context);
    final rec = list.where(services.tasks.isRecurring).toList();
    if (rec.isEmpty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          rec.length == 1
              ? 'למחוק את כל הסדרה?'
              : 'למחוק ${rec.length} סדרות חוזרות?',
        ),
        content: const Text(
          'משימה חוזרת נמחקת עם כל המופעים שלה, גם מהתזכורות של אפל.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('ביטול'),
          ),
          FilledButton(
            // מחיקה באדום (כמו בסמסונג)
            style: FilledButton.styleFrom(
              backgroundColor: dangerColor(c),
              foregroundColor: const Color(0xFF1A0A0A),
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('מחיקה'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _trashMany(List<CalTask> list) async {
    if (list.isEmpty || !await _confirmTrash(list)) return;
    final services = CalioScope.of(context);
    for (final t in list) {
      await services.tasks.trash(t);
    }
    if (!mounted) return;
    setState(_sel.clear);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          list.length == 1
              ? '"${list.first.title}" נמחקה'
              : '${list.length} משימות נמחקו',
        ),
      ),
    );
  }

  /// שעת תזכורת למשימה (כמו בסמסונג).
  Future<void> _pickAlert(CalTask t) async {
    final services = CalioScope.of(context);
    final cur = taskAlertMinutes(services.repo, t.id) ?? 9 * 60;
    final picked = await pickTime(
      context,
      initial: TimeOfDay(hour: cur ~/ 60, minute: cur % 60),
      title: 'שעת תזכורת',
    );
    if (picked == null) return;
    services.repo.setSetting(
      'taskalert:${t.id}',
      '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
    );
    if (t.dueDate == null) {
      services.tasks.save(t.copyWith(dueDate: services.calendar.today));
    }
    services.reminders?.schedule();
  }

  /// חזרה למשימה (כמו ב-Google Tasks): כשמסמנים "בוצע" נוצרת הבאה.
  Future<void> _pickRepeat(CalTask t) async {
    final services = CalioScope.of(context);
    final due = t.dueDate ?? services.calendar.today;
    final r = await showTaskRepeatSheet(
      context,
      current: services.repo.taskRepeat(t.id),
      due: due,
    );
    if (r == null) return;
    services.repo.setTaskRepeat(t.id, r.repeat);
    if (t.dueDate == null && r.repeat != null) {
      services.tasks.save(t.copyWith(dueDate: due));
    }
  }

  void focusQuickAdd() => _focus.requestFocus();

  @override
  void dispose() {
    _quick.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final services = CalioScope.of(context);
    final t = _quick.text.trim();
    if (t.isEmpty) return;
    // אותו משפט כמו ביומן: "לקנות חלב מחר ב-10", "זבל כל יום שני"
    final q = QuickAdd.parse(t, services.calendar.today);
    final task = CalTask.create(
      q.title.trim().isEmpty ? t : q.title.trim(),
      due: q.date ?? services.calendar.today,
    );
    if (q.hasTime) {
      services.repo.setTaskTime(task.id, q.hour! * 60 + (q.minute ?? 0));
    }
    if (q.repeat case final r?) {
      services.repo.setTaskRepeat(task.id, TaskRepeat(r));
    }
    services.tasks.create(task).then((_) => services.reminders?.schedule());
    _quick.clear();
    _focus.requestFocus();
  }

  /// תת-משימות: רשימת צעדים עם סימון, הוספה ומחיקה.
  Future<void> _steps(CalTask task) async {
    final services = CalioScope.of(context);
    final ctrl = TextEditingController();
    var t = task;
    void save(List<Subtask> list) {
      t = t.copyWith(subtasks: list);
      // כל הצעדים בוצעו -> המשימה בוצעה
      final allDone = list.isNotEmpty && list.every((x) => x.done);
      services.tasks.save(t);
      if (allDone && !t.done) services.tasks.setDone(t, true);
    }

    await showModalBottomSheet<void>(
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
            // טקסט גדול / הרבה תתי-משימות: נגלל ולא נחתך
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(t.title, style: Theme.of(c).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  for (var i = 0; i < t.subtasks.length; i++)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: t.subtasks[i].done,
                      title: Text(
                        t.subtasks[i].title,
                        style: t.subtasks[i].done
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                      ),
                      secondary: IconButton(
                        tooltip: 'מחיקת הצעד',
                        icon: const Icon(LucideIcons.x),
                        onPressed: () =>
                            set(() => save([...t.subtasks]..removeAt(i))),
                      ),
                      onChanged: (v) => set(() {
                        final l = [...t.subtasks];
                        l[i] = Subtask(l[i].title, done: v ?? false);
                        save(l);
                      }),
                    ),
                  TextField(
                    controller: ctrl,
                    autofocus: t.subtasks.isEmpty,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'צעד חדש',
                      prefixIcon: Icon(LucideIcons.plus),
                    ),
                    onSubmitted: (v) {
                      if (v.trim().isEmpty) return;
                      set(() => save([...t.subtasks, Subtask(v.trim())]));
                      ctrl.clear();
                    },
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('סיום'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _pickDue(CalTask t) async {
    final services = CalioScope.of(context);
    final initial = (t.dueDate ?? services.calendar.today).toLocalDateTime();
    final d = await showDatePicker(
      builder: datePickerScale,
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      helpText: 'תאריך יעד',
    );
    if (d != null)
      services.tasks.save(t.copyWith(dueDate: CivilDate.fromDateTime(d)));
  }

  /// המרת משימה לאירוע יום שלם בתאריך היעד, ופתיחתו לעריכה.
  void _toEvent(CalTask t) {
    final services = CalioScope.of(context);
    final e = CalEvent.allDayEvent(
      calendarId: 'local-personal',
      title: t.title,
      start: t.dueDate ?? services.calendar.today,
      description: t.notes,
    );
    services.repo.saveEvent(e);
    services.tasks.trash(t);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EventEditorPage(existing: e),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([services.repo, services.tasks]),
      builder: (context, _) {
        final today = services.calendar.today;
        final tasks = services.repo.tasks(includeCompleted: _showCompleted);
        final err = services.tasks.lastError;
        return Column(
          children: [
            // שגיאת סנכרון / מחיקה במקור - לא נבלעת בשקט
            if (err != null)
              Semantics(
                liveRegion: true,
                child: MaterialBanner(
                  leading: Icon(Icons.error_outline, color: scheme.error),
                  content: Text(err),
                  actions: [
                    TextButton(
                      onPressed: () => services.tasks.sync(),
                      child: const Text('לנסות שוב'),
                    ),
                  ],
                ),
              ),
            PageHeader(
              title: Text(
                _selecting ? '${_sel.length} נבחרו' : 'משימות',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              actions: _selecting
                  ? [
                      TextButton(
                        onPressed: () =>
                            setState(() => _sel.addAll(tasks.map((t) => t.id))),
                        child: const Text('בחירת הכל'),
                      ),
                      IconButton(
                        tooltip: 'סיום הבחירה',
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => setState(_sel.clear),
                      ),
                    ]
                  : [
                      PopupMenuButton<String>(
                        tooltip: 'עוד',
                        icon: const Icon(LucideIcons.ellipsisVertical),
                        onSelected: (a) {
                          if (a == 'select') {
                            setState(
                              () => _sel.addAll(tasks.take(1).map((t) => t.id)),
                            );
                          } else if (a == 'clearDone') {
                            _trashMany(
                              services.repo
                                  .tasks()
                                  .where((t) => t.done)
                                  .toList(),
                            );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'select',
                            child: Text('בחירת כמה משימות'),
                          ),
                          PopupMenuItem(
                            value: 'clearDone',
                            child: Text('מחיקת כל המשימות שבוצעו'),
                          ),
                        ],
                      ),
                      IconButton(
                        tooltip: _showCompleted
                            ? 'הסתרת משימות שהושלמו'
                            : 'הצגת משימות שהושלמו',
                        icon: Icon(
                          _showCompleted ? LucideIcons.eye : LucideIcons.eyeOff,
                        ),
                        onPressed: () =>
                            setState(() => _showCompleted = !_showCompleted),
                      ),
                    ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const ValueKey('task-quick-add'),
                controller: _quick,
                focusNode: _focus,
                textInputAction: TextInputAction.done,
                // טקסט גדול: הרמז והמשימה הנכתבת יורדים שורה ולא נחתכים.
                // Enter עדיין מוסיף (done), לא שורה חדשה
                minLines: 1,
                maxLines: 3,
                keyboardType: TextInputType.text,
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(
                  hintText: 'משימה חדשה',
                  hintMaxLines: 1,
                  prefixIcon: const Icon(LucideIcons.plus),
                  suffixIcon: IconButton(
                    tooltip: 'הוספה',
                    icon: const Icon(LucideIcons.cornerDownLeft),
                    onPressed: _add,
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: tasks.isEmpty
                  ? Center(
                      child: Text(
                        'אין משימות',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.only(
                        bottom: contentBottomPadding(context),
                      ),
                      itemCount: tasks.length,
                      itemBuilder: (context, i) {
                        final t = tasks[i];
                        final overdue = !t.done &&
                            t.dueDate != null &&
                            t.dueDate!.isBefore(today);
                        final dueText = t.dueDate == null
                            ? 'ללא תאריך'
                            : t.dueDate == today
                                ? 'היום'
                                : t.dueDate == today.addDays(1)
                                    ? 'מחר'
                                    : '${dayShortHe(t.dueDate!)}${services.settings.showHebrewDate ? ' · ${HebrewDate.fromCivil(t.dueDate!).format(withYear: false)}' : ''}';
                        final recurring = services.tasks.isRecurring(t);
                        final calioRepeat = services.repo.taskRepeat(t.id);
                        final alert = taskAlertMinutes(services.repo, t.id);
                        if (_selecting) {
                          // מצב בחירה: הקשה מסמנת / מבטלת סימון
                          return CheckboxListTile(
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _sel.contains(t.id),
                            onChanged: (v) => setState(
                              () => v == true
                                  ? _sel.add(t.id)
                                  : _sel.remove(t.id),
                            ),
                            title: Text(t.title),
                            subtitle: Text(dueText),
                          );
                        }
                        return Dismissible(
                          key: ValueKey(t.id),
                          background: Container(color: scheme.errorContainer),
                          confirmDismiss: (_) => _confirmTrash([t]),
                          onDismissed: (_) {
                            final remote = t.id.contains(':');
                            services.tasks.trash(t);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                // נעלם לבד (עם "ביטול" Flutter משאיר אותו עד לחיצה)
                                persist: false,
                                duration: const Duration(seconds: 5),
                                content: Text('"${t.title}" נמחקה'),
                                action: remote
                                    ? null
                                    : SnackBarAction(
                                        label: 'ביטול',
                                        onPressed: () =>
                                            services.repo.restoreTask(t.id),
                                      ),
                              ),
                            );
                          },
                          // לחיצה ארוכה: מצב בחירה של כמה משימות (כמו בסמסונג)
                          child: Semantics(
                            onLongPressHint: 'בחירה של כמה משימות',
                            child: GestureDetector(
                              onLongPress: () => setState(() => _sel.add(t.id)),
                              child: CheckboxListTile(
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                value: t.done,
                                onChanged: (v) =>
                                    services.tasks.setDone(t, v ?? false),
                                title: Text(
                                  t.title,
                                  style: t.done
                                      ? TextStyle(
                                          decoration:
                                              TextDecoration.lineThrough,
                                          color: scheme.onSurfaceVariant,
                                        )
                                      : null,
                                ),
                                subtitle: Text(
                                  [
                                    overdue ? '$dueText · באיחור' : dueText,
                                    if (alert != null)
                                      'תזכורת ${(alert ~/ 60).toString().padLeft(2, '0')}:${(alert % 60).toString().padLeft(2, '0')}',
                                    if (calioRepeat != null)
                                      calioRepeat.describe(t.dueDate ?? today)
                                    else if (recurring)
                                      'חוזרת',
                                    if (t.subtasks.isNotEmpty)
                                      '${t.subtasks.where((x) => x.done).length}/${t.subtasks.length} צעדים',
                                  ].join(' · '),
                                  style: overdue
                                      ? TextStyle(
                                          color: scheme.error,
                                          fontWeight: FontWeight.w600,
                                        )
                                      : null,
                                ),
                                secondary: PopupMenuButton<String>(
                                  tooltip: 'פעולות',
                                  icon: const Icon(
                                    LucideIcons.ellipsisVertical,
                                  ),
                                  onSelected: (a) {
                                    switch (a) {
                                      case 'tomorrow':
                                        services.repo.postponeTask(t, today);
                                      case 'date':
                                        _pickDue(t);
                                      case 'delete':
                                        _trashMany([t]);
                                      case 'alert':
                                        _pickAlert(t);
                                      case 'event':
                                        _toEvent(t);
                                      case 'steps':
                                        _steps(t);
                                      case 'repeat':
                                        _pickRepeat(t);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'steps',
                                      child: Text('צעדים (תת-משימות)'),
                                    ),
                                    PopupMenuItem(
                                      value: 'tomorrow',
                                      child: Text('דחייה למחר'),
                                    ),
                                    PopupMenuItem(
                                      value: 'date',
                                      child: Text('בחירת תאריך'),
                                    ),
                                    PopupMenuItem(
                                      value: 'alert',
                                      child: Text('שעת תזכורת'),
                                    ),
                                    PopupMenuItem(
                                      value: 'repeat',
                                      child: Text('חזרה'),
                                    ),
                                    PopupMenuItem(
                                      value: 'event',
                                      child: Text('המרה לאירוע'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('מחיקה'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            // פעולות על המשימות שנבחרו
            if (_selecting)
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: contentBottomPadding(context) / 2,
                  ),
                  child: Row(
                    children: [
                      for (final (icon, label, act) in [
                        (LucideIcons.check, 'בוצע', 'done'),
                        (LucideIcons.calendar, 'תאריך', 'date'),
                        (LucideIcons.trash2, 'מחיקה', 'delete'),
                      ])
                        Expanded(
                          child: TextButton.icon(
                            icon: Icon(icon),
                            label: Text(label),
                            onPressed: () async {
                              final chosen = tasks
                                  .where((t) => _sel.contains(t.id))
                                  .toList();
                              switch (act) {
                                case 'done':
                                  for (final t in chosen) {
                                    services.tasks.setDone(t, true);
                                  }
                                  setState(_sel.clear);
                                case 'date':
                                  final d = await showDatePicker(
                                    builder: datePickerScale,
                                    context: context,
                                    initialDate: services.calendar.today
                                        .toLocalDateTime(),
                                    firstDate: DateTime(1900),
                                    lastDate: DateTime(2200),
                                    helpText: 'תאריך יעד',
                                  );
                                  if (d == null) return;
                                  for (final t in chosen) {
                                    services.tasks.save(
                                      t.copyWith(
                                        dueDate: CivilDate.fromDateTime(d),
                                      ),
                                    );
                                  }
                                  setState(_sel.clear);
                                case 'delete':
                                  await _trashMany(chosen);
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
