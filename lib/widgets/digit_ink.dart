import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// גבולות הדיו האמיתיים של מספרי הימים 1-31 (לא תיבת השורה ולא ה-baseline):
/// כל מספר מצויר פעם אחת בגודל 100 ונסרק פיקסל-פיקסל. התוצאה (ביחס לפינת
/// הטקסט, ביחידות של גופן 100) משמשת לגודל אחיד ולמרכוז אופטי מדויק.
class DigitInk {
  static const _probe = 100.0;
  static final ready = ValueNotifier<int>(0);
  static final _ink = <String, Map<int, Rect>>{};
  static final _rad = <String, Map<int, double>>{};
  static final _pending = <String>{};

  static String _key(TextStyle s) =>
      '${s.fontFamily}|${s.fontFamilyFallback?.join(",")}|${s.fontWeight}';

  /// דיו של מספר היום בגודל 100, או null עד שהמדידה מסתיימת.
  static Rect? ink(TextStyle style, int day) => _ink[_key(style)]?[day];

  static Map<int, Rect>? all(TextStyle style) => _ink[_key(style)];

  /// רדיוס הדיו: המרחק הגדול ביותר ממרכז תיבת הדיו לפיקסל צבוע (בגודל 100).
  /// עיגול ברדיוס הזה מכיל את המספר כולו - בלי הפינות הריקות של התיבה.
  static Map<int, double>? radii(TextStyle style) => _rad[_key(style)];

  /// מודד (פעם אחת לגופן) ומעדכן את [ready] כשמסתיים.
  /// [force] - מדידה גם אם מדידה אחרת כבר רצה (לבדיקות, שבהן המדידה מתוך
  /// הציור תקועה בזמן המדומה).
  static Future<void> measure(TextStyle style, {bool force = false}) async {
    final k = _key(style);
    if (_ink.containsKey(k)) return;
    if (!_pending.add(k) && !force) return;
    try {
      final out = <int, Rect>{};
      final rad = <int, double>{};
      for (var d = 1; d <= 31; d++) {
        final r = await _measureOne('$d', style);
        if (r != null) {
          out[d] = r.$1;
          rad[d] = r.$2;
        } else {
          debugPrint('DigitInk: no ink for $d');
        }
      }
      if (out.length == 31) {
        _rad[k] = rad;
        _ink[k] = out;
        ready.value++;
      }
    } catch (e) {
      // בלי מדידה נשארים עם ההערכה (גובה ספרה 0.72 מהגופן)
      debugPrint('DigitInk: $e');
    } finally {
      _pending.remove(k);
    }
  }

  static Future<(Rect, double)?> _measureOne(String s, TextStyle style) async {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: style.copyWith(fontSize: _probe),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    const pad = 30.0;
    final w = (tp.width + pad * 2).ceil(), h = (tp.height + pad * 2).ceil();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    tp.paint(c, const Offset(pad, pad));
    tp.dispose();
    final img = await rec.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    img.dispose();
    if (data == null) return null;
    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (data.getUint8((y * w + x) * 4 + 3) > 96) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return null;
    // רדיוס: ממרכז התיבה לפינה הרחוקה של כל פיקסל צבוע
    final cx = (minX + maxX + 1) / 2, cy = (minY + maxY + 1) / 2;
    var r2 = 0.0;
    for (var y = minY; y <= maxY; y++) {
      for (var x = minX; x <= maxX; x++) {
        if (data.getUint8((y * w + x) * 4 + 3) > 96) {
          final dx = math.max((x - cx).abs(), (x + 1 - cx).abs());
          final dy = math.max((y - cy).abs(), (y + 1 - cy).abs());
          final d2 = dx * dx + dy * dy;
          if (d2 > r2) r2 = d2;
        }
      }
    }
    return (
      Rect.fromLTRB(minX - pad, minY - pad, maxX + 1 - pad, maxY + 1 - pad),
      math.sqrt(r2),
    );
  }

  /// גודל גופן אחיד לכל 1-31 בעיגול בקוטר [d].
  static double fontSizeFor(double d, Map<int, Rect>? ink) {
    // גובה הספרות עד 70% מהקוטר ורוחב המספר הרחב (דו-ספרתי) עד 72% - מרווח
    // מאוזן מכל הצדדים; אותו גודל לכל 1-31
    if (ink == null) {
      return math.min(0.70 * d / 0.72, 0.72 * d / 1.24);
    }
    final maxH = ink.values.map((r) => r.height).reduce(math.max) / _probe;
    final maxW = ink.values.map((r) => r.width).reduce(math.max) / _probe;
    return math.min(0.70 * d / maxH, 0.72 * d / maxW);
  }
}

/// מצייר את מספר היום כך שמרכז הדיו שלו (לא תיבת הטקסט) במרכז העיגול.
class DigitInkPainter extends CustomPainter {
  final String text;
  final TextStyle style;
  final double fontSize;
  final Rect? ink; // בגודל 100
  DigitInkPainter(this.text, this.style, this.fontSize, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(fontSize: fontSize),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final k = fontSize / 100;
    // בלי מדידה: הספרות יושבות על ה-baseline, גובהן ~0.72 מהגופן
    final center = ink != null
        ? ink!.center * k
        : Offset(
            tp.width / 2,
            tp.computeDistanceToActualBaseline(TextBaseline.alphabetic) -
                fontSize * 0.36,
          );
    tp.paint(canvas, size.center(Offset.zero) - center);
    tp.dispose();
  }

  @override
  bool shouldRepaint(DigitInkPainter o) =>
      o.text != text ||
      o.fontSize != fontSize ||
      o.ink != ink ||
      o.style != style;
}
