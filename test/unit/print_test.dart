import 'dart:io';
import 'dart:typed_data';

import 'package:calio/app/services.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/features/calendar/print_templates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('כל תבניות ההדפסה נבנות ל-PDF', () async {
    tzdata.initializeTimeZones();
    final s = AppServices.inMemory(today: const CivilDate(2026, 12, 2));
    for (var i = 0; i < 6; i++) {
      s.repo.saveEvent(CalEvent.timed(
          calendarId: 'local-personal',
          title: 'פגישה עם דנה $i',
          location: 'תל אביב',
          start: DateTime(2026, 12, 2, 8 + i * 2),
          end: DateTime(2026, 12, 2, 9 + i * 2)));
    }
    s.repo.saveEvent(CalEvent.timed(
        calendarId: 'local-work',
        title: 'Early English meeting',
        start: DateTime(2026, 12, 3, 5, 30),
        end: DateTime(2026, 12, 3, 6)));
    s.repo.saveTask(CalTask.create('לקנות מתנה',
            due: const CivilDate(2026, 12, 2))
        .copyWith(
            subtasks: const [Subtask('עטיפה'), Subtask('כרטיס', done: true)]));
    s.repo.saveTask(CalTask.create('להתקשר לבנק'));

    final fonts = PrintFonts.fromBytes([
      for (final f in PrintFonts.files)
        ByteData.sublistView(File('assets/fonts/pdf/$f').readAsBytesSync()),
    ]);
    for (final t in PrintTemplate.values) {
      for (final color in [true, false]) {
        for (final landscape in [false, true]) {
          final bytes = await buildPrintPdf(
              s,
              PrintOptions(
                  template: t,
                  start: const CivilDate(2026, 12, 2),
                  count: t == PrintTemplate.year ? 1 : 2,
                  color: color,
                  landscape: landscape,
                  includeDone: true),
              fonts);
          expect(String.fromCharCodes(bytes.take(4)), '%PDF',
              reason: '${t.name} color=$color landscape=$landscape');
          // דוגמאות לבדיקה חזותית (מועלות כ-artifact ב-CI)
          if (color && landscape == t.defaultLandscape) {
            File('build/print_samples/${t.name}.pdf')
              ..createSync(recursive: true)
              ..writeAsBytesSync(bytes);
          }
        }
      }
    }
  });

  test('טווחים', () {
    const d = CivilDate(2026, 12, 2);
    final m = PrintOptions(template: PrintTemplate.month, start: d, count: 2);
    expect(m.rangeStart, const CivilDate(2026, 12, 1));
    expect(m.end, const CivilDate(2027, 2, 1));
    expect(m.landscape, isTrue);
    final day = PrintOptions(template: PrintTemplate.day, start: d, count: 3);
    expect(day.end, const CivilDate(2026, 12, 5));
    expect(day.landscape, isFalse);
    final y = PrintOptions(template: PrintTemplate.year, start: d);
    expect(y.rangeStart, const CivilDate(2026, 1, 1));
    expect(y.end, const CivilDate(2027, 1, 1));
  });
}
