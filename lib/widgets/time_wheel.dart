import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// בחירת שעה בגלגלים (כמו ביומן של אפל) במקום השעון של המערכת: השעון
/// דוחס שתי טבעות (0-11 ו-12-23) והמספרים עולים זה על זה בטקסט גדול.
/// 24 שעות; דקות בקפיצות של 5 (אם השעה הנוכחית לא עגולה - בקפיצות של 1,
/// כדי ש"אישור" בלי שינוי לא יזיז אותה).
Future<TimeOfDay?> pickTime(BuildContext context,
    {required TimeOfDay initial, String? title}) {
  var value = initial;
  final step = initial.minute % 5 == 0 ? 5 : 1;
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) {
      // הגלגל גדל עם הטקסט, עד פי 2 (שורה אחת לכל מספר, בלי חפיפה)
      final scale =
          math.min(MediaQuery.textScalerOf(c).scale(1), 2.0).clamp(1.0, 2.0);
      final scheme = Theme.of(c).colorScheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title ?? 'שעה',
                      style: Theme.of(c).textTheme.titleLarge),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('ביטול'),
              ),
              const SizedBox(width: 4),
              FilledButton(
                key: const ValueKey('time-wheel-ok'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 44),
                    shape: const StadiumBorder()),
                onPressed: () => Navigator.pop(c, value),
                child: const Text('אישור'),
              ),
            ]),
            const SizedBox(height: 8),
            SizedBox(
              height: 216 * scale,
              child: MediaQuery.withNoTextScaling(
                child: CupertinoTheme(
                  data: CupertinoThemeData(
                    brightness: Theme.of(c).brightness,
                    textTheme: CupertinoTextThemeData(
                      dateTimePickerTextStyle: TextStyle(
                          fontSize: 22 * scale,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  // שעות משמאל, דקות מימין - כמו שעון דיגיטלי
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: CupertinoDatePicker(
                      mode: CupertinoDatePickerMode.time,
                      use24hFormat: true,
                      minuteInterval: step,
                      itemExtent: 34 * scale,
                      initialDateTime: DateTime(
                          2000, 1, 1, initial.hour, initial.minute),
                      onDateTimeChanged: (d) =>
                          value = TimeOfDay(hour: d.hour, minute: d.minute),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
    },
  );
}
