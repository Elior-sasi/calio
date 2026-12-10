import 'package:flutter/material.dart';

/// פס אנכי מקווקו - סימון לאירוע לא ודאי (המשמעות נאמרת גם בקורא המסך).
class DashedBar extends StatelessWidget {
  final Color color;
  final double width;
  final double? height;
  const DashedBar({
    super.key,
    required this.color,
    this.width = 3,
    this.height,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: _DashPainter(color)),
      );
}

class _DashPainter extends CustomPainter {
  final Color color;
  _DashPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final dash = (size.width * 1.6).clamp(3.0, 6.0);
    final gap = dash * 0.7;
    for (var y = 0.0; y < size.height; y += dash + gap) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          0,
          y,
          size.width,
          (y + dash).clamp(0, size.height),
          Radius.circular(size.width / 2),
        ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// נקודות צבע של קטגוריות (עד 3, ואחריהן "+N").
class CategoryDots extends StatelessWidget {
  final List<Color> colors;
  final double size;
  final Color? outline;
  const CategoryDots({
    super.key,
    required this.colors,
    this.size = 6,
    this.outline,
  });

  @override
  Widget build(BuildContext context) {
    if (colors.isEmpty) return const SizedBox.shrink();
    final shown = colors.take(3).toList();
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in shown)
            Container(
              width: size,
              height: size,
              margin: EdgeInsetsDirectional.only(end: size / 3),
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: outline == null
                    ? null
                    : Border.all(color: outline!, width: 1),
              ),
            ),
        ],
      ),
    );
  }
}
