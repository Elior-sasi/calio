import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app.dart';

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
        t: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
      ),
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
    Widget item({
      required AddChoice choice,
      required String label,
      required String short,
      required IconData icon,
      required Color bg,
      required Color fg,
      required Offset to,
    }) =>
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
              // גלולה אחת בצבע הפעולה: הסמל והמילה הם כפתור אחד
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection:
                      dir > 0 ? TextDirection.ltr : TextDirection.rtl,
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(icon, color: fg, size: 22),
                    ),
                    Padding(
                      padding: EdgeInsets.only(
                        left: dir > 0 ? 0 : 18,
                        right: dir > 0 ? 18 : 0,
                      ),
                      child: Text(
                        short,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Stack(
      children: [
        // אירוע - הכי קרוב ל-+ (נפוץ יותר), מוקרא ראשון
        item(
          choice: AddChoice.event,
          label: 'אירוע חדש',
          short: 'אירוע',
          icon: LucideIcons.calendarPlus,
          bg: const Color(0xFF534AB7),
          fg: const Color(0xFFEEEDFE),
          to: Offset(72 * dir, -40),
        ),
        item(
          choice: AddChoice.task,
          label: 'משימה חדשה',
          short: 'משימה',
          icon: LucideIcons.squareCheck,
          bg: const Color(0xFF185FA5),
          fg: const Color(0xFFE6F1FB),
          to: const Offset(0, -92),
        ),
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
                        scheme.primary,
                        scheme.primaryContainer,
                        t.value,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.plus,
                      size: 28,
                      color: Color.lerp(
                        scheme.onPrimary,
                        scheme.onPrimaryContainer,
                        t.value,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
