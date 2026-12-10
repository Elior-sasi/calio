import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'stickers.dart';

import '../../widgets/brand.dart';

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
  // כרטיס (🎟️ בכותרת, למשל מ-Unstage) - קודם לכל מילה אחרת בכותרת
  EventTheme(LucideIcons.ticket, ['🎟', 'כרטיס', 'כרטיסים', 'ticket'], '🎟️'),
  EventTheme(
      LucideIcons.cake,
      [
        'יום הולדת',
        'יומולדת',
        'מסיבה',
        'חגיגה',
        'birthday',
        'party',
        '🎂',
      ],
      '🎂'),
  EventTheme(
      LucideIcons.plane,
      [
        'טיסה',
        'נמל תעופה',
        'נתב״ג',
        'נתב"ג',
        'חופשה',
        'חו״ל',
        'שדה תעופה',
        'המראה',
        'נחיתה',
        'מלון',
        'צ׳ק אין',
        'flight',
      ],
      '✈️'),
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
        'תור',
        'פיזיותרפיה',
        'חיסון',
        'רנטגן',
        'אולטרסאונד',
        'בדיקות דם',
        'בית מרקחת',
        'אופטיקאי',
        'שיניים',
        'אחות',
        'doctor',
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
        'הליכה',
        'אופניים',
        'טניס',
        'ספינינג',
        'מאמן',
        'gym',
        'workout',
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
        'פיקניק',
        'על האש',
        'מנגל',
        'פיצה',
        'סושי',
        'dinner',
        'lunch',
        'breakfast',
      ],
      '🍽️'),
  EventTheme(LucideIcons.coffee, ['קפה', 'בית קפה', 'coffee'], '☕'),
  // שיחת וידאו לפני פגישה: "פגישה בזום" היא שיחת וידאו, לא פגישה פנים אל פנים
  EventTheme(
      LucideIcons.video,
      [
        'זום',
        'zoom',
        'שיחת וידאו',
        'וובינר',
        'webex',
        'גוגל מיט',
        'teams',
        'meet',
      ],
      '💻'),
  EventTheme(LucideIcons.users, ['פגישה', 'ישיבה', 'ראיון', 'meeting'], '👥'),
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
        'study',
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
        'deadline',
      ],
      '💼'),
  EventTheme(
      LucideIcons.shoppingBag,
      [
        'קניות',
        'סופר',
        'סופרמרקט',
        'שוק',
        'איקאה',
        'להזמין',
        'קנייה',
        'מתנה',
        'shopping',
      ],
      '🛍️'),
  EventTheme(
      LucideIcons.car,
      [
        'נסיעה',
        'טסט',
        'מוסך',
        'רכב',
        'טיפול לרכב',
        'רישוי',
        'דלק',
        'צמיגים',
        'חניה',
        'טיול',
      ],
      '🚗'),
  EventTheme(
      LucideIcons.clapperboard,
      [
        'סרט',
        'קולנוע',
        'הצגה',
        'תיאטרון',
        'נטפליקס',
        'צפייה',
        'movie',
      ],
      '🎬'),
  EventTheme(LucideIcons.music, ['הופעה', 'קונצרט', 'מוזיקה', 'concert'], '🎵'),
  EventTheme(LucideIcons.heart, ['חתונה', 'אירוסין', 'wedding'], '💍'),
  EventTheme(
      LucideIcons.creditCard,
      [
        'תשלום',
        // גם הפועל: "לשלם שכר דירה", "שילמתי"
        'לשלם',
        'שילם',
        'שכר דירה',
        'שכירות',
        'ארנונה',
        'משכנתא',
        'חשבון',
        'חשבונית',
        'משכורת',
        'payment',
        'pay',
      ],
      '💳'),
  EventTheme(LucideIcons.waves, ['ים', 'חוף', 'בריכה', 'beach'], '🏖️'),
  EventTheme(
      LucideIcons.landmark,
      [
        'תערוכה',
        'מוזיאון',
        'גלריה',
        'museum',
        'exhibition',
      ],
      '🖼️'),
  EventTheme(
      LucideIcons.ticket,
      [
        'אנימה',
        'כנס',
        'קומיקון',
        'מתחם',
        'פסטיבל',
        'anime',
        'con',
      ],
      '🎟️'),
  EventTheme(
      LucideIcons.trophy,
      [
        'משחק',
        'כדורגל',
        'כדורסל',
        'ספורט',
        'טורניר',
        'game',
        'match',
      ],
      '⚽'),
  EventTheme(
      LucideIcons.baby,
      [
        'גן',
        'ילדים',
        'בייביסיטר',
        'הורים',
        'איסוף',
        'הסעה',
        'צהרון',
        'חוג',
        'אסיפת הורים',
      ],
      '🧸'),
  EventTheme(
      LucideIcons.flame,
      [
        'חג',
        'ערב חג',
        'שבת',
        'ליל הסדר',
        'מניין',
        'בית כנסת',
        'תפילה',
        'סעודה',
        'קידוש',
        'הדלקה',
      ],
      '🕯️'),
  EventTheme(LucideIcons.bookOpen, ['ספר', 'קריאה', 'ספרייה', 'book'], '📚'),
  EventTheme(
      LucideIcons.scissors,
      [
        'מספרה',
        'תספורת',
        'ציפורניים',
        'מניקור',
        'קוסמטיקאית',
        'גבות',
        'שעווה',
        'לייזר',
        'haircut',
      ],
      '💇'),
  EventTheme(
      LucideIcons.phone,
      [
        'שיחה',
        'להתקשר',
        'לחזור ל',
        'טלפון',
        'call',
      ],
      '📞'),
  // נושאים חדשים - בסוף, כדי שמילים ותיקות יקבעו קודם (כדורגל לפני כדור).
  // רק מדבקות שקיימות במבחר של Calio.
  EventTheme(LucideIcons.washingMachine, ['כביסה', 'לכבס'], '🧺'),
  EventTheme(LucideIcons.sparkles, ['ניקיון', 'לנקות'], '🧹'),
  EventTheme(LucideIcons.chefHat, ['בישול', 'לבשל'], '🍳'),
  EventTheme(
      LucideIcons.wrench,
      [
        'טכנאי',
        'אינסטלטור',
        'חשמלאי',
        'תיקון',
        'לתקן',
      ],
      '🔧'),
  EventTheme(LucideIcons.truck, ['הובלה', 'מעבר דירה'], '🚚'),
  EventTheme(LucideIcons.pawPrint, ['וטרינר', 'כלב', 'vet'], '🐶'),
  EventTheme(LucideIcons.cat, ['חתול'], '🐱'),
  EventTheme(
      LucideIcons.building,
      [
        'משרד הפנים',
        'דרכון',
        'ביטוח לאומי',
        'עירייה',
        'בנק',
        'דואר',
      ],
      '🏦'),
  EventTheme(LucideIcons.pill, ['תרופה', 'תרופות', 'כדור', 'מרשם'], '🏥'),
  EventTheme(
      LucideIcons.partyPopper,
      [
        'בר מצווה',
        'בת מצווה',
        'ברית',
        'חינה',
        'יום נישואין',
      ],
      '🎉'),
  EventTheme(LucideIcons.tv, ['פרק', 'עונה', 'שידור', 'episode'], '🎬'),
];

