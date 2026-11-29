/// "שליחת זמינות": חלונות פנויים בין האירועים, בשעות שנבחרו.
library;

import 'hebrew_date.dart';
import 'models.dart';

class FreeSlot {
  final DateTime start;
  final DateTime end;
  const FreeSlot(this.start, this.end);
  Duration get length => end.difference(start);
}

class Availability {
  /// חלונות פנויים בימים [from, from+days) בין השעות startHour-endHour.
  /// אירועי "יום שלם" לא חוסמים (כמו בגוגל), אירוע "לא ודאי" כן חוסם.
  static List<FreeSlot> freeSlots(List<CalEvent> events, CivilDate from,
      {int days = 7,
      int startHour = 9,
      int endHour = 18,
      int minMinutes = 30,
      DateTime? now}) {
    final out = <FreeSlot>[];
    final busy = events
        .where((e) => !e.allDay && e.startUtc != null && e.endUtc != null)
        .map((e) => (e.startUtc!.toLocal(), e.endUtc!.toLocal()))
        .toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 0; i < days; i++) {
      final d = from.addDays(i);
      var cursor = DateTime(d.year, d.month, d.day, startHour);
      final dayEnd = DateTime(d.year, d.month, d.day, endHour);
      if (now != null && cursor.isBefore(now)) {
        // מעגלים לרבע השעה הבא
        final m = ((now.minute + 14) ~/ 15) * 15;
        cursor = DateTime(now.year, now.month, now.day, now.hour)
            .add(Duration(minutes: m));
      }
      for (final b in busy) {
        if (!b.$2.isAfter(cursor) || !b.$1.isBefore(dayEnd)) continue;
        if (b.$1.isAfter(cursor) &&
            b.$1.difference(cursor).inMinutes >= minMinutes) {
          out.add(FreeSlot(cursor, b.$1));
        }
        if (b.$2.isAfter(cursor)) cursor = b.$2;
      }
      if (dayEnd.difference(cursor).inMinutes >= minMinutes) {
        out.add(FreeSlot(cursor, dayEnd));
      }
    }
    return out;
  }
}
