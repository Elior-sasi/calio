import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/parasha.dart';
import 'package:flutter_test/flutter_test.dart';

import 'parasha_fixture.dart';

void main() {
  final cal = ParashaCalendar();

  test('פרשת וישב תשפ״ז (5.12.2026) - Hebcal', () {
    expect(cal.parashaOn(const CivilDate(2026, 12, 5)), 'וישב');
    expect(cal.parashaOn(const CivilDate(2026, 12, 4)), isNull); // יום שישי
  });

  test(
      'התאמה ל-Hebcal ב-${parashaFixture.length} שבתות (כולל צירופים וחגים) 1940-2140',
      () {
    var bad = 0;
    for (final (iso, expected) in parashaFixture) {
      final got = cal.parashaOn(CivilDate.parse(iso));
      if (got != expected) {
        bad++;
        // ignore: avoid_print
        if (bad < 10) print('$iso: expected $expected got $got');
      }
    }
    expect(bad, 0);
  });
}
