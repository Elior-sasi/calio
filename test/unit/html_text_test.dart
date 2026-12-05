import 'package:calio/domain/html_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const g =
      '<h1 style="color:#7F77DD">כותרת גדולה</h1><div style="background:#EEE">קופסה</div>'
      '<p><b>מודגש</b> <i>נטוי</i> <u>קו</u> <span style="color:red">כתום</span></p>'
      '<ul><li>רשימה</li></ul><a href="https://maps.google.com/?q=a&amp;b=1">ניווט</a>'
      '<br><img src="x.png"><table><tr><td>טבלה</td></tr></table>';
  test('HTML של Google לטקסט עם עיצוב בסיסי', () {
    expect(looksLikeHtml(g), isTrue);
    expect(looksLikeHtml('פגישה ב-3 < 4'), isFalse);
    final plain = htmlToPlain(g);
    expect(plain, isNot(contains('<')));
    expect(plain, contains('כותרת גדולה\n'));
    expect(plain, contains('• רשימה'));
    expect(plain, contains('טבלה'));
    final runs = parseHtml(g);
    expect(runs.firstWhere((r) => r.text.contains('כותרת')).heading, isTrue);
    expect(runs.firstWhere((r) => r.text == 'מודגש').bold, isTrue);
    expect(runs.firstWhere((r) => r.text == 'נטוי').italic, isTrue);
    expect(htmlLinks(g), ['https://maps.google.com/?q=a&b=1']);
  });
}
