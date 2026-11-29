import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/color_rules.dart';
import 'package:calio/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('קטגוריות מרובות ולא ודאי נשמרים ונטענים', () {
    final repo = CalioRepository(CalioDatabase.inMemory());
    repo.saveCategory(
        const EventCategory(id: 'w', name: 'עבודה', color: 0xFF419CF5));
    repo.saveCategory(
        const EventCategory(id: 'f', name: 'משפחה', color: 0xFFE57373));
    final e = CalEvent.timed(
      calendarId: 'local-personal',
      title: 'פגישה עם רוי',
      start: DateTime(2026, 11, 25, 14),
      end: DateTime(2026, 11, 25, 16),
    ).copyWith(tentative: true, categories: ['w', 'f']);
    repo.saveEvent(e);
    final back = repo.event(e.id)!;
    expect(back.tentative, isTrue);
    expect(back.categories, ['w', 'f']);
    repo.deleteCategory('f');
    expect(repo.event(e.id)!.categories, ['w']);
  });

  test('צביעה לפי תנאים', () {
    final cats = {'h': const EventCategory(id: 'h', name: 'בריאות', color: 1)};
    final e = CalEvent.timed(
      calendarId: 'local-personal',
      title: 'תור לרופא',
      start: DateTime(2026, 12, 1, 9),
      end: DateTime(2026, 12, 1, 10),
    ).copyWith(categories: ['h']);
    expect(
        ruleColorFor(
            e, const [ColorRule(ColorRuleField.title, 'רופא', 7)], cats),
        7);
    expect(
        ruleColorFor(
            e, const [ColorRule(ColorRuleField.category, 'בריאות', 9)], cats),
        9);
    expect(
        ruleColorFor(
            e, const [ColorRule(ColorRuleField.location, 'תל אביב', 9)], cats),
        isNull);
  });

  test('אירוע פרטי נשמר', () {
    final repo = CalioRepository(CalioDatabase.inMemory());
    final e = CalEvent.timed(
      calendarId: 'local-personal',
      title: 'רופא',
      start: DateTime(2026, 12, 2, 9),
      end: DateTime(2026, 12, 2, 10),
    ).copyWith(isPrivate: true);
    repo.saveEvent(e);
    expect(repo.event(e.id)!.isPrivate, isTrue);
  });
}
