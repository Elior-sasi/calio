import 'package:flutter/material.dart';

/// מדבקות בסגנון תלת-ממדי (Microsoft Fluent Emoji 3D, רישיון MIT - assets/stickers/LICENSE).
/// נשמרות כאימוג׳י (תאימות לייצוא, חיפוש והדפסה) ומוצגות כתמונה.
/// הקטגוריות כמו בסמסונג: אירועים, פעילויות, רגשות, אוכל.
class StickerCategory {
  final String name;
  final List<(String, String, String)> items; // אימוג׳י, שם נגיש, קובץ
  const StickerCategory(this.name, this.items);
}

const stickerCategories = <StickerCategory>[
  StickerCategory('אירועים', [
    ('🎂', 'יום הולדת', '1f382'),
    ('🎁', 'מתנה', '1f381'),
    ('🎉', 'חגיגה', '1f389'),
    ('🎊', 'קונפטי', '1f38a'),
    ('🎈', 'בלון', '1f388'),
    ('🥳', 'מסיבה', '1f973'),
    ('💍', 'טבעת', '1f48d'),
    ('💐', 'זר פרחים', '1f490'),
    ('🥂', 'הרמת כוסית', '1f942'),
    ('🎆', 'זיקוקים', '1f386'),
    ('🎓', 'סיום לימודים', '1f393'),
    ('🕯️', 'נרות', '1f56f'),
    ('🕎', 'חנוכייה', '1f54e'),
    ('✡️', 'מגן דוד', '2721'),
    ('🕍', 'בית כנסת', '1f54d'),
    ('🍷', 'קידוש', '1f377'),
    ('📅', 'לוח שנה', '1f4c5'),
    ('🍼', 'תינוק', '1f37c'),
    ('🏡', 'בית חדש', '1f3e1'),
    ('🚚', 'מעבר דירה', '1f69a'),
    ('🧳', 'מזוודה', '1f9f3'),
    ('✈️', 'טיסה', '2708'),
    ('🏖️', 'חופשה', '1f3d6'),
    ('🎟️', 'כרטיס', '1f39f'),
    ('🎤', 'הופעה', '1f3a4'),
    ('🎭', 'הצגה', '1f3ad'),
    ('🎬', 'סרט', '1f3ac'),
    ('🏆', 'זכייה', '1f3c6'),
    ('🎗️', 'זיכרון', '1f397'),
    ('📌', 'נעוץ', '1f4cc'),
    ('⏰', 'שעון מעורר', '23f0'),
    ('💼', 'עבודה', '1f4bc'),
    ('📝', 'מבחן', '1f4dd'),
    ('🏥', 'רפואה', '1f3e5'),
    ('🦷', 'רופא שיניים', '1f9b7'),
    ('💉', 'חיסון', '1f489'),
    ('💇', 'מספרה', '1f487'),
    ('🏦', 'בנק', '1f3e6'),
    ('📦', 'משלוח', '1f4e6'),
    ('🔔', 'תזכורת', '1f514'),
    ('👥', 'פגישה', 'h_people'),
    ('🤝', 'לחיצת יד', '1f91d'),
    ('🩺', 'רופא', '1fa7a'),
    ('🖼️', 'תערוכה', '1f5bc'),
    ('💳', 'תשלום', '1f4b3'),
    ('🧸', 'ילדים', '1f9f8'),
  ]),
  StickerCategory('פעילויות', [
    ('⚽', 'כדורגל', '26bd'),
    ('🏀', 'כדורסל', '1f3c0'),
    ('🎾', 'טניס', '1f3be'),
    ('🏊', 'שחייה', '1f3ca'),
    ('🚴', 'רכיבה', '1f6b4'),
    ('🏃', 'ריצה', '1f3c3'),
    ('🧘', 'יוגה', '1f9d8'),
    ('🏋️', 'חדר כושר', '1f3cb'),
    ('🎸', 'גיטרה', '1f3b8'),
    ('🎹', 'פסנתר', '1f3b9'),
    ('🎵', 'מוזיקה', '1f3b5'),
    ('🎧', 'אוזניות', '1f3a7'),
    ('🎨', 'ציור', '1f3a8'),
    ('📷', 'צילום', '1f4f7'),
    ('🎮', 'משחק', '1f3ae'),
    ('📚', 'לימודים', '1f4da'),
    ('📖', 'קריאה', '1f4d6'),
    ('💻', 'מחשב', '1f4bb'),
    ('📞', 'שיחה', '1f4de'),
    ('🛒', 'קניות', '1f6d2'),
    ('🛍️', 'שופינג', '1f6cd'),
    ('🚗', 'נסיעה', '1f697'),
    ('🚆', 'רכבת', '1f686'),
    ('🚌', 'אוטובוס', '1f68c'),
    ('⛺', 'קמפינג', '26fa'),
    ('🌳', 'טבע', '1f333'),
    ('🐶', 'כלב', '1f436'),
    ('🐱', 'חתול', '1f431'),
    ('🧹', 'ניקיון', '1f9f9'),
    ('🧺', 'כביסה', '1f9fa'),
    ('🔧', 'תיקון', '1f527'),
    ('🌷', 'גינה', '1f337'),
    ('🍳', 'בישול', '1f373'),
    ('✂️', 'גזירה', '2702'),
    ('🧩', 'פאזל', '1f9e9'),
  ]),
  StickerCategory('רגשות', [
    ('❤️', 'לב', '2764'),
    ('💔', 'לב שבור', '1f494'),
    ('😀', 'שמח', '1f600'),
    ('😂', 'צוחק', '1f602'),
    ('😍', 'מאוהב', '1f60d'),
    ('🥰', 'אהבה', '1f970'),
    ('😎', 'מגניב', '1f60e'),
    ('😇', 'מלאך', '1f607'),
    ('🤔', 'חושב', '1f914'),
    ('😴', 'ישן', '1f634'),
    ('🤒', 'חולה', '1f912'),
    ('😢', 'עצוב', '1f622'),
    ('😡', 'כועס', '1f621'),
    ('🤯', 'המום', '1f92f'),
    ('😅', 'מזיע', '1f605'),
    ('🙏', 'תודה', '1f64f'),
    ('👍', 'לייק', '1f44d'),
    ('💪', 'כוח', '1f4aa'),
    ('⭐', 'חשוב', '2b50'),
    ('✨', 'נוצץ', '2728'),
    ('🔥', 'אש', '1f525'),
    ('💧', 'טיפה', '1f4a7'),
    ('✅', 'בוצע', '2705'),
    ('❌', 'מבוטל', '274c'),
    ('❗', 'דחוף', '2757'),
    ('❓', 'שאלה', '2753'),
    ('💤', 'מנוחה', '1f4a4'),
    ('🌈', 'קשת', '1f308'),
    ('☀️', 'שמש', '2600'),
    ('🌙', 'לילה', '1f319'),
  ]),
  StickerCategory('אוכל', [
    ('🍽️', 'ארוחה', '1f37d'),
    ('🍔', 'המבורגר', '1f354'),
    ('🍕', 'פיצה', '1f355'),
    ('🌭', 'נקניקייה', '1f32d'),
    ('🍣', 'סושי', '1f363'),
    ('🍜', 'ראמן', '1f35c'),
    ('🥗', 'סלט', '1f957'),
    ('🍝', 'פסטה', '1f35d'),
    ('🥙', 'פיתה', '1f959'),
    ('🧆', 'פלאפל', '1f9c6'),
    ('🥞', 'פנקייק', '1f95e'),
    ('🥐', 'קרואסון', '1f950'),
    ('🥪', 'כריך', '1f96a'),
    ('🌮', 'טאקו', '1f32e'),
    ('🥩', 'בשר', '1f969'),
    ('🍗', 'עוף', '1f357'),
    ('🐟', 'דג', '1f41f'),
    ('🍰', 'עוגה', '1f370'),
    ('🍩', 'סופגנייה', '1f369'),
    ('🍦', 'גלידה', '1f366'),
    ('☕', 'קפה', '2615'),
    ('🍺', 'בירה', '1f37a'),
    ('🥤', 'שתייה', '1f964'),
    ('🍎', 'תפוח', '1f34e'),
    ('🍉', 'אבטיח', '1f349'),
    ('🍓', 'תות', '1f353'),
    ('🍯', 'דבש', '1f36f'),
  ]),
];