/// הנושא שמתאים לשם האירוע, או null.
EventTheme? themeFor(String title) {
  final t = title.toLowerCase();
  for (final th in eventThemes) {
    for (final w in th.words) {
      // תחילת מילה, אפשר עם אותיות שימוש (ו/ה/ב/כ/ל/מ/ש): "לרופא", "הים".
      // מילה קצרה (עד 3 אותיות) - גם סוף מילה, כדי ש"ים" לא יימצא ב"שימים".
      final end = w.length <= 3 ? '(?![\\p{L}])' : '';
      final re = RegExp(
        '(^|[^\\p{L}])[והבכלמש]{0,2}${RegExp.escape(w)}$end',
        unicode: true,
      );
      if (re.hasMatch(t)) return th;
    }
  }
  return null;
}

class EventIllustration extends StatelessWidget {
  final IconData icon;

  /// סמל מצויר (חנוכייה, סוכה...) במקום סמל מהגופן
  final JewishSymbol? symbol;
  final Color color;
  final double height;
  final double? width;
  final double radius;

  /// מדבקה תלת-ממדית במרכז, ומדבקות קטנות שקופות ברקע (במקום הציור)
  final String? sticker;
  const EventIllustration({
    super.key,
    this.icon = LucideIcons.calendarDays,
    this.symbol,
    this.sticker,
    required this.color,
    this.height = 96,
    this.width,
    this.radius = 0,
  });

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            height: height,
            width: width,
            child: switch (sticker ?? _autoSticker(symbol, icon)) {
              final st? => _StickerPattern(sticker: st, color: color),
              null =>
                CustomPaint(painter: _PatternPainter(icon, color, symbol)),
            },
          ),
        ),
      );
}

