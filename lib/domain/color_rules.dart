/// צביעה אוטומטית לפי תנאים: אם הכותרת / המיקום / הקטגוריה / המשתתפים
/// מכילים טקסט - האירוע מקבל צבע. אירוע שנבחר לו צבע ידני - הצבע הידני קובע.
library;

import 'models.dart';

enum ColorRuleField {
  title('הכותרת'),
  location('המיקום'),
  category('הקטגוריה'),
  attendees('המשתתפים');

  final String label;
  const ColorRuleField(this.label);
}

class ColorRule {
  final ColorRuleField field;
  final String text;
  final int color;
  const ColorRule(this.field, this.text, this.color);

  factory ColorRule.fromJson(Map<String, dynamic> j) => ColorRule(
        ColorRuleField.values.firstWhere(
          (f) => f.name == j['field'],
          orElse: () => ColorRuleField.title,
        ),
        j['text'] as String? ?? '',
        j['color'] as int? ?? 0xFF419CF5,
      );

  Map<String, Object> toJson() => {
        'field': field.name,
        'text': text,
        'color': color,
      };

  String get describe => 'אם ${field.label} מכיל/ה "$text"';

  bool matches(
    CalEvent e,
    Map<String, EventCategory> cats, {
    List<String> attendees = const [],
  }) {
    final needle = text.trim().toLowerCase();
    if (needle.isEmpty) return false;
    bool has(String? s) => s != null && s.toLowerCase().contains(needle);
    return switch (field) {
      ColorRuleField.title => has(e.title),
      ColorRuleField.location => has(e.location),
      ColorRuleField.category => e.categories.any((id) => has(cats[id]?.name)),
      ColorRuleField.attendees => attendees.any(has),
    };
  }
}

/// הצבע מהכלל הראשון שמתאים, או null.
int? ruleColorFor(
  CalEvent e,
  List<ColorRule> rules,
  Map<String, EventCategory> cats, {
  List<String> attendees = const [],
}) {
  for (final r in rules) {
    if (r.matches(e, cats, attendees: attendees)) return r.color;
  }
  return null;
}