final Map<String, (String, String)> _byEmoji = {
  for (final c in stickerCategories)
    for (final (e, name, file) in c.items) _norm(e): (name, file),
  ..._holidayStickers,
};

/// מדבקות עם גרסה בהירה למצב כהה (קובץ _d): מוזיקה, כובע סיום, מחבת.
const _darkVariants = {'1f373'};

/// מדבקות לחגים שאין בחבילה - נבנו בקוד באותו סגנון (tool/gen_holiday_stickers.py).
/// לא בבחירת המדבקות: רק לאיורי החגים והשבת.
const _holidayStickers = <String, (String, String)>{
  'h:candles': ('נרות שבת', 'h_shabbat_candles'),
  'h:hanukkiah': ('חנוכייה', 'h_hanukkiah'),
  'h:sukkah': ('סוכה', 'h_sukkah'),
  'h:matzah': ('מצה', 'h_matzah'),
  'h:tablets': ('לוחות הברית', 'h_tablets'),
  'h:fast': ('צום', 'h_fast'),
  'h:havdalah': ('צאת הכוכבים', 'h_three_stars'),
  '🌾': ('עומר', '1f33e'),
};

String _norm(String e) => e.replaceAll('\uFE0F', '');

/// כל המדבקות: (אימוג׳י, שם נגיש).
final List<(String, String)> stickers = [
  for (final c in stickerCategories)
    for (final (e, name, _) in c.items) (e, name),
];

