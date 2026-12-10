// תיאור אירוע עם HTML (כמו ש-Google שומרת): המרה לטקסט עם עיצוב בסיסי.
// נשמר רק מה ש-Google עצמה מציגה: הדגשה, נטוי, קו תחתון, כותרות, רשימות,
// קישורים ושורות. צבעים, רקעים, תמונות וטבלאות - הטקסט בלבד.

/// קטע טקסט עם עיצוב.
class HtmlRun {
  final String text;
  final bool bold, italic, underline, heading;
  final String? href;
  const HtmlRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.heading = false,
    this.href,
  });
}

final _tagRe = RegExp(r'<\s*(/?)\s*([a-zA-Z][a-zA-Z0-9]*)([^>]*)>');

/// האם הטקסט נראה כמו HTML (יש בו תגית מוכרת).
bool looksLikeHtml(String s) => RegExp(
      r'<\s*/?\s*(b|strong|i|em|u|a|br|p|div|span|ul|ol|li|h[1-6]|font|table|img|hr|small|big)\b',
      caseSensitive: false,
    ).hasMatch(s);

String _decode(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.parse(m[1]!)),
    )
    .replaceAll('&amp;', '&');

const _block = {
  'p', 'div', 'br', 'li', 'ul', 'ol', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', //
  'tr', 'table', 'hr', 'blockquote',
};

/// HTML לקטעים מעוצבים. שורות ריקות כפולות מצומצמות.
List<HtmlRun> parseHtml(String html) {
  final runs = <HtmlRun>[];
  var bold = 0, italic = 0, underline = 0, heading = 0;
  final hrefs = <String?>[];
  var skip = 0; // style / script
  void addText(String t) {
    if (t.isEmpty || skip > 0) return;
    runs.add(
      HtmlRun(
        t,
        bold: bold > 0 || heading > 0,
        italic: italic > 0,
        underline: underline > 0 || (hrefs.isNotEmpty && hrefs.last != null),
        heading: heading > 0,
        href: hrefs.isEmpty ? null : hrefs.last,
      ),
    );
  }

  void newline() {
    if (runs.isEmpty) return;
    final last = runs.last.text;
    if (last.endsWith('\n\n')) return;
    runs.add(const HtmlRun('\n'));
  }

  var i = 0;
  for (final m in _tagRe.allMatches(html)) {
    addText(
      _decode(html.substring(i, m.start).replaceAll(RegExp(r'\s+'), ' ')),
    );
    i = m.end;
    final close = m[1] == '/';
    final tag = m[2]!.toLowerCase();
    final attrs = m[3] ?? '';
    final d = close ? -1 : 1;
    switch (tag) {
      case 'b' || 'strong':
        bold = (bold + d).clamp(0, 99);
      case 'i' || 'em':
        italic = (italic + d).clamp(0, 99);
      case 'u':
        underline = (underline + d).clamp(0, 99);
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        heading = (heading + d).clamp(0, 99);
      case 'style' || 'script':
        skip = (skip + d).clamp(0, 99);
      case 'a':
        if (close) {
          if (hrefs.isNotEmpty) hrefs.removeLast();
        } else {
          final h = RegExp(
            r'''href\s*=\s*["']([^"']*)["']''',
            caseSensitive: false,
          ).firstMatch(attrs)?[1];
          hrefs.add(h == null ? null : _decode(h));
        }
    }
    if (_block.contains(tag)) {
      newline();
      if (tag == 'li' && !close) runs.add(const HtmlRun('• '));
    }
    if (!close && (tag == 'td' || tag == 'th') && runs.isNotEmpty) addText(' ');
  }
  addText(_decode(html.substring(i).replaceAll(RegExp(r'\s+'), ' ')));
  // ניקוי: בלי רווחים בתחילת שורה ובלי שורות ריקות בהתחלה ובסוף
  final out = <HtmlRun>[];
  var atLineStart = true;
  for (final r in runs) {
    var t = r.text;
    if (atLineStart) t = t.replaceFirst(RegExp(r'^ +'), '');
    if (t.isEmpty) continue;
    if (t == '\n' && out.isEmpty) continue;
    out.add(
      HtmlRun(
        t,
        bold: r.bold,
        italic: r.italic,
        underline: r.underline,
        heading: r.heading,
        href: r.href,
      ),
    );
    atLineStart = t.endsWith('\n');
  }
  while (out.isNotEmpty && out.last.text.trim().isEmpty) {
    out.removeLast();
  }
  return out;
}

/// טקסט פשוט (לעריכה, חיפוש והקראה).
String htmlToPlain(String html) =>
    parseHtml(html).map((r) => r.text).join().trim();

/// הקישורים (href) שבתיאור.
List<String> htmlLinks(String html) => [
      for (final r in parseHtml(html))
        if (r.href != null && r.href!.startsWith('http')) r.href!,
    ].toSet().toList();
