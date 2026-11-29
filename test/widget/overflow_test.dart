// סריקת גלישות: כל תצוגות היומן עם שמות ארוכים ואירועים חופפים, בגדלי טקסט
// ובמסכים שונים. מדפיס כל גלישה ("OVERFLOW: ...") בלוג של ה-CI.
// בגודל טקסט רגיל ובמסך רגיל - גלישה מכשילה את הבדיקה.
import 'package:calio/app/app.dart';
import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const today = CivilDate(2026, 11, 28);

void _seed(AppServices s) {
  DateTime at(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  void add(String title, DateTime start, DateTime end, {String? loc}) =>
      s.repo.saveEvent(CalEvent.timed(
          calendarId: 'local-personal',
          title: title,
          start: start,
          end: end,
          location: loc));
  // שלושה אירועים חופפים - עמודות צרות בשבוע
  add('ספידי מתקשר עבורך לאלקטרה פאוור', at(28, 14), at(28, 14, 30));
  add('פגישת צוות שבועית ארוכה מאוד', at(28, 14), at(28, 16),
      loc: 'סינמטק ירושלים, דרך חברון 11, ירושלים');
  add('תרגום פרק 5', at(28, 14, 15), at(28, 15));
  add('אירוע קצר', at(26, 9), at(26, 9, 15));
  add('הסתדרות', at(25, 10), at(25, 10, 30));
  s.repo.saveEvent(CalEvent.allDayEvent(
      calendarId: 'local-personal',
      title: 'חופשה משפחתית בצפון הארץ',
      start: today.addDays(-2),
      endExclusive: today.addDays(3)));
  for (var i = 0; i < 6; i++) {
    add('תשלום חשבון $i', at(24, 8 + i), at(24, 9 + i));
  }
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  for (final (scale, size) in const [
    (1.0, Size(390, 844)),
    (1.0, Size(320, 568)),
    (1.4, Size(390, 844)),
    (2.0, Size(390, 844)),
  ]) {
    testWidgets('גלישות: טקסט $scale, מסך ${size.width.toInt()}',
        (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
      addTearDown(tester.view.reset);
      final services = AppServices.inMemory(today: today);
      services.repo.setSetting('onboarded', '1');
      services.settings.update((s) => s.textScale = scale);
      _seed(services);

      final found = <String>{};
      final old = FlutterError.onError;
      FlutterError.onError = (d) {
        final msg = d.exceptionAsString();
        if (msg.contains('overflowed')) {
          final where = d.informationCollector
                  ?.call()
                  .map((e) => e.toString())
                  .where((e) => e.contains('.dart'))
                  .take(1)
                  .join() ??
              '';
          found.add('${msg.split('\n').first} $where'.trim());
        } else {
          old?.call(d);
        }
      };
      try {
        await tester.pumpWidget(CalioApp(services: services));
        await tester.pumpAndSettle();
        for (final v in CalendarViewKind.values) {
          final before = found.length;
          services.calendar.setView(v);
          await tester.pumpAndSettle();
          if (found.length > before) {
            final add = found.toList().sublist(before);
            found
              ..removeAll(add)
              ..addAll(add.map((x) => '[${v.name}] $x'));
          }
        }
      } finally {
        FlutterError.onError = old;
      }
      for (final f in found) {
        debugPrint('OVERFLOW (scale $scale, ${size.width.toInt()}): $f');
      }
      if (scale == 1.0 && size.width >= 390) {
        expect(found, isEmpty, reason: found.join('\n'));
      }
    });
  }
}
