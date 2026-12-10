/// זיהוי טלפון / מייל / קישור בטקסט חופשי (תיאור אירוע) -> כפתורי פעולה.
library;

enum TextActionKind { phone, email, link }

class TextAction {
  final TextActionKind kind;
  final String value; // כפי שמופיע בטקסט
  const TextAction(this.kind, this.value);

  /// טלפון בפורמט בינלאומי (ישראל) - לוואטסאפ.
  String? get whatsappNumber {
    if (kind != TextActionKind.phone) return null;
    var d = value.replaceAll(RegExp(r'[^\d+]'), '');
    if (d.startsWith('+')) return d.substring(1);
    if (d.startsWith('00')) return d.substring(2);
    if (d.startsWith('0')) return '972${d.substring(1)}';
    return d;
  }

  Uri get uri => switch (kind) {
        TextActionKind.phone => Uri.parse(
            'tel:${value.replaceAll(RegExp(r'[^\d+]'), '')}',
          ),
        TextActionKind.email => Uri.parse('mailto:$value'),
        TextActionKind.link => Uri.parse(
            value.startsWith('http') ? value : 'https://$value',
          ),
      };
}

class TextActions {
  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
  static final _link = RegExp(
    r'(https?://[^\s]+|www\.[^\s]+|\b[\w-]+\.(?:com|co\.il|org\.il|org|net|gov\.il|ac\.il|io|gle|ly|me|app)(?:/[^\s]*)?)',
    caseSensitive: false,
  );
  // 050-1234567, 03-1234567, 0501234567, +972-50-123-4567, *1234
  static final _phone = RegExp(
    r'(?<![\w/])(\+972[\s-]?\d{1,2}[\s-]?\d{3}[\s-]?\d{4}|0\d{1,2}[\s-]?\d{3}[\s-]?\d{4}|\*\d{3,5})(?!\d)',
  );

  static List<TextAction> find(String? text) {
    if (text == null || text.trim().isEmpty) return const [];
    final out = <TextAction>[];
    final seen = <String>{};
    var rest = text;
    for (final m in _email.allMatches(text)) {
      if (seen.add(m[0]!)) out.add(TextAction(TextActionKind.email, m[0]!));
      rest = rest.replaceAll(m[0]!, ' ');
    }
    for (final m in _link.allMatches(rest)) {
      final v = m[0]!.replaceAll(RegExp(r'[.,)]+$'), '');
      if (seen.add(v)) out.add(TextAction(TextActionKind.link, v));
      rest = rest.replaceAll(m[0]!, ' ');
    }
    for (final m in _phone.allMatches(rest)) {
      if (seen.add(m[0]!)) out.add(TextAction(TextActionKind.phone, m[0]!));
    }
    return out;
  }
}
