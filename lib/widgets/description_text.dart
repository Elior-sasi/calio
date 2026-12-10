import 'package:flutter/material.dart';

import '../domain/html_text.dart';

/// תיאור אירוע: טקסט רגיל, או HTML (מ-Google) עם העיצוב הבסיסי שלו -
/// הדגשה, נטוי, קו תחתון, כותרות, רשימות וקישורים. בלי תגיות גולמיות.
class DescriptionText extends StatelessWidget {
  final String text;
  const DescriptionText(this.text, {super.key});

  /// הטקסט לחיפוש פעולות (קישורים, טלפונים): בלי תגיות, עם כתובות הקישורים.
  static String forActions(String text) => looksLikeHtml(text)
      ? '${htmlToPlain(text)} ${htmlLinks(text).join(' ')}'
      : text;

  @override
  Widget build(BuildContext context) {
    final t = text.trim();
    if (!looksLikeHtml(t)) return SelectableText(t);
    final scheme = Theme.of(context).colorScheme;
    final base = DefaultTextStyle.of(context).style;
    return SelectableText.rich(
      TextSpan(
        children: [
          for (final r in parseHtml(t))
            TextSpan(
              text: r.text,
              style: TextStyle(
                fontWeight: r.bold ? FontWeight.w700 : null,
                fontStyle: r.italic ? FontStyle.italic : null,
                decoration: r.underline ? TextDecoration.underline : null,
                fontSize: r.heading ? (base.fontSize ?? 16) * 1.25 : null,
                color: r.href != null ? scheme.primary : null,
              ),
            ),
        ],
      ),
    );
  }
}
