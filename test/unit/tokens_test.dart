import 'package:calio/app/category_colors.dart';
import 'package:calio/app/settings.dart';
import 'package:calio/domain/models.dart';
import 'package:calio/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Color _blend(Color fg, Color bg, double a) =>
    Color.alphaBlend(fg.withValues(alpha: a), bg);

void main() {
  test('אסימוני בחירה לפי המפרט', () {
    expect(CalioTokens.selectedDark, const Color(0xFF9295F5));
    expect(CalioTokens.unselectedDark, const Color(0xFFDEDEE5));
  });

  test('ניגודיות WCAG: צבע בחירה וטקסט לא נבחר >= 4.5:1, גם על רקע בחירה 14%',
      () {
    final cases = <(Brightness, List<Color>)>[
      (
        Brightness.dark,
        [
          CalioTokens.bgDark,
          CalioTokens.surfaceDark,
          CalioTokens.bgAmoled,
          CalioTokens.surfaceAmoled
        ]
      ),
      (Brightness.light, [CalioTokens.bgLight, CalioTokens.surfaceLight]),
    ];
    for (final (b, backgrounds) in cases) {
      for (final a in AccentChoice.values) {
        final accent = CalioTokens.accent(a, b);
        for (final bg in backgrounds) {
          expect(CalioTokens.contrast(accent, bg), greaterThanOrEqualTo(4.5),
              reason: '$a $b on $bg');
          final selBg = _blend(accent, bg, CalioTokens.selectionBgAlpha);
          expect(CalioTokens.contrast(accent, selBg), greaterThanOrEqualTo(4.5),
              reason: '$a $b on selection bg');
          expect(CalioTokens.contrast(CalioTokens.unselected(b), bg),
              greaterThanOrEqualTo(4.5));
        }
      }
    }
  });

  test('צבעי קטגוריות ואירועים: טקסט כהה בניגודיות 4.5:1 לפחות', () {
    for (final c in [
      ...CategoryColors.all,
      ...eventPalette.map((p) => Color(p.value))
    ]) {
      expect(CalioTokens.contrast(CategoryColors.chipText, c),
          greaterThanOrEqualTo(4.5),
          reason: '$c');
    }
  });
}
