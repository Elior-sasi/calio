import 'package:flutter/material.dart';

/// לוגו Calio לפי הגאומטריה בסעיף 2 ו-2.1 (פסים מלבניים עם פינות מעוגלות קלות).
/// מקור SVG ניתן לעריכה: assets/brand/calio_logo_{light,dark}.svg (נוצר ע״י tool/gen_logo.py).
class CalioLogo extends StatelessWidget {
  final double size;
  final Brightness? brightness;
  const CalioLogo({super.key, this.size = 64, this.brightness});

  @override
  Widget build(BuildContext context) {
    final b = brightness ?? Theme.of(context).brightness;
    return Semantics(
      label: 'לוגו Calio',
      image: true,
      // אותו אייקון כמו של האפליקציה (בלי שוליים), בגרסה כהה או בהירה לפי מצב התצוגה
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.225),
        child: Image.asset(
          b == Brightness.dark
              ? 'assets/brand/calio_icon_dark_1024.png'
              : 'assets/brand/calio_icon_light_1024.png',
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

class CalioLogoPainter extends CustomPainter {
  final bool dark;

  /// התקדמות כניסת שלושת הפסים (0 = מחוץ ללוגו ושקוף, 1 = במקום). null = במקום.
  final List<double>? barProgress;
  const CalioLogoPainter({required this.dark, this.barProgress});

  // מיקומים באחוזים בתוך הגיליון: שמאל, עליון, רוחב (סעיף 2).
  static const bgEvents = [
    (63.0, 34.0, 34.0, Color(0xFF419CF5)),
    (23.0, 59.0, 34.0, Color(0xFF9675ED)),
    (3.0, 84.0, 15.0, Color(0xFFF2C14E)),
    (63.0, 84.0, 34.0, Color(0xFF38C9A5)),
  ];
  static const bgEventHeight = 9.0;
  static const bars = [
    (27.0, 32.0, Color(0xFF419CF5)),
    (17.0, 49.0, Color(0xFF9675ED)),
    (31.0, 66.0, Color(0xFF38C9A5)),
  ];
  static const barWidth = 50.0, barHeight = 13.0, barRadiusFactor = 0.18;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(s * 0.23),
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF344769), Color(0xFF1B2845)]
              : const [Color(0xFFFFFFFF), Color(0xFFDCE7FA)],
        ).createShader(Offset.zero & size),
    );

    // הגיליון ממלא את כל הסמל, בלי מסגרת (כמו סמל האפליקציה החדש)
    final sheet = Offset.zero & size;
    final sheetR = outer;
    canvas.save();
    canvas.clipRRect(sheetR);
    canvas.drawRect(
      sheet,
      Paint()..color = dark ? const Color(0xFF253550) : Colors.white,
    );

    final headerH = sheet.height * 0.25;
    canvas.drawRect(
      Rect.fromLTWH(sheet.left, sheet.top, sheet.width, headerH),
      Paint()
        ..shader =
            const LinearGradient(colors: [Color(0xFF8265ED), Color(0xFF398EF5)])
                .createShader(
          Rect.fromLTWH(sheet.left, sheet.top, sheet.width, headerH),
        ),
    );

    // רשת 5x3
    final grid = Paint()
      ..color = const Color(0x558298BD)
      ..strokeWidth = s * 0.006;
    final bodyTop = sheet.top + headerH;
    final bodyH = sheet.height - headerH;
    for (var c = 1; c < 5; c++) {
      final x = sheet.left + sheet.width * c / 5;
      canvas.drawLine(Offset(x, bodyTop), Offset(x, sheet.bottom), grid);
    }
    for (var r = 1; r < 3; r++) {
      final y = bodyTop + bodyH * r / 3;
      canvas.drawLine(Offset(sheet.left, y), Offset(sheet.right, y), grid);
    }

    Rect pct(double l, double t, double w, double h) => Rect.fromLTWH(
          sheet.left + sheet.width * l / 100,
          sheet.top + sheet.height * t / 100,
          sheet.width * w / 100,
          sheet.height * h / 100,
        );

    for (final e in bgEvents) {
      final r = pct(e.$1, e.$2, e.$3, bgEventHeight);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(r.height * barRadiusFactor)),
        Paint()..color = e.$4.withValues(alpha: 0.7),
      );
    }
    for (var i = 0; i < bars.length; i++) {
      final b = bars[i];
      final p = barProgress?[i] ?? 1.0;
      if (p <= 0) continue;
      final r = pct(
        b.$1,
        b.$2,
        barWidth,
        barHeight,
      ).shift(Offset(-(1 - p) * sheet.width * 0.6, 0));
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(r.height * barRadiusFactor)),
        Paint()..color = b.$3.withValues(alpha: p.clamp(0.0, 1.0)),
      );
    }
    canvas.restore();

    // השתקפות זכוכית עדינה 30%
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.center,
          colors: [
            Colors.white.withValues(alpha: 0.30),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(CalioLogoPainter old) =>
      old.dark != dark || old.barProgress != barProgress;
}

