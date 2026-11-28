import 'package:calio/domain/daf_yomi.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('דף יומי: נקודות ידועות במחזור ה-14', () {
    expect(DafYomi.on(const CivilDate(2020, 1, 5)), ('ברכות', 2));
    expect(DafYomi.on(const CivilDate(2020, 3, 8)), ('שבת', 2));
    expect(DafYomi.on(const CivilDate(2027, 6, 7)), ('נדה', 73));
    expect(DafYomi.on(const CivilDate(2027, 6, 8)), ('ברכות', 2));
  });
}
