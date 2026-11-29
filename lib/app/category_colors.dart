import 'package:flutter/painting.dart';

import '../domain/holidays.dart';
import '../domain/jewish_day_service.dart';

/// צבעים לפי קטגוריה (סעיף 6: "צבע לפי קטגוריה"). כולם בהירים מספיק לטקסט כהה
/// [chipText] ביחס של 4.5:1 לפחות (נבדק ב-test/unit/tokens_test.dart).
/// הצבע לעולם אינו החיווי היחיד - הכותרת והסמל מציינים את הסוג.
class CategoryColors {
  static const chipText = Color(0xFF111318);

  static Color holiday(HolidayCategory c) => switch (c) {
        HolidayCategory.major => const Color(0xFFF2C14E),
        HolidayCategory.erev => const Color(0xFFF5A65B),
        HolidayCategory.cholHamoed => const Color(0xFFE9D57A),
        HolidayCategory.minor => const Color(0xFF6FD3B5),
        HolidayCategory.fast => const Color(0xFFA9B1C6),
        HolidayCategory.modern => const Color(0xFF6CB4FF),
        HolidayCategory.roshChodesh => const Color(0xFFC8A6FF),
        HolidayCategory.parasha => const Color(0xFF9BD1F5),
        HolidayCategory.omer => const Color(0xFFD9C3A5),
        HolidayCategory.dafYomi => const Color(0xFFA8D5A2),
      };

  static const candles = Color(0xFFFFB547);
  static const havdalah = Color(0xFF8E9BFF);

  static const fast = Color(0xFFA9B1C6);

  static Color shabbat(ShabbatTimeKind k) => switch (k) {
        ShabbatTimeKind.havdalah => havdalah,
        ShabbatTimeKind.fastStart || ShabbatTimeKind.fastEnd => fast,
        _ => candles,
      };

  static const all = <Color>[
    Color(0xFFF2C14E),
    Color(0xFFF5A65B),
    Color(0xFFE9D57A),
    Color(0xFF6FD3B5),
    Color(0xFFA9B1C6),
    Color(0xFF6CB4FF),
    Color(0xFFC8A6FF),
    Color(0xFF9BD1F5),
    Color(0xFFD9C3A5),
    candles,
    havdalah,
  ];
}
