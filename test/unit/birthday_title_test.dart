import 'package:calio/features/calendar/day_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('קיצור כותרות ימי הולדת מהאייפון', () {
    expect(shortBirthdayTitle('יום הולדת 18 של אופק בלוח השנה העברי'),
        'אופק 18\u00A0·\u00A0עברי');
    expect(shortBirthdayTitle('יום הולדת 18 של אופק'), 'אופק 18');
    expect(shortBirthdayTitle('יום ההולדת של דנה כהן'), 'דנה כהן');
    expect(shortBirthdayTitle('Ofek’s 18th Birthday'), 'Ofek 18');
    expect(shortBirthdayTitle('Ofek’s 18th Birthday on the Hebrew Calendar'),
        'Ofek 18\u00A0·\u00A0עברי');
    expect(shortBirthdayTitle('יום הולדת \u206827\u2069 של אופק'), 'אופק 27');
    expect(shortBirthdayTitle('פגישה'), 'פגישה');
    expect(shortBirthdayTitle('🎂 נהוראי גניש - יום הולדת עברי (27)'),
        '🎂 נהוראי גניש\u00A0·\u00A0עברי (27)');
  });
}
