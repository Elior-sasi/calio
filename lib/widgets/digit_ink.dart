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
  static final _pending = <String>{};

  static String _key(TextStyle s) =>
      '${s.fontFamily}|${s.fontFamilyFallback?.join(",")}|${s.fontWeight}';

  /// דיו של מספר היום בגודל 100, או null עד שהמדידה מסתיימת.
  static Rect? ink(TextStyle style, int day) => _ink[_key(style)]?[day];

  static Map<int, Rect>? all(TextStyle style) => _ink[_key(style)];

  /// מודד (פעם אחת לגופן) ומעדכן את [ready] כשמסתיים.
  /// [force] - מדידה גם אם מדידה אחרת כבר רצה (לבדיקות, שבהן המדידה מתוך
  /// הציור תקועה בזמן המדומה).
  static Future<void> measure(TextStyle style, {bool force = false}) async {
    final k = _key(style);
    if (_ink.containsKey(k)) return;
    if (!_pending.add(k) && !force) return;
    try {
      final out = <int, Rect>{};
      for (var d = 1; d <= 31; d++) {
        final r = await _measureOne('$d', style);
        if (r != null) {
          out[d] = r;
        } else {
          debugPrint('DigitInk: no ink for $d');
        }
      }
      if (out.length == 31) {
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

  static Future<Rect?> _measureOne(String s, TextStyle style) async {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style.copyWith(fontSize: _probe)),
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
    return Rect.fromLTRB(
        minX - pad, minY - pad, maxX + 1 - pad, maxY + 1 - pad);
  }

  /// גודל גופן אחיד לכל 1-31 בעיגול בקוטר [d]: גובה הספרות 70% מהקוטר,
  /// אלא אם מספר דו-ספרתי לא נכנס בעיגול - אז הגדול ביותר שבו כל המספרים
  /// נכנסים (פינות הדיו בתוך 96% מהרדיוס, מרווח מאוזן מכל צד).
  static double fontSizeFor(double d, Map<int, Rect>? ink) {
    if (ink == null) {
      // הערכה עד שהמדידה מסתיימת: ספרה ~0.72 גובה, ~0.62 רוחב מהגופן
      final byH = 0.70 * d / 0.72;
      final byW = 0.96 * d / math.sqrt(math.pow(1.24, 2) + math.pow(0.72, 2));
      return math.min(byH, byW);
    }
    final maxH = ink.values.map((r) => r.height).reduce(math.max) / _probe;
    var f = 0.70 * d / maxH;
    for (final r in ink.values) {
      final half =
          math.sqrt(math.pow(r.width / 2, 2) + math.pow(r.height / 2, 2)) /
              _probe;
      f = math.min(f, 0.96 * (d / 2) / half);
    }
    return f;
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
      text: TextSpan(text: text, style: style.copyWith(fontSize: fontSize)),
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
                fontSize * 0.36);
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
