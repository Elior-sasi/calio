import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../widgets/brand.dart';

/// דף פתיחה: הלוגו, שלושת הפסים מחליקים פנימה בזה אחר זה, ואז השם.
/// כשנה. עם "הפחתת תנועה" - בלי אנימציה. לא חוסם נגיעות ולא מוקרא ב-VoiceOver.
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});

  /// כבוי בבדיקות יחידה/ווידג׳טים.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool _done = !SplashGate.enabled;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done || _started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _done = true;
      return;
    }
    _intro.forward().whenComplete(() async {
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (!mounted) return;
      await _out.forward();
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _out.dispose();
    super.dispose();
  }

  double _seg(double t, double start, double len) =>
      Curves.easeOutCubic.transform(((t - start) / len).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    // אותו מבנה תמיד (Stack), כדי שהניווט שמתחת לא ייבנה מחדש בסיום.
    if (_done) {
      return Stack(fit: StackFit.expand, children: [widget.child]);
    }
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context).shortestSide * 0.26;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          child: ExcludeSemantics(
            child: FadeTransition(
              opacity: ReverseAnimation(_out),
              child: ColoredBox(
                color: theme.scaffoldBackgroundColor,
                child: AnimatedBuilder(
                  animation: _intro,
                  builder: (context, _) {
                    final t = _intro.value;
                    final name = _seg(t, 0.6, 0.4);
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CustomPaint(
                          size: Size.square(size),
                          painter: CalioLogoPainter(
                            dark: dark,
                            barProgress: [
                              for (var i = 0; i < 3; i++)
                                _seg(t, 0.1 + 0.15 * i, 0.35),
                            ],
                          ),
                        ),
                        SizedBox(height: size * 0.16),
                        Opacity(
                          opacity: name,
                          child: Transform.translate(
                            offset: Offset(0, 10 * (1 - name)),
                            child: DefaultTextStyle(
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                                decoration: TextDecoration.none,
                              ),
                              child: CalioWordmark(fontSize: size * 0.4),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
