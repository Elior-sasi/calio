import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'settings.dart';

/// אסימוני עיצוב מרכזיים - סעיפים 2.1, 15.5.
class CalioTokens {
  // צבע בחירה. בבהיר: #575AC0 נבדק ונכשל (4.36:1 על רקע בחירה 14%), לכן #4E51B5.
  static const selectedDark = Color(0xFF9295F5);
  static const selectedLight = Color(0xFF4E51B5);
  static const unselectedDark = Color(0xFFDEDEE5);
  static const unselectedLight = Color(0xFF4B4D5C);
  static const selectionBgAlpha = 0.14;

  static const blueDark = Color(0xFF6CB4FF);
  static const blueLight = Color(0xFF1A56AB);
  static const purpleDark = Color(0xFFB89CF5);
  static const purpleLight = Color(0xFF6B3FB8);

  // רקעים בגוון כחלחל, כמו רקע הלוגו (סעיף 2), במקום אפור ניטרלי.
  static const bgLight = Color(0xFFF6F8FE);
  static const surfaceLight = Color(0xFFEAEFFA);
  static const bgDark = Color(0xFF141A2B);
  static const surfaceDark = Color(0xFF1C2438);
  static const bgAmoled = Color(0xFF000000);
  static const surfaceAmoled = Color(0xFF0E0E12);

  static const double radius = 16;
  static const double minTapIos = 44;
  static const double minTapAndroid = 48;

  static Color accent(AccentChoice a, Brightness b) {
    final dark = b == Brightness.dark;
    return switch (a) {
      AccentChoice.periwinkle => dark ? selectedDark : selectedLight,
      AccentChoice.blue => dark ? blueDark : blueLight,
      AccentChoice.purple => dark ? purpleDark : purpleLight,
    };
  }

  static Color unselected(Brightness b) =>
      b == Brightness.dark ? unselectedDark : unselectedLight;

  /// יחס ניגודיות WCAG 2.x
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }
}

ThemeData buildTheme(AppSettings s, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final amoled = dark && s.theme == ThemeChoice.amoled;
  // צבע בחירה אחד בלבד: לבנדר.
  final accent = CalioTokens.accent(AccentChoice.periwinkle, brightness);
  final bg = amoled
      ? CalioTokens.bgAmoled
      : (dark ? CalioTokens.bgDark : CalioTokens.bgLight);
  final surface = amoled
      ? CalioTokens.surfaceAmoled
      : (dark ? CalioTokens.surfaceDark : CalioTokens.surfaceLight);
  final onSurface = s.highContrast
      ? (dark ? Colors.white : Colors.black)
      : (dark ? const Color(0xFFECECF2) : const Color(0xFF1A1B22));

  final scheme =
      ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xFF14151C) : Colors.white,
    surface: bg,
    onSurface: onSurface,
    surfaceContainer: surface,
    surfaceContainerHighest: surface,
    onSurfaceVariant:
        s.highContrast ? onSurface : CalioTokens.unselected(brightness),
    outline: dark ? const Color(0xFF5A5D6E) : const Color(0xFF8A8D9C),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    // מרווח שורות אחיד וצפוף (1.25) בכל האפליקציה: טקסט שנשבר לכמה שורות
    // לא נפתח ברווח גדול (ברירת המחדל עד 1.5, והגופן העברי של iOS מוסיף)
    textTheme: _tightLines(
      ThemeData(useMaterial3: true, brightness: brightness).textTheme,
    ),
    scaffoldBackgroundColor: bg,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    drawerTheme: DrawerThemeData(backgroundColor: bg),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      shape: const CircleBorder(),
      extendedTextStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
    // טקסט משני באפור אחיד (כמו בסמסונג); בניגודיות גבוהה - חזק יותר
    listTileTheme: ListTileThemeData(
      minVerticalPadding: 10,
      subtitleTextStyle: TextStyle(
        fontSize: 14,
        height: _lineHeight,
        leadingDistribution: TextLeadingDistribution.even,
        color: s.highContrast
            ? (dark ? const Color(0xFFCFCFD4) : const Color(0xFF4D4D52))
            : (dark ? const Color(0xFF999999) : const Color(0xFF6E6E73)),
      ),
    ),
    // טקסט רמז בשדה ריק: אפור (כמו בסמסונג), לא כמו טקסט שנכתב.
    // בניגודיות גבוהה - כהה/בהיר יותר, עדיין שונה מהטקסט עצמו.
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(
        color: s.highContrast
            ? (dark ? const Color(0xFFBDBDC2) : const Color(0xFF5E5E63))
            : (dark ? const Color(0xFF999999) : const Color(0xFF757575)),
      ),
    ),
    // צ׳יפים בלי סימן V שמגדיל את הצ׳יפ בלחיצה; בחירה = מסגרת עבה + רקע (לא רק צבע)
    chipTheme: ChipThemeData(
      showCheckmark: false,
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BorderSide(
                color: accent,
                width: 2,
                strokeAlign: BorderSide.strokeAlignInside,
              )
            : BorderSide(
                color: scheme.outline,
                width: 2,
                strokeAlign: BorderSide.strokeAlignInside,
              ).copyWith(color: scheme.outline.withValues(alpha: 0.5)),
      ),
      selectedColor: accent.withValues(alpha: CalioTokens.selectionBgAlpha),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check, size: 14)
            : null,
      ),
    ),
  );
}

/// צבע לפעולות מסוכנות (מחיקה) - האדום של סמסונג (בהיר / כהה).
Color dangerColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF76F68)
        : const Color(0xFFD93E36);

const _lineHeight = 1.25;

TextStyle? _tight(TextStyle? t) => t?.copyWith(
      height: math.min(t.height ?? _lineHeight, _lineHeight),
      leadingDistribution: TextLeadingDistribution.even,
    );

TextTheme _tightLines(TextTheme t) => t.copyWith(
      displayLarge: _tight(t.displayLarge),
      displayMedium: _tight(t.displayMedium),
      displaySmall: _tight(t.displaySmall),
      headlineLarge: _tight(t.headlineLarge),
      headlineMedium: _tight(t.headlineMedium),
      headlineSmall: _tight(t.headlineSmall),
      titleLarge: _tight(t.titleLarge),
      titleMedium: _tight(t.titleMedium),
      titleSmall: _tight(t.titleSmall),
      bodyLarge: _tight(t.bodyLarge),
      bodyMedium: _tight(t.bodyMedium),
      bodySmall: _tight(t.bodySmall),
      labelLarge: _tight(t.labelLarge),
      labelMedium: _tight(t.labelMedium),
      labelSmall: _tight(t.labelSmall),
    );
