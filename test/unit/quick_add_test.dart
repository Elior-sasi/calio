import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/domain/quick_add.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = CivilDate(2026, 11, 29); // ראשון
  test('מחר ב-5', () {
    final r = QuickAdd.parse('פגישה עם דנה מחר ב-5', today);
    expect(r.title, 'פגישה עם דנה');
    expect(r.date, const CivilDate(2026, 11, 30));
    expect(r.hour, 17);
  });
  test('יום שלישי בשעה 10:30', () {
    final r = QuickAdd.parse('רופא ביום שלישי בשעה 10:30', today);
    expect(r.title, 'רופא');
    expect(r.date, const CivilDate(2026, 12, 1));
    expect((r.hour, r.minute), (10, 30));
  });
  test('תאריך מספרי וטווח שעות', () {
    final r = QuickAdd.parse('ארוחה 25.12 9-11', today);
    expect(r.title, 'ארוחה');
    expect(r.date, const CivilDate(2026, 12, 25));
    expect(r.hour, 9);
    expect(r.durationMinutes, 120);
  });
  test('בלי זמן - בלי שינוי', () {
    final r = QuickAdd.parse('לקנות מתנה', today);
    expect(r.found, isFalse);
    expect(r.title, 'לקנות מתנה');
  });
  test('שם יום בתוך הכותרת לא נחשב תאריך', () {
    final r = QuickAdd.parse('ארוחת שישי', today);
    expect(r.found, isFalse);
    expect(QuickAdd.parse('קניות בשישי', today).date,
        const CivilDate(2026, 12, 4));
  });
}
