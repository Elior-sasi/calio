import 'package:calio/app/services.dart';
import 'package:calio/app/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('חזרה מתצוגת יום לחודש', () {
    final c = CalendarController();
    expect(c.canGoBack, isFalse);
    c.setView(CalendarViewKind.day);
    expect(c.backTarget, CalendarViewKind.month);
    expect(c.goBack(), isTrue);
    expect(c.view, CalendarViewKind.month);
    expect(c.canGoBack, isFalse);
  });
}
