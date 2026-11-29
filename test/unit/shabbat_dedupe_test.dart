import 'package:calio/domain/zmanim.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('זיהוי כותרות זמני שבת מאפליקציות אחרות', () {
    for (final t in [
      'צאת שבת',
      '✨ צאת שבת',
      'הדלקת נרות 16:20',
      'כניסת החג',
      'הבדלה'
    ]) {
      expect(shabbatTitle.hasMatch(t), isTrue, reason: t);
    }
    for (final t in ['ארוחת שבת', 'פגישה עם רוי', 'חג שמח']) {
      expect(shabbatTitle.hasMatch(t), isFalse, reason: t);
    }
  });
}
