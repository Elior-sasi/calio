import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../../widgets/page_header.dart';
import '../calendar/event_editor.dart';
import '../shell/home_shell.dart';

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});
  @override
  State<TasksPage> createState() => TasksPageState();
}

class TasksPageState extends State<TasksPage> {
  final _quick = TextEditingController();
  final _focus = FocusNode();
  bool _showCompleted = true;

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
    services.tasks.create(CalTask.create(t, due: services.calendar.today));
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
                16, 0, 16, 16 + MediaQuery.viewInsetsOf(c).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(t.title, style: Theme.of(c).textTheme.titleLarge),
              const SizedBox(height: 8),
              for (var i = 0; i < t.subtasks.length; i++)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: t.subtasks[i].done,
                  title: Text(t.subtasks[i].title,
                      style: t.subtasks[i].done
                          ? const TextStyle(
                              decoration: TextDecoration.lineThrough)
                          : null),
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
                    labelText: 'צעד חדש', prefixIcon: Icon(LucideIcons.plus)),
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
            ]),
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
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => EventEditorPage(existing: e),
      fullscreenDialog: true,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: services.repo,
      builder: (context, _) {
        final today = services.calendar.today;
        final tasks = services.repo.tasks(includeCompleted: _showCompleted);
        return Column(
          children: [
            PageHeader(
              title: Text('משימות',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700)),
              actions: [
                IconButton(
                  tooltip: _showCompleted
                      ? 'הסתרת משימות שהושלמו'
                      : 'הצגת משימות שהושלמו',
                  icon: Icon(
                      _showCompleted ? LucideIcons.eye : LucideIcons.eyeOff),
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
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(
                  hintText: 'משימה חדשה להיום',
                  prefixIcon: const Icon(LucideIcons.plus),
                  suffixIcon: IconButton(
                      tooltip: 'הוספה',
                      icon: const Icon(LucideIcons.cornerDownLeft),
                      onPressed: _add),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: tasks.isEmpty
                  ? Center(
                      child: Text('אין משימות',
                          style: TextStyle(color: scheme.onSurfaceVariant)))
                  : ListView.builder(
                      padding: EdgeInsets.only(
                          bottom: contentBottomPadding(context)),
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
                        return Dismissible(
                          key: ValueKey(t.id),
                          background: Container(color: scheme.errorContainer),
                          onDismissed: (_) {
                            final remote = t.id.contains(':');
                            services.tasks.trash(t);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('"${t.title}" נמחקה'),
                              action: remote
                                  ? null
                                  : SnackBarAction(
                                      label: 'ביטול',
                                      onPressed: () =>
                                          services.repo.restoreTask(t.id)),
                            ));
                          },
                          child: CheckboxListTile(
                            controlAffinity: ListTileControlAffinity.leading,
                            value: t.done,
                            onChanged: (v) =>
                                services.tasks.setDone(t, v ?? false),
                            title: Text(
                              t.title,
                              style: t.done
                                  ? TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                      color: scheme.onSurfaceVariant)
                                  : null,
                            ),
                            subtitle: Text(
                                [
                                  overdue ? '$dueText · באיחור' : dueText,
                                  if (t.subtasks.isNotEmpty)
                                    '${t.subtasks.where((x) => x.done).length}/${t.subtasks.length} צעדים',
                                ].join(' · '),
                                style: overdue
                                    ? TextStyle(
                                        color: scheme.error,
                                        fontWeight: FontWeight.w600)
                                    : null),
                            secondary: PopupMenuButton<String>(
                              tooltip: 'פעולות',
                              icon: const Icon(LucideIcons.ellipsisVertical),
                              onSelected: (a) {
                                switch (a) {
                                  case 'tomorrow':
                                    services.repo.postponeTask(t, today);
                                  case 'date':
                                    _pickDue(t);
                                  case 'delete':
                                    services.tasks.trash(t);
                                  case 'event':
                                    _toEvent(t);
                                  case 'steps':
                                    _steps(t);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 'steps',
                                    child: Text('צעדים (תת-משימות)')),
                                PopupMenuItem(
                                    value: 'tomorrow',
                                    child: Text('דחייה למחר')),
                                PopupMenuItem(
                                    value: 'date', child: Text('בחירת תאריך')),
                                PopupMenuItem(
                                    value: 'event', child: Text('המרה לאירוע')),
                                PopupMenuItem(
                                    value: 'delete', child: Text('מחיקה')),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
