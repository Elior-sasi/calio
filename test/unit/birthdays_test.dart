import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/integrations/birthdays.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ימי הולדת לועזיים ועבריים', () {
    final ev = BirthdayService.generate(
      const [
        ContactBirthday('1', 'דנה', 1990, 12, 5),
        ContactBirthday('2', 'רון', null, 2, 29)
      ],
      const CivilDate(2026, 1, 1),
      const CivilDate(2028, 1, 1),
    );
    final dana = ev.where((e) => e.title.startsWith('🎂 דנה (')).toList();
    expect(dana.map((e) => e.startDate),
        const [CivilDate(2026, 12, 5), CivilDate(2027, 12, 5)]);
    expect(dana.first.title, '🎂 דנה (36)');
    expect(ev.where((e) => e.title.contains('עברי')), isNotEmpty);
    final ron = ev.where((e) => e.title.startsWith('🎂 רון')).toList();
    expect(ron.first.startDate, const CivilDate(2026, 2, 28));
    expect(ron.where((e) => e.title.contains('עברי')), isEmpty);
  });
}
