import 'dart:math' as math;

import 'package:flutter/material.dart';

/// לוח בחירת התאריך של המערכת בטקסט גדול: מספרים דו-ספרתיים נשברו לשתי שורות
/// ("2" במקום 28) והכותרת ("יום ה׳, 28 בינו׳") נקטעה.
/// במקום תקרה קבועה (שלא התאימה לכל מסך וגופן), מודדים בזמן ריצה בגופן
/// האמיתי: ההגדלה היא הכי גדולה שבה "28" עוד נכנס בתא של יום, והכותרת
/// מקבלת גודל אות שנכנס בשורה אחת.
Widget datePickerScale(BuildContext context, Widget? child) {
  final mq = MediaQuery.of(context);
  final theme = Theme.of(context);
  final user = mq.textScaler.scale(100) / 100;
  final base = DefaultTextStyle.of(context).style;

  double widthOf(String s, TextStyle st) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: base.merge(st)),
      textDirection: TextDirection.rtl,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  // רוחב החלון (כמו בקוד של Flutter): 360 כפול ההגדלה, ולא יותר מהמסך
  // פחות 16 מכל צד
  double dialogWidth(double k) => math.min(360 * k, mq.size.width - 32);

  // מספר יום: הדו-ספרתי הרחב ביותר, עם מרווח ביטחון
  final dayStyle = theme.datePickerTheme.dayStyle ?? theme.textTheme.bodyLarge!;
  final digits = [
    for (final s in ['28', '20', '30', '08', '00'])
      widthOf(s, dayStyle.copyWith(fontWeight: FontWeight.w700)),
  ].reduce(math.max);
  var k = user;
  for (var i = 0; i < 40 && k > 1.0; i++) {
    // תא: שביעית מהרוחב פחות 12 מכל צד; בתוכו ריפוד 4 מכל צד
    final cell = (dialogWidth(k) - 24) / 7;
    if (digits * k <= cell - 8 - 4) break;
    k -= 0.05;
  }
  k = math.max(1.0, math.min(k, user));

  // כותרת: גודל אות שבו התאריך הארוך ביותר נכנס בשורה אחת
  final head = theme.datePickerTheme.headerHeadlineStyle ??
      theme.textTheme.headlineLarge!;
  final headSize = head.fontSize ?? 32;
  final headAvail = dialogWidth(k) - 24 - 12 - 48 - 8;
  final sample = [
    for (final s in [
      'יום ה׳, 28 בספט׳',
      'יום ש׳, 30 בנוב׳',
      'יום ד׳, 28 בדצמ׳',
    ])
      widthOf(s, head.copyWith(fontSize: 1)),
  ].reduce(math.max);
  // הכותרת מוגדלת אצל Flutter עד פי 1.4 (יש בה כפתור עריכה)
  final headScale = math.min(k, 1.4);
  final fitted = math.min(headSize, headAvail / (sample * headScale) - 0.2);

  return MediaQuery(
    data: mq.copyWith(textScaler: TextScaler.linear(k)),
    child: Theme(
      data: theme.copyWith(
        datePickerTheme: theme.datePickerTheme.copyWith(
          headerHeadlineStyle: head.copyWith(fontSize: fitted),
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    ),
  );
}