/// אימוג׳י בתחילת שם אירוע שיש לו מדבקה ("🎬 שרק" מ-Unstage): (מדבקה, שם בלעדיו).
(String?, String) splitLeadingSticker(String title) {
  final m = RegExp(
    r'^\s*([^\p{L}\p{N}\s]+)\s+',
    unicode: true,
  ).firstMatch(title);
  if (m != null && m.end < title.length && _byEmoji.containsKey(_norm(m[1]!))) {
    return (m[1]!, title.substring(m.end));
  }
  // גם בסוף השם ("גצל טבק - זמן איכות ❤️") - כך הוא מגיע מאפליקציות אחרות
  final t = RegExp(
    r'\s+([^\p{L}\p{N}\s]+)\s*$',
    unicode: true,
  ).firstMatch(title);
  if (t != null && t.start > 0 && _byEmoji.containsKey(_norm(t[1]!))) {
    return (t[1]!, title.substring(0, t.start));
  }
  return (null, title);
}

/// שם נגיש של מדבקה (או האימוג׳י עצמו).
String stickerName(String emoji) => _byEmoji[_norm(emoji)]?.$1 ?? emoji;

/// מדבקות היום, עד שתיים (נשמרות מופרדות ברווח).
List<String> splitStickers(String? v) => v == null || v.trim().isEmpty
    ? const []
    : v.trim().split(RegExp(r'\s+')).take(2).toList();

/// מדבקה כתמונה; אימוג׳י שאין לו תמונה - כטקסט.
class StickerImage extends StatelessWidget {
  final String emoji;
  final double size;
  final bool semantic;

  /// על רקע בהיר תמיד (עיגול האיור): המקור, גם במצב כהה
  final bool onLight;
  const StickerImage(
    this.emoji, {
    super.key,
    this.size = 24,
    this.semantic = true,
    this.onLight = false,
  });

  @override
  Widget build(BuildContext context) {
    final hit = _byEmoji[_norm(emoji)];
    if (hit == null) {
      return Text(
        emoji,
        style: TextStyle(fontSize: size * 0.8, height: 1),
        semanticsLabel: semantic ? emoji : '',
      );
    }
    // במצב כהה: גרסה בהירה למדבקות שהחלק הכהה שלהן נבלע ברקע
    final dark = !onLight &&
        Theme.of(context).brightness == Brightness.dark &&
        _darkVariants.contains(hit.$2);
    final img = Image.asset(
      'assets/stickers/${hit.$2}${dark ? '_d' : ''}.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: !semantic,
      semanticLabel: semantic ? 'מדבקה ${hit.$1}' : null,
    );
    return img;
  }
}

/// בחירת מדבקה: לשוניות לפי קטגוריה (כמו בסמסונג) ורשת תמונות.
class StickerPicker extends StatefulWidget {
  final List<String> selected;
  final ValueChanged<String> onTap;
  const StickerPicker({super.key, required this.selected, required this.onTap});

  @override
  State<StickerPicker> createState() => _StickerPickerState();
}

class _StickerPickerState extends State<StickerPicker> {
  int _cat = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sel = {for (final s in widget.selected) _norm(s)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < stickerCategories.length; i++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(stickerCategories[i].name),
                    selected: _cat == i,
                    selectedColor: scheme.primary.withValues(alpha: 0.14),
                    onSelected: (_) => setState(() => _cat = i),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final (e, name, _) in stickerCategories[_cat].items)
              Semantics(
                button: true,
                selected: sel.contains(_norm(e)),
                label: name,
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey('sticker-$e'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => widget.onTap(e),
                  child: Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: sel.contains(_norm(e))
                          ? scheme.primary.withValues(alpha: 0.18)
                          : null,
                      border: sel.contains(_norm(e))
                          ? Border.all(color: scheme.primary, width: 2)
                          : null,
                    ),
                    child: StickerImage(e, size: 40, semantic: false),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
