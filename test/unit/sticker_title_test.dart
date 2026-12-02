import 'package:calio/features/calendar/stickers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('מדבקה בסוף השם (מאפליקציה אחרת) נלקחת כמדבקה', () {
    final (st, title) = splitLeadingSticker('גצל טבק - זמן איכות ❤️');
    expect(st, '❤️');
    expect(title, 'גצל טבק - זמן איכות');
  });
  test('מדבקה בתחילת השם', () {
    final (st, title) = splitLeadingSticker('❤️ גצל טבק');
    expect(st, '❤️');
    expect(title, 'גצל טבק');
  });
  test('בלי מדבקה - השם כמו שהוא', () {
    final (st, title) = splitLeadingSticker('פגישה - 10');
    expect(st, isNull);
    expect(title, 'פגישה - 10');
  });
}
