import 'package:calio/features/calendar/month_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('מצמיד מילים סביב גרש וגרשיים', () {
    expect(keepWordsWhole('החבר׳ה מגיעים'), 'החבר⁠׳⁠ה מגיעים');
    expect(keepWordsWhole('ר״ח כסלו'), 'ר⁠״⁠ח כסלו');
    expect(keepWordsWhole('נר א׳'), 'נר א׳');
  });
}
