import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../features/onboarding/welcome_page.dart';
import '../features/shell/home_shell.dart';
import 'services.dart';
import 'settings.dart';
import 'splash.dart';
import 'theme.dart';

class CalioApp extends StatelessWidget {
  final AppServices services;
  const CalioApp({super.key, required this.services});

  @override
  Widget build(BuildContext context) {
    return CalioScope(
      services: services,
      child: ListenableBuilder(
        listenable: services.settings,
        builder: (context, _) {
          final s = services.settings;
          return MaterialApp(
            title: 'Calio',
            debugShowCheckedModeBanner: false,
            locale: const Locale('he', 'IL'),
            supportedLocales: const [Locale('he', 'IL')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            themeMode: switch (s.theme) {
              ThemeChoice.system => ThemeMode.system,
              ThemeChoice.light => ThemeMode.light,
              ThemeChoice.dark || ThemeChoice.amoled => ThemeMode.dark,
            },
            theme: buildTheme(s, Brightness.light),
            darkTheme: buildTheme(s, Brightness.dark),
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              // גודל טקסט: מכפיל את הגדרת המערכת (Dynamic Type / גודל גופן) ולא מחליף אותה.
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: _MultipliedScaler(mq.textScaler, s.textScale),
                  disableAnimations: mq.disableAnimations || s.reduceMotion,
                  highContrast: mq.highContrast || s.highContrast,
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: SplashGate(child: child!),
                ),
              );
            },
            home: const _Root(),
          );
        },
      ),
    );
  }
}

class _MultipliedScaler extends TextScaler {
  final TextScaler base;
  final double factor;
  const _MultipliedScaler(this.base, this.factor);

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is _MultipliedScaler &&
      other.base == base &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}

/// האם להפחית תנועה (הגדרת מערכת או הגדרת האפליקציה).
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.of(context).disableAnimations;

Duration motion(BuildContext context, Duration d) =>
    reduceMotionOf(context) ? Duration.zero : d;

/// מסך פתיחה בהפעלה הראשונה בלבד; אחר כך ישר ליומן.
class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  @override
  Widget build(BuildContext context) {
    final onboarded = CalioScope.of(context).repo.setting('onboarded') == '1';
    if (onboarded) return const HomeShell();
    return WelcomePage(onDone: () => setState(() {}));
  }
}
