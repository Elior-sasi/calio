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
}
