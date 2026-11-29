import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// איורים לאירועים לפי מילים בשם (סגנון "דוגמה חוזרת": רקע בצבע האירוע,
/// דוגמה עדינה של הסמל, וסמל גדול במרכז). קישוטי בלבד - לא מוקרא.
class EventTheme {
  final IconData icon;
  final List<String> words;

  /// מדבקה מוצעת לאירוע בנושא הזה (כמו הצעת המדבקות בסמסונג).
  final String emoji;
  const EventTheme(this.icon, this.words, this.emoji);
}

const eventThemes = <EventTheme>[
  EventTheme(
      LucideIcons.cake,
      ['יום הולדת', 'יומולדת', 'מסיבה', 'חגיגה', 'birthday', 'party', '🎂'],
      '🎂'),
  EventTheme(LucideIcons.plane,
      ['טיסה', 'נמל תעופה', 'נתב״ג', 'נתב"ג', 'חופשה', 'חו״ל', 'flight'], '✈️'),
  EventTheme(
      LucideIcons.stethoscope,
      [
        'רופא',
        'רופאה',
        'מרפאה',
        'בדיקה',
        'בדיקת',
        'קופ״ח',
        'קופת חולים',
        'שיניים',
        'אחות',
        'doctor'
      ],
      '🩺'),
  EventTheme(
      LucideIcons.dumbbell,
      [
        'כושר',
        'חדר כושר',
        'אימון',
        'ריצה',
        'יוגה',
        'פילאטיס',
        'שחייה',
        'gym',
        'workout'
      ],
      '🏋️'),
  EventTheme(
      LucideIcons.utensils,
      [
        'ארוחה',
        'ארוחת',
        'מסעדה',
        'בראנץ',
        'דייט',
        'dinner',
        'lunch',
        'breakfast'
      ],
      '🍽️'),
  EventTheme(LucideIcons.coffee, ['קפה', 'coffee'], '☕'),
  EventTheme(LucideIcons.users, ['פגישה', 'ישיבה', 'ראיון', 'meeting'], '🤝'),
  EventTheme(
      LucideIcons.video, ['זום', 'zoom', 'שיחת וידאו', 'teams', 'meet'], '💻'),
  EventTheme(
      LucideIcons.graduationCap,
      [
        'שיעור',
        'בית ספר',
        'מבחן',
        'בוחן',
        'הרצאה',
        'לימודים',
        'ללמוד',
        'קורס',
        'בגרות',
        'תרגול',
        'שיעורי בית',
        'סמינר',
        'אוניברסיטה',
        'מכללה',
        'class',
        'exam',
        'study'
      ],
      '🎓'),
  EventTheme(
      LucideIcons.briefcase,
      [
        'עבודה',
        'משמרת',
        'משרד',
        'דדליין',
        'דד-ליין',
        'הגשה',
        'דוח',
        'לקוח',
        'פרויקט',
        'work',
        'shift',
        'deadline'
      ],
      '💼'),
  EventTheme(LucideIcons.shoppingBag,
      ['קניות', 'סופר', 'קנייה', 'מתנה', 'shopping'], '🛍️'),
  EventTheme(LucideIcons.car, ['נסיעה', 'טסט', 'מוסך', 'רכב', 'טיול'], '🚗'),
  EventTheme(LucideIcons.clapperboard,
      ['סרט', 'קולנוע', 'הצגה', 'תיאטרון', 'movie'], '🎬'),
  EventTheme(LucideIcons.music, ['הופעה', 'קונצרט', 'מוזיקה', 'concert'], '🎵'),
  EventTheme(LucideIcons.heart, ['חתונה', 'אירוסין', 'wedding'], '💍'),
  EventTheme(
      LucideIcons.creditCard, ['תשלום', 'חשבון', 'משכורת', 'payment'], '💳'),
  EventTheme(LucideIcons.waves, ['ים', 'חוף', 'בריכה', 'beach'], '🏖️'),
  EventTheme(LucideIcons.landmark,
      ['תערוכה', 'מוזיאון', 'גלריה', 'museum', 'exhibition'], '🖼️'),
  EventTheme(LucideIcons.tv,
      ['אנימה', 'כנס', 'קומיקון', 'מתחם', 'פסטיבל', 'anime', 'con'], '🎌'),
  EventTheme(LucideIcons.trophy,
      ['משחק', 'כדורגל', 'כדורסל', 'ספורט', 'טורניר', 'game', 'match'], '⚽'),
  EventTheme(LucideIcons.baby, ['גן', 'ילדים', 'בייביסיטר', 'הורים'], '🧸'),
  EventTheme(LucideIcons.flame,
      ['חג', 'בית כנסת', 'תפילה', 'סעודה', 'קידוש', 'הדלקה'], '🕯️'),
  EventTheme(LucideIcons.bookOpen, ['ספר', 'קריאה', 'ספרייה', 'book'], '📚'),
  EventTheme(
      LucideIcons.scissors,
      ['מספרה', 'תספורת', 'ציפורניים', 'מניקור', 'קוסמטיקאית', 'haircut'],
      '💇'),
  EventTheme(LucideIcons.phone, ['שיחה', 'להתקשר', 'טלפון', 'call'], '📞'),
];

/// הנושא שמתאים לשם האירוע, או null.
EventTheme? themeFor(String title) {
  final t = title.toLowerCase();
  for (final th in eventThemes) {
    for (final w in th.words) {
      // תחילת מילה, אפשר עם אותיות שימוש (ו/ה/ב/כ/ל/מ/ש): "לרופא", "הים".
      // מילה קצרה (עד 3 אותיות) - גם סוף מילה, כדי ש"ים" לא יימצא ב"שימים".
      final end = w.length <= 3 ? '(?![\\p{L}])' : '';
      final re = RegExp('(^|[^\\p{L}])[והבכלמש]{0,2}${RegExp.escape(w)}$end',
          unicode: true);
      if (re.hasMatch(t)) return th;
    }
  }
  return null;
}

class EventIllustration extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double height;
  final double? width;
  final double radius;
  const EventIllustration(
      {super.key,
      required this.icon,
      required this.color,
      this.height = 96,
      this.width,
      this.radius = 0});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            height: height,
            width: width,
            child: CustomPaint(painter: _PatternPainter(icon, color)),
          ),
        ),
      );
}

class _PatternPainter extends CustomPainter {
  final IconData icon;
  final Color color;
  _PatternPainter(this.icon, this.color);

  TextPainter _glyph(double size, Color c) => TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              fontSize: size,
              color: c),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final small = size.shortestSide < 80;
    // דוגמה עדינה (כמו נייר עטיפה) בזווית
    final step = small ? 18.0 : 34.0;
    final g = _glyph(small ? 9 : 15, Colors.white.withValues(alpha: 0.22));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-15 * math.pi / 180);
    final span = math.max(size.width, size.height);
    var row = 0;
    for (var y = -span; y < span; y += step, row++) {
      for (var x = -span + (row.isOdd ? step / 2 : 0); x < span; x += step) {
        g.paint(canvas, Offset(x, y));
      }
    }
    canvas.restore();
    g.dispose();
    // סמל גדול במרכז על עיגול בהיר
    final r = size.shortestSide * (small ? 0.36 : 0.3);
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFFFFF7EE));
    final big = _glyph(r * 1.15, color);
    big.paint(canvas, center - Offset(big.width / 2, big.height / 2));
    big.dispose();
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      old.icon != icon || old.color != color;
}
