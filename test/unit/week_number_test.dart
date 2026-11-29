import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/features/calendar/month_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('מספר שבוע', () {
    expect(weekOfYear(const CivilDate(2026, 1, 1)), 1);
    expect(weekOfYear(const CivilDate(2026, 1, 4)), 2); // יום ראשון
    expect(weekOfYear(const CivilDate(2026, 12, 31)), 53);
  });
}
