import 'hebrew_date.dart';
import 'models.dart';

/// פענוח קובץ יומן (ICS / הזמנה מהמייל) לאירועים. תומך באירועי יום שלם,
/// שעות ב-UTC (Z) או בזמן מקומי, שורות מקופלות ותווים מוברחים.
class IcsImport {
  static List<CalEvent> parse(String text, {required String calendarId}) {
    // פריסת שורות מקופלות (שורה שמתחילה ברווח ממשיכה את הקודמת)
    final raw = text.replaceAll('\r\n', '\n').split('\n');
    final lines = <String>[];
    for (final l in raw) {
      if ((l.startsWith(' ') || l.startsWith('\t')) && lines.isNotEmpty) {
        lines[lines.length - 1] += l.substring(1);
      } else {
        lines.add(l);
      }
    }
    final out = <CalEvent>[];
    Map<String, ({String value, Map<String, String> params})>? cur;
    for (final l in lines) {
      if (l == 'BEGIN:VEVENT') {
        cur = {};
      } else if (l == 'END:VEVENT' && cur != null) {
        final e = _event(cur, calendarId);
        if (e != null) out.add(e);
        cur = null;
      } else if (cur != null) {
        final i = l.indexOf(':');
        if (i <= 0) continue;
        final head = l.substring(0, i).split(';');
        final params = <String, String>{
          for (final p in head.skip(1))
            if (p.contains('='))
              p.substring(0, p.indexOf('=')).toUpperCase(): p.substring(
                p.indexOf('=') + 1,
              ),
        };
        cur.putIfAbsent(
          head.first.toUpperCase(),
          () => (value: l.substring(i + 1), params: params),
        );
      }
    }
    return out;
  }

  static String _unescape(String s) => s
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\N', '\n')
      .replaceAll(r'\,', ',')
      .replaceAll(r'\;', ';')
      .replaceAll(r'\\', r'\');

  static CalEvent? _event(
    Map<String, ({String value, Map<String, String> params})> m,
    String calendarId,
  ) {
    final start = m['DTSTART'];
    if (start == null) return null;
    final title = _unescape(m['SUMMARY']?.value ?? '').trim();
    final desc =
        m['DESCRIPTION'] == null ? null : _unescape(m['DESCRIPTION']!.value);
    final loc = m['LOCATION'] == null ? null : _unescape(m['LOCATION']!.value);
    final allDay = start.params['VALUE'] == 'DATE' || start.value.length == 8;
    if (allDay) {
      final s = _date(start.value);
      final endRaw = m['DTEND']?.value;
      var e = endRaw == null ? s.addDays(1) : _date(endRaw);
      if (!e.isAfter(s)) e = s.addDays(1);
      return CalEvent.allDayEvent(
        calendarId: calendarId,
        title: title.isEmpty ? '(ללא כותרת)' : title,
        start: s,
        endExclusive: e,
        description: desc,
        location: loc,
      );
    }
    final s = _dateTime(start.value);
    final endRaw = m['DTEND']?.value;
    var e =
        endRaw == null ? s.add(const Duration(hours: 1)) : _dateTime(endRaw);
    if (e.isBefore(s)) e = s;
    return CalEvent.timed(
      calendarId: calendarId,
      title: title.isEmpty ? '(ללא כותרת)' : title,
      start: s,
      end: e,
      description: desc,
      location: loc,
    );
  }

  static CivilDate _date(String v) => CivilDate(
        int.parse(v.substring(0, 4)),
        int.parse(v.substring(4, 6)),
        int.parse(v.substring(6, 8)),
      );

  /// 20261201T100000Z = UTC; בלי Z = שעון מקומי (גם עם TZID - קירוב סביר בישראל)
  static DateTime _dateTime(String v) {
    final y = int.parse(v.substring(0, 4)),
        mo = int.parse(v.substring(4, 6)),
        d = int.parse(v.substring(6, 8));
    final h = v.length >= 11 ? int.parse(v.substring(9, 11)) : 0;
    final mi = v.length >= 13 ? int.parse(v.substring(11, 13)) : 0;
    final se = v.length >= 15 ? int.parse(v.substring(13, 15)) : 0;
    return v.endsWith('Z')
        ? DateTime.utc(y, mo, d, h, mi, se).toLocal()
        : DateTime(y, mo, d, h, mi, se);
  }
}
