import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';

/// מה נבחר בקשת של ה-+.
enum AddChoice { event, task }

/// ה-+ נפתח לקשת: אירוע (סגול, הכי קרוב ל-+) ומשימה (כחול, מעליו), כל אחד
/// עם תווית במילים. לחיצה על הרקע או על ה-× סוגרת. "הפחתת תנועה" - בלי אנימציה.
/// [fab] - המלבן של ה-+ על המסך.
Future<AddChoice?> showAddArc(BuildContext context, Rect fab) {
  return showGeneralDialog<AddChoice>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'סגירה',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: motion(context, const Duration(milliseconds: 280)),
    pageBuilder: (context, _, __) => const SizedBox.shrink(),
    // Material - בלעדיו הטקסט יוצא בגופן ברירת המחדל עם קו תחתון צהוב כפול
    transitionBuilder: (context, anim, _, __) => Material(
      type: MaterialType.transparency,
      child: _AddArc(
          fab: fab,
          t: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
    ),
  );
}

class _AddArc extends StatelessWidget {
  final Rect fab;
  final Animation<double> t;
  const _AddArc({required this.fab, required this.t});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // הקשת יוצאת מה-+ לכיוון מרכז המסך (ב-RTL ה-+ משמאל - הקשת ימינה ולמעלה)
    final dir =
        fab.center.dx < MediaQuery.sizeOf(context).width / 2 ? 1.0 : -1.0;
    Widget item(
            {required AddChoice choice,
            required String label,
            required String short,
            required IconData icon,
            required Color bg,
            required Color fg,
            required Offset to}) =>
        AnimatedBuilder(
          animation: t,
          builder: (context, child) {
            final v = t.value;
            final c = fab.center + to * v;
            return Positioned(
              // הנקודה = מרכז העיגול; התווית לצידו (לכיוון מרכז המסך)
              left: dir > 0 ? c.dx - 24 : null,
              right:
                  dir > 0 ? null : MediaQuery.sizeOf(context).width - c.dx - 24,
              top: c.dy - 24,
              child: Opacity(
                opacity: v.clamp(0.0, 1.0),
                child: Transform.scale(scale: 0.4 + 0.6 * v, child: child),
              ),
            );
          },
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            child: GestureDetector(
              key: ValueKey('arc-${choice.name}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(choice),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: dir > 0 ? TextDirection.ltr : TextDirection.rtl,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration:
                        BoxDecoration(color: bg, shape: BoxShape.circle),
                    child: Icon(icon, color: fg, size: 22),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8)),
                    child: Text(short,
                        style:
                            TextStyle(color: scheme.onSurface, fontSize: 15)),
                  ),
                ],
              ),
            ),
          ),
        );

    return Stack(children: [
      // אירוע - הכי קרוב ל-+ (נפוץ יותר), מוקרא ראשון
      item(
          choice: AddChoice.event,
          label: 'אירוע חדש',
          short: 'אירוע',
          icon: LucideIcons.calendarPlus,
          bg: const Color(0xFF534AB7),
          fg: const Color(0xFFEEEDFE),
          to: Offset(72 * dir, -40)),
      item(
          choice: AddChoice.task,
          label: 'משימה חדשה',
          short: 'משימה',
          icon: LucideIcons.squareCheck,
          bg: const Color(0xFF185FA5),
          fg: const Color(0xFFE6F1FB),
          to: const Offset(0, -92)),
      // ה-+ הופך ל-× (סיבוב) במקום שלו
      Positioned.fromRect(
        rect: fab,
        child: Semantics(
          button: true,
          label: 'סגירה',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: AnimatedBuilder(
              animation: t,
              builder: (context, _) => Transform.rotate(
                angle: t.value * 0.785398,
                child: Container(
                  decoration: BoxDecoration(
                      color: Color.lerp(
                          scheme.primary, scheme.primaryContainer, t.value),
                      shape: BoxShape.circle),
                  child: Icon(LucideIcons.plus,
                      size: 28,
                      color: Color.lerp(scheme.onPrimary,
                          scheme.onPrimaryContainer, t.value)),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// משימה חדשה מהיומן: שורה אחת, ליום הנבחר.
Future<void> showNewTaskSheet(BuildContext context, CivilDate due) async {
  final services = CalioScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final t = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _NewTaskSheet(),
  );
  if (t == null || t.isEmpty) return;
  services.tasks.create(CalTask.create(t, due: due));
  messenger.showSnackBar(SnackBar(content: Text('נוספה משימה: $t')));
}

class _NewTaskSheet extends StatefulWidget {
  const _NewTaskSheet();
  @override
  State<_NewTaskSheet> createState() => _NewTaskSheetState();
}

class _NewTaskSheetState extends State<_NewTaskSheet> {
  // ה-controller חי כל עוד הגיליון חי - גם בזמן אנימציית הסגירה.
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            header: true,
            child: Text('משימה חדשה',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('new-task-field'),
            controller: _ctrl,
            autofocus: true,
            minLines: 1,
            maxLines: 3,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
                hintText: 'מה צריך לעשות?', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: _save,
                child: const Text('הוספה')),
          ),
        ]),
      ),
    );
  }
}
