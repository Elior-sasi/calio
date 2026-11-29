import 'dart:convert';

import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('גיבוי ושחזור למכשיר חדש', () {
    final a = CalioRepository(CalioDatabase.inMemory());
    final e = CalEvent.timed(
        calendarId: 'local-personal',
        title: 'פגישה',
        start: DateTime(2026, 12, 1, 10),
        end: DateTime(2026, 12, 1, 11));
    a.saveEvent(e.copyWith(categories: ['c1']));
    a.saveCategory(const EventCategory(id: 'c1', name: 'עבודה', color: 1));
    a.saveTask(CalTask.create('לקנות חלב').copyWith(
        subtasks: const [Subtask('חלב'), Subtask('לחם', done: true)]));
    final json =
        jsonDecode(jsonEncode(a.exportBackup())) as Map<String, dynamic>;

    final b = CalioRepository(CalioDatabase.inMemory());
    expect(b.importBackup(json), greaterThan(3));
    expect(b.event(e.id)!.title, 'פגישה');
    expect(b.event(e.id)!.categories, ['c1']);
    expect(b.categories().single.name, 'עבודה');
    expect(b.tasks().single.subtasks.length, 2);
  });
}
