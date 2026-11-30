import 'package:flutter/material.dart';

/// לוח בחירת התאריך של המערכת: בטקסט גדול מאוד מספרים דו-ספרתיים נחתכו
/// ("2" במקום 28) והכותרת נקטעה. מגבילים את ההגדלה בתוכו למה שנכנס -
/// עדיין גדול פי 1.8, ושום מספר לא נחתך.
Widget datePickerScale(BuildContext context, Widget? child) =>
    MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.8,
      child: child ?? const SizedBox.shrink(),
    );
