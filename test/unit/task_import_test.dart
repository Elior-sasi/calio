import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/integrations/task_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('המרת משימה מ-Google Tasks ומתזכורות Apple', () {
    final g = TaskImportService.googleTask('L1', {
      'id': 'T1',
      'title': 'לקנות חלב',
      'due': '2026-12-01T00:00:00.000Z',
      'status': 'completed',
      'completed': '2026-11-30T10:00:00.000Z',
    });
    expect(g.id, 'gtask:L1:T1');
    expect(g.dueDate, const CivilDate(2026, 12, 1));
    expect(g.done, isTrue);
    final a = TaskImportService.appleTask({
      'id': 'R1',
      'title': 'להתקשר',
      'due': '2026-12-02',
      'completed': false,
      'priority': 1
    });
    expect(a.id, 'reminder:R1');
    expect(a.done, isFalse);
    expect(a.priority, 1);
  });

  test('החלפת משימות מיובאות לא נוגעת במשימות מקומיות', () {
    final repo = CalioRepository(CalioDatabase.inMemory());
    final g = TaskImportService.googleTask('L', {'id': 'X', 'title': 'מגוגל'});
    repo.replaceProviderTasks('gtask', [g]);
    expect(repo.tasks().length, 1);
    repo.replaceProviderTasks('gtask', const []);
    expect(repo.tasks(), isEmpty);
  });

  test('מיפוי משימה מסמסונג לפי שמות עמודות אפשריים', () {
    final t = TaskImportService.samsungTask({
      '_source': 'content://com.android.calendar/syncTasks',
      '_id': 7,
      'subject': 'לשלם חשבון',
      'due_date': DateTime(2026, 12, 3, 12).millisecondsSinceEpoch,
      'complete': 0,
      'deleted': 0,
    });
    expect(t!.id, 'samsung:c:7');
    expect(t.dueDate, const CivilDate(2026, 12, 3));
    expect(t.done, isFalse);
    expect(
        TaskImportService.samsungTask({'_id': 1, 'deleted': 1, 'subject': 'x'}),
        isNull);
  });
}
