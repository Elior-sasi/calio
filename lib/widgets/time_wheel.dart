import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// בחירת שעה כמו ביומן של אפל: גלגלים (24 שעות, קפיצות של 5 דקות) ומעליהם
/// השעה הנבחרת בגדול - הקשה עליה פותחת מקלדת מספרים להקלדה מדויקת
/// ("1623" = 16:23, לזמני שבת ושעות לא עגולות). במקום השעון של המערכת,
/// שבטקסט גדול שתי הטבעות שלו עלו זו על זו.
Future<TimeOfDay?> pickTime(
  BuildContext context, {
  required TimeOfDay initial,
  String? title,
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => _TimeWheelSheet(initial: initial, title: title ?? 'שעה'),
  );
}

String _hhmm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _TimeWheelSheet extends StatefulWidget {
  final TimeOfDay initial;
  final String title;
  const _TimeWheelSheet({required this.initial, required this.title});

  @override
  State<_TimeWheelSheet> createState() => _TimeWheelSheetState();
}

class _TimeWheelSheetState extends State<_TimeWheelSheet> {
  late TimeOfDay value = widget.initial;
  bool typing = false;
  String? error;
  final _ctl = TextEditingController();
  final _focus = FocusNode();

  // שעה לא עגולה: הגלגל בקפיצות של דקה, כדי להציג אותה בדיוק
  late int step = value.minute % 5 == 0 ? 5 : 1;
  // הגלגל נבנה מחדש רק אחרי הקלדה (לא בכל גלילה)
  int gen = 0;

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _startTyping() {
    setState(() {
      typing = true;
      error = null;
      _ctl.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  /// "1623" / "923" -> 16:23 / 9:23. null אם עוד לא שלם או לא תקין.
  TimeOfDay? _parse(String digits) {
    if (digits.length < 3) return null;
    final h = int.parse(digits.substring(0, digits.length - 2));
    final m = int.parse(digits.substring(digits.length - 2));
    if (h > 23 || m > 59) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  void _onTyped(String digits) {
    final t = _parse(digits);
    setState(() {
      error = digits.length == 4 && t == null ? 'שעה לא תקינה' : null;
      if (t != null) value = t;
    });
    if (digits.length == 4 && t != null) {
      _focus.unfocus();
      setState(() {
        typing = false;
        step = t.minute % 5 == 0 ? 5 : 1;
        gen++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // הגלגל גדל עם הטקסט, עד פי 2 (שורה אחת לכל מספר, בלי חפיפה)
    final scale = math
        .min(MediaQuery.textScalerOf(context).scale(1), 2.0)
        .clamp(1.0, 2.0);
    final scheme = Theme.of(context).colorScheme;
    final big = Theme.of(context).textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('ביטול'),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  key: const ValueKey('time-wheel-ok'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 44),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: typing && error != null
                      ? null
                      : () => Navigator.pop(context, value),
                  child: const Text('אישור'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // השעה הנבחרת בגדול - הקשה: הקלדה מדויקת
            if (!typing)
              Semantics(
                button: true,
                label: _hhmm(value),
                hint: 'הקשה להקלדה',
                excludeSemantics: true,
                child: InkWell(
                  key: const ValueKey('time-wheel-type'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _startTyping,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      border: Border.all(color: scheme.primary, width: 1.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _hhmm(value),
                      textDirection: TextDirection.ltr,
                      style: big,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: 170,
                child: TextField(
                  key: const ValueKey('time-wheel-field'),
                  controller: _ctl,
                  focusNode: _focus,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: big,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: InputDecoration(
                    hintText: 'שעה ודקות',
                    helperText: 'למשל 1623',
                    errorText: error,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: _onTyped,
                  onSubmitted: (_) => setState(() {
                    typing = false;
                    step = value.minute % 5 == 0 ? 5 : 1;
                    gen++;
                  }),
                ),
              ),
            if (!typing)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.keyboard_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'הקשה להקלדה',
                        style: TextStyle(color: scheme.primary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            if (!typing)
              SizedBox(
                height: 200 * scale,
                child: MediaQuery.withNoTextScaling(
                  child: CupertinoTheme(
                    data: CupertinoThemeData(
                      brightness: Theme.of(context).brightness,
                      textTheme: CupertinoTextThemeData(
                        dateTimePickerTextStyle: TextStyle(
                          fontSize: 22 * scale,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    // שעות משמאל, דקות מימין - כמו שעון דיגיטלי
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: CupertinoDatePicker(
                        // נבנה מחדש אחרי הקלדה, כדי לעמוד על השעה החדשה
                        key: ValueKey(gen),
                        mode: CupertinoDatePickerMode.time,
                        use24hFormat: true,
                        minuteInterval: step,
                        itemExtent: 34 * scale,
                        initialDateTime: DateTime(
                          2000,
                          1,
                          1,
                          value.hour,
                          value.minute,
                        ),
                        onDateTimeChanged: (d) => setState(
                          () =>
                              value = TimeOfDay(hour: d.hour, minute: d.minute),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
