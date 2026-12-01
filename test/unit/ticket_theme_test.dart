import 'package:calio/features/calendar/illustrations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  test('כרטיס 🎟️ קודם למילים אחרות בכותרת', () {
    expect(themeFor('🎟️ מתחם ONE PIECE – יוצאים להרפתקה')?.icon,
        LucideIcons.ticket);
    expect(themeFor('פגישה בזום עם מעיין')?.icon, LucideIcons.video);
    expect(themeFor('מתחם אנימה')?.icon, LucideIcons.ticket);
  });
  test('payment verbs get the card sticker', () {
    expect(themeFor('לשלם שכר דירה')?.emoji, '💳');
    expect(themeFor('תשלום מאסיף')?.emoji, '💳');
    expect(themeFor('שילמתי ארנונה')?.emoji, '💳');
  });
  test('new smart words', () {
    expect(themeFor('לעשות כביסה')?.emoji, '🧺');
    expect(themeFor('תור לרופא')?.emoji, '🩺');
    expect(themeFor('משחק כדורגל')?.emoji, '⚽');
    expect(themeFor('לקחת כדור')?.emoji, '🏥');
    expect(themeFor('בר מצווה של יוסי')?.emoji, '🎉');
    expect(themeFor('הכל בסדר'), isNull);
  });
}