/// רקע בצבע האירוע עם מדבקות קטנות שקופות בזווית, ומדבקה גדולה על עיגול בהיר.
class _StickerPattern extends StatelessWidget {
  final String sticker;
  final Color color;
  const _StickerPattern({required this.sticker, required this.color});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth.isFinite ? c.maxWidth : c.maxHeight;
          final h = c.maxHeight;
          final small = math.min(w, h) < 80;
          final step = small ? 18.0 : 36.0;
          final tiny = small ? 10.0 : 20.0;
          final r = math.min(w, h) * (small ? 0.36 : 0.3);
          final span = math.max(w, h);
          return Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: color)),
              // הדוגמה ברקע: שקופה ובזווית (כמו נייר עטיפה)
              Positioned.fill(
                child: Opacity(
                  opacity: 0.3,
                  child: ClipRect(
                    child: OverflowBox(
                      maxWidth: span * 1.5,
                      maxHeight: span * 1.5,
                      child: Transform.rotate(
                        angle: -15 * math.pi / 180,
                        child: SizedBox(
                          width: span * 1.5,
                          height: span * 1.5,
                          child: Stack(
                            children: [
                              for (var y = 0.0, row = 0;
                                  y < span * 1.5;
                                  y += step, row++)
                                for (var x = row.isOdd ? step / 2 : 0.0;
                                    x < span * 1.5;
                                    x += step)
                                  Positioned(
                                    left: x,
                                    top: y,
                                    child: StickerImage(
                                      sticker,
                                      size: tiny,
                                      semantic: false,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: r * 2,
                  height: r * 2,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF7EE),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: StickerImage(
                    sticker,
                    size: r * 1.35,
                    semantic: false,
                    onLight: true,
                  ),
                ),
              ),
            ],
          );
        },
      );
}

/// מדבקה לאיורי החגים והשבת (במקום הציור), או null - נשאר הציור.
String? _autoSticker(JewishSymbol? symbol, IconData icon) {
  if (symbol != null) {
    return switch (symbol) {
      JewishSymbol.candles => 'h:candles',
      JewishSymbol.havdalah => 'h:havdalah',
      JewishSymbol.menorah => 'h:hanukkiah',
      JewishSymbol.sukkah => 'h:sukkah',
      JewishSymbol.torah => '📜',
      JewishSymbol.matzah => 'h:matzah',
      JewishSymbol.fast => 'h:fast',
      JewishSymbol.tablets => 'h:tablets',
    };
  }
  final byIcon = <IconData, String>{
    LucideIcons.apple: '🍎',
    LucideIcons.crown: '👑',
    LucideIcons.treeDeciduous: '🌳',
    LucideIcons.flame: '🔥',
    LucideIcons.moon: '🌙',
    LucideIcons.bookOpen: '📖',
    LucideIcons.bookMarked: '📚',
    LucideIcons.wheat: '🌾',
    LucideIcons.utensilsCrossed: 'h:fast',
    LucideIcons.star: '⭐',
  };
  return byIcon[icon];
}

/// מדבקה לאיור האירוע: המדבקה שנבחרה, אחרת לפי הנושא שזוהה מהשם, אחרת לוח שנה.
String illustrationSticker(String? chosen, EventTheme? theme) =>
    chosen ?? theme?.emoji ?? '📅';

class _PatternPainter extends CustomPainter {
  final IconData icon;
  final Color color;
  final JewishSymbol? symbol;
  _PatternPainter(this.icon, this.color, [this.symbol]);

  TextPainter _glyph(double size, Color c) => TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: size,
            color: c,
          ),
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
    final pale = Colors.white.withValues(alpha: 0.22);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-15 * math.pi / 180);
    final span = math.max(size.width, size.height);
    var row = 0;
    for (var y = -span; y < span; y += step, row++) {
      for (var x = -span + (row.isOdd ? step / 2 : 0); x < span; x += step) {
        if (symbol case final sym?) {
          drawJewishSymbol(canvas, sym, Offset(x, y), small ? 9 : 15, pale);
        } else {
          g.paint(canvas, Offset(x, y));
        }
      }
    }
    canvas.restore();
    g.dispose();
    // סמל גדול במרכז על עיגול בהיר
    final r = size.shortestSide * (small ? 0.36 : 0.3);
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFFFFF7EE));
    if (symbol case final sym?) {
      drawJewishSymbol(
        canvas,
        sym,
        center - Offset(r * 0.6, r * 0.6),
        r * 1.2,
        color,
      );
      return;
    }
    final big = _glyph(r * 1.15, color);
    big.paint(canvas, center - Offset(big.width / 2, big.height / 2));
    big.dispose();
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      old.icon != icon || old.color != color || old.symbol != symbol;
}