/// שם המותג ב-Outfit SemiBold.
class CalioWordmark extends StatelessWidget {
  final double fontSize;
  const CalioWordmark({super.key, this.fontSize = 28});
  @override
  Widget build(BuildContext context) => Text(
        'Calio',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontFamily: 'Outfit',
          fontWeight: FontWeight.w600,
          fontSize: fontSize,
        ),
      );
}

/// סמל שבת ייעודי: שני נרות דולקים, באותו עובי קו של Lucide (2/24).
class ShabbatCandlesIcon extends StatelessWidget {
  final double? size;
  final Color? color;
  final String? semanticLabel;
  const ShabbatCandlesIcon({
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    final icon = CustomPaint(size: Size.square(s), painter: CandlesPainter(c));
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(label: semanticLabel, image: true, child: icon);
  }
}

class CandlesPainter extends CustomPainter {
  final Color color;
  CandlesPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final x in [8.0, 16.0]) {
      // גוף הנר
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB((x - 2) * k, 11 * k, (x + 2) * k, 21 * k),
          Radius.circular(1 * k),
        ),
        p,
      );
      // פתיל
      canvas.drawLine(Offset(x * k, 11 * k), Offset(x * k, 9.5 * k), p);
      // להבה
      final f = Path()
        ..moveTo(x * k, 2.5 * k)
        ..quadraticBezierTo((x + 2.2) * k, 5.2 * k, x * k, 7.5 * k)
        ..quadraticBezierTo((x - 2.2) * k, 5.2 * k, x * k, 2.5 * k);
      canvas.drawPath(f, p);
    }
    // בסיס
    canvas.drawLine(Offset(3 * k, 21 * k), Offset(21 * k, 21 * k), p);
  }

  @override
  bool shouldRepaint(CandlesPainter old) => old.color != color;
}

/// סמל הבדלה: שלושה כוכבים (צאת הכוכבים), באותו עובי קו של Lucide.
class HavdalahStarsIcon extends StatelessWidget {
  final double? size;
  final Color? color;
  final String? semanticLabel;
  const HavdalahStarsIcon({
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    final icon = CustomPaint(size: Size.square(s), painter: StarsPainter(c));
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(label: semanticLabel, image: true, child: icon);
  }
}

class StarsPainter extends CustomPainter {
  final Color color;
  StarsPainter(this.color);

  /// כוכב נוצץ בעל 4 קצוות (כמו ✨).
  Path _sparkle(double cx, double cy, double r) {
    final k = r * 0.28;
    return Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + k, cy - k, cx + r, cy)
      ..quadraticBezierTo(cx + k, cy + k, cx, cy + r)
      ..quadraticBezierTo(cx - k, cy + k, cx - r, cy)
      ..quadraticBezierTo(cx - k, cy - k, cx, cy - r)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * u
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_sparkle(9.5 * u, 14 * u, 7.5 * u), p);
    canvas.drawPath(_sparkle(18.5 * u, 5.5 * u, 3.5 * u), p);
    canvas.drawPath(_sparkle(19 * u, 17.5 * u, 2.6 * u), p);
  }

  @override
  bool shouldRepaint(StarsPainter old) => old.color != color;
}
