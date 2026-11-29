import 'package:calio/domain/text_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('זיהוי טלפון, מייל וקישור', () {
    final a = TextActions.find(
        'להתקשר לאשר: 03-1234567 או 050-765-4321\nטופס: forms.gle/abc\nמייל: dana@example.com');
    expect(a.where((x) => x.kind == TextActionKind.phone).map((x) => x.value),
        ['03-1234567', '050-765-4321']);
    expect(a.firstWhere((x) => x.kind == TextActionKind.link).value,
        'forms.gle/abc');
    expect(a.firstWhere((x) => x.kind == TextActionKind.email).value,
        'dana@example.com');
    expect(a.first.kind, TextActionKind.email);
    expect(TextAction(TextActionKind.phone, '050-765-4321').whatsappNumber,
        '972507654321');
  });
}