/// סמלים יהודיים מצוירים (אין כאלה בגופן הסמלים): קו בעובי של Lucide.
enum JewishSymbol {
  candles,
  havdalah,
  menorah,
  sukkah,
  torah,
  matzah,
  fast,
  tablets,
}

/// מצייר סמל בריבוע [size] שפינתו העליונה ב-[topLeft] (רשת 24x24 כמו Lucide).
void drawJewishSymbol(
  Canvas canvas,
  JewishSymbol s,
  Offset topLeft,
  double size,
  Color color,
) {
  canvas.save();
  canvas.translate(topLeft.dx, topLeft.dy);
  canvas.scale(size / 24);
  final line = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final fill = Paint()..color = color;
  void l(double x1, double y1, double x2, double y2) =>
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), line);
  void flame(double x, double y, [double r = 1.3]) => canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: r * 1.6, height: r * 2.4),
        fill,
      );
  switch (s) {
    case JewishSymbol.candles:
      // אותו סמל נרות כמו בשאר האפליקציה
      CandlesPainter(color).paint(canvas, const Size(24, 24));
    case JewishSymbol.havdalah:
      StarsPainter(color).paint(canvas, const Size(24, 24));
    case JewishSymbol.menorah:
      // חנוכייה: שמונה נרות ושמש גבוה באמצע
      l(3, 14, 21, 14);
      l(12, 14, 12, 20);
      l(8, 20.5, 16, 20.5);
      for (final x in [3.5, 5.7, 7.9, 10.1, 13.9, 16.1, 18.3, 20.5]) {
        l(x, 10, x, 14);
        flame(x, 7.6, 0.9);
      }
      l(12, 7, 12, 14);
      flame(12, 4.4, 0.9);
    case JewishSymbol.sukkah:
      // סוכה (גרסה א׳): קופסה פשוטה, סכך עלים מעל, פתח וקישוטים תלויים
      line.strokeWidth = 1.6;
      l(2, 10, 22, 10);
      for (final (a, b, c, d) in [
        (3.0, 4.0, 6.0, 6.5),
        (6.0, 7.0, 10.0, 10.0),
        (9.5, 10.5, 13.5, 14.5),
        (14.0, 15.0, 17.5, 18.0),
        (17.5, 18.5, 20.5, 21.0),
      ]) {
        canvas.drawPath(
          Path()
            ..moveTo(a, 10)
            ..cubicTo(b, 6.8, c, 7, d, 10),
          line,
        );
      }
      canvas.drawPath(
        Path()
          ..moveTo(4.5, 10)
          ..lineTo(4.5, 21)
          ..lineTo(19.5, 21)
          ..lineTo(19.5, 10),
        line,
      );
      canvas.drawPath(
        Path()
          ..moveTo(9.5, 21)
          ..lineTo(9.5, 15)
          ..lineTo(14.5, 15)
          ..lineTo(14.5, 21),
        line,
      );
      l(7.5, 10, 7.5, 12);
      l(16.5, 10, 16.5, 12);
      canvas.drawCircle(const Offset(7.5, 12.9), 1, fill);
      canvas.drawCircle(const Offset(16.5, 12.9), 1, fill);
    case JewishSymbol.torah:
      // ספר תורה: שני עמודים וקלף ביניהם
      l(5, 3, 5, 21);
      l(19, 3, 19, 21);
      canvas.drawRect(const Rect.fromLTRB(7, 6, 17, 18), line);
      for (final y in [9.5, 12.0, 14.5]) {
        l(9.5, y, 14.5, y);
      }
    case JewishSymbol.matzah:
      // מצה: ריבוע עם שורות חורים
      canvas.drawRRect(
        RRect.fromLTRBR(4, 4, 20, 20, const Radius.circular(2.5)),
        line,
      );
      for (final y in [8.5, 12.0, 15.5]) {
        for (final x in [8.5, 12.0, 15.5]) {
          canvas.drawCircle(Offset(x, y), 0.9, fill);
        }
      }
    case JewishSymbol.tablets:
      // לוחות הברית
      line.strokeWidth = 1.7;
      for (final x in [3.5, 12.5]) {
        canvas.drawPath(
          Path()
            ..moveTo(x, 21)
            ..lineTo(x, 9)
            ..arcToPoint(Offset(x + 8, 9), radius: const Radius.circular(4))
            ..lineTo(x + 8, 21)
            ..close(),
          line,
        );
        for (final y in [11.0, 14.0, 17.0]) {
          l(x + 2.5, y, x + 5.5, y);
        }
      }
    case JewishSymbol.fast:
      // צום: פרוסת לחם עם קו אלכסוני
      line.strokeWidth = 1.8;
      canvas.drawPath(
        Path()
          ..moveTo(6.5, 20)
          ..lineTo(6.5, 11.5)
          ..cubicTo(4, 11, 3.5, 5.5, 8, 5.5)
          ..lineTo(16, 5.5)
          ..cubicTo(20.5, 5.5, 20, 11, 17.5, 11.5)
          ..lineTo(17.5, 20)
          ..close(),
        line,
      );
      l(4, 21, 20, 3);
  }
  canvas.restore();
}

