import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/services.dart';

/// זכוכית עדינה כמו ב-One UI של סמסונג: 80% אטום, טשטוש של מה שמאחור וקו
/// בהיר דק בקצה העליון. ב"ניגודיות גבוהה" - אטום לגמרי.
bool glassOn(BuildContext context) =>
    !CalioScope.of(context).settings.highContrast;

/// חלון תחתון עם זכוכית (במקום הרקע האטום של החלון הרגיל).
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (c) => GlassSheet(child: builder(c)),
  );
}

class GlassSheet extends StatelessWidget {
  final Widget child;
  const GlassSheet({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = glassOn(context);
    const radius = BorderRadius.vertical(top: Radius.circular(28));
    final content = Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Padding(padding: const EdgeInsets.only(top: 22), child: child),
          // ידית גרירה
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer.withValues(alpha: glass ? 0.8 : 1),
        borderRadius: radius,
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: glass ? 0.12 : 0),
          ),
        ),
      ),
      child: content,
    );
    return ClipRRect(
      borderRadius: radius,
      child: glass
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: box,
            )
          : box,
    );
  }
}
