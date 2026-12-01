import 'package:calio/features/calendar/month_grid.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

// גופן הבדיקות: כל תו ברוחב גודל הגופן (10) - רוחב 60 = 6 תווים
void main() {
  const st = TextStyle(fontSize: 10);
  List<String> wrap(String t, double w) =>
      wrapWordLines(t, st, w, TextScaler.noScaling, 8);
  String plain(String l) => l
      .replaceAll('\u200B', '')
      .replaceAll('\u2060', '')
      .replaceAll('\u00A0', ' ');

  test('word wider than the line breaks after a prefix letter (book style)',
      () {
    final lines = wrap('יוצאים להרפתקה', 60).map(plain).toList();
    expect(lines.join(' '), contains('ל־'));
    expect(lines, contains('הרפתקה'));
    for (final l in lines) {
      expect(l.length <= 6, isTrue, reason: 'line "$l" wider than the cell');
    }
  });

  test('no prefix fit: breaks at the furthest point with a maqaf', () {
    final lines = wrap('התכתבויות', 60).map(plain).toList();
    expect(lines.first.endsWith('־'), isTrue);
    expect(lines.join().replaceAll('־', ''), 'התכתבויות');
    for (final l in lines) {
      expect(l.length <= 6, isTrue, reason: 'line "$l" wider than the cell');
    }
  });

  test('words that fit are never broken', () {
    expect(wrap('חנוכה ה׳', 200).map(plain).toList(), ['חנוכה ה׳']);
    expect(wrap('פגישה עם דנה', 60).map(plain).join('|'), isNot(contains('־')));
  });
}