/// איור לחג לפי השם (אם אין התאמה - לפי הסוג).
({IconData? icon, JewishSymbol? symbol}) holidayArt(
  String title,
  String category,
) {
  bool has(String w) => title.contains(w);
  if (has('חנוכה')) return (icon: null, symbol: JewishSymbol.menorah);
  if (has('סוכות') || has('הושענא')) {
    return (icon: null, symbol: JewishSymbol.sukkah);
  }
  if (has('שמחת תורה') || has('שמיני עצרת')) {
    return (icon: null, symbol: JewishSymbol.torah);
  }
  if (has('פסח')) return (icon: null, symbol: JewishSymbol.matzah);
  if (has('שבועות')) return (icon: null, symbol: JewishSymbol.tablets);
  if (has('ראש השנה')) return (icon: LucideIcons.apple, symbol: null);
  if (has('כיפור')) return (icon: LucideIcons.scale, symbol: null);
  if (has('פורים')) return (icon: LucideIcons.crown, symbol: null);
  if (has('בשבט')) return (icon: LucideIcons.treeDeciduous, symbol: null);
  if (has('ל״ג')) return (icon: LucideIcons.flame, symbol: null);
  if (has('העצמאות') || has('ירושלים')) {
    return (icon: LucideIcons.flag, symbol: null);
  }
  if (has('ראש חודש')) return (icon: LucideIcons.moon, symbol: null);
  if (has('שעון')) return (icon: LucideIcons.clock, symbol: null);
  if (category == 'fast' || has('צום') || has('תענית') || has('תשעה באב')) {
    return (icon: null, symbol: JewishSymbol.fast);
  }
  if (has('דף יומי')) return (icon: LucideIcons.bookOpen, symbol: null);
  // אחרת: הסמל הרגיל של סוג החג (פרשה, עומר, ימים לאומיים...)
  return (icon: null, symbol: null);
}
