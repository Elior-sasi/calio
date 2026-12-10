/// ייצוא iCalendar (RFC 5545) - סעיף 4, 15.4.
library;

import 'html_text.dart';
import 'hebrew_date.dart';
import 'models.dart';
import 'recurrence.dart';

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n');

String _utc(DateTime d) {
  final u = d.toUtc();
  String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
  return '${p(u.year, 4)}${p(u.month)}${p(u.day)}T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
}

String _date(CivilDate d) => d.iso.replaceAll('-', '');

/// קיפול שורות ל-75 אוקטטים (UTF-8) לפי התקן.
String _fold(String line) {
  final out = StringBuffer();
  var bytes = 0;
  for (final rune in line.runes) {
    final ch = String.fromCharCode(rune);
    final len = rune < 0x80
        ? 1
        : rune < 0x800
            ? 2
            : rune < 0x10000
                ? 3
                : 4;
    if (bytes + len > 75) {
      out.write('\r\n ');
      bytes = 1;
    }
    out.write(ch);
    bytes += len;
  }
  return out.toString();
}

const _icsDays = ['SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'];

String? _rrule(String? encoded, [CivilDate? start]) {
  final r = Recurrence.decode(encoded);
  if (r == null) return null;
  final f = switch (r.freq) {
    RepeatFreq.daily => 'DAILY',
    RepeatFreq.weekly => 'WEEKLY',
    RepeatFreq.monthly => 'MONTHLY',
    RepeatFreq.yearly => 'YEARLY',
    // חזרה עברית אינה ניתנת לייצוג ב-RRULE; המופעים נפרשים בנפרד.
    RepeatFreq.hebrewYearly || RepeatFreq.hebrewMonthly => null,
  };
  if (f == null) return null;
  return [
    'FREQ=$f',
    if (r.interval != 1) 'INTERVAL=${r.interval}',
    if (r.until != null) 'UNTIL=${_date(r.until!)}',
    if (r.count != null) 'COUNT=${r.count}',
    if (r.freq == RepeatFreq.weekly && r.byDays.isNotEmpty)
      'BYDAY=${(r.byDays.toList()..sort()).map((d) => _icsDays[d]).join(',')}',
    if (r.freq == RepeatFreq.yearly &&
        start != null &&
        r.monthlyMode != MonthlyMode.day)
      'BYMONTH=${start.month}',
    if ((r.freq == RepeatFreq.monthly || r.freq == RepeatFreq.yearly) &&
        start != null)
      ...switch (r.monthlyMode) {
        MonthlyMode.nthWeekday => [
            'BYDAY=${(start.day - 1) ~/ 7 + 1}${_icsDays[start.weekday]}',
          ],
        MonthlyMode.lastWeekday => ['BYDAY=-1${_icsDays[start.weekday]}'],
        MonthlyMode.lastDay => ['BYMONTHDAY=-1'],
        MonthlyMode.day => const <String>[],
      },
    if (r.freq == RepeatFreq.monthly && r.months.isNotEmpty)
      'BYMONTH=${(r.months.toList()..sort()).join(',')}',
  ].join(';');
}

/// תיאור עם HTML (מ-Google) - טקסט רגיל בקובץ ובשיתוף.
String _plain(String d) => looksLikeHtml(d) ? htmlToPlain(d) : d;

List<String> _vevent(CalEvent e, DateTime now) {
  final lines = <String>[
    'BEGIN:VEVENT',
    'UID:${e.id}@calio',
    'DTSTAMP:${_utc(now)}',
    if (e.allDay) ...[
      'DTSTART;VALUE=DATE:${_date(e.startDate!)}',
      'DTEND;VALUE=DATE:${_date(e.endDateExclusive!)}',
    ] else ...[
      'DTSTART:${_utc(e.startUtc!)}',
      'DTEND:${_utc(e.endUtc!)}',
    ],
    'SUMMARY:${_esc(e.sticker == null ? e.title : '${e.sticker} ${e.title}')}',
    if (e.description != null && e.description!.isNotEmpty)
      'DESCRIPTION:${_esc(_plain(e.description!))}',
    if (e.location != null && e.location!.isNotEmpty)
      'LOCATION:${_esc(e.location!)}',
    // הזמנה: המשתתפים (נפתח ביומן של המקבל כהזמנה)
    for (final a in e.attendees)
      'ATTENDEE;CN=${_esc(a.display)};RSVP=TRUE;PARTSTAT=${switch (a.status) {
        'accepted' => 'ACCEPTED',
        'declined' => 'DECLINED',
        'tentative' => 'TENTATIVE',
        _ => 'NEEDS-ACTION',
      }}:mailto:${a.email}',
  ];
  final rr = _rrule(e.rrule, e.occurrenceDate);
  if (rr != null) {
    lines.add('RRULE:$rr');
    for (final x in e.exdates) {
      final d = CivilDate.parse(x);
      lines.add(
        e.allDay
            ? 'EXDATE;VALUE=DATE:${_date(d)}'
            : 'EXDATE:${_utc(e.occurrenceOn(d).startUtc!)}',
      );
    }
  }
  for (final m in e.reminders) {
    lines.addAll([
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:${_esc(e.title)}',
      'TRIGGER:-PT${m}M',
      'END:VALARM',
    ]);
  }
  lines.add('END:VEVENT');
  return lines;
}

/// קובץ ICS לאירועים. אירוע עם חזרה עברית נפרש למופעים בטווח [from, to).
String buildIcs(
  List<CalEvent> events, {
  DateTime? now,
  List<CalEvent> expandedHebrew = const [],
}) {
  final t = now ?? DateTime.now();
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Calio//Calio 0.1//HE',
    'CALSCALE:GREGORIAN',
    for (final e in events) ..._vevent(e, t),
    for (final e in expandedHebrew) ..._vevent(e, t),
    'END:VCALENDAR',
  ];
  return '${lines.map(_fold).join('\r\n')}\r\n';
}

/// טקסט לשיתוף (וואטסאפ ודומיו).
String shareText(
  CalEvent e,
  String Function(CivilDate) dayLong,
  String Function(DateTime) hhmm,
) {
  final title = e.sticker == null ? e.title : '${e.sticker} ${e.title}';
  final when = e.allDay
      ? (e.endDateExclusive!.fixed - e.startDate!.fixed > 1
          ? '${dayLong(e.startDate!)} - ${dayLong(e.endDateExclusive!.addDays(-1))}'
          : dayLong(e.startDate!))
      : '${dayLong(CivilDate.fromDateTime(e.startUtc!.toLocal()))} · ${hhmm(e.startUtc!.toLocal())}-${hhmm(e.endUtc!.toLocal())}';
  return [
    '📅 $title',
    when,
    if (e.location != null && e.location!.isNotEmpty) '📍 ${e.location}',
    if (e.description != null && e.description!.isNotEmpty)
      _plain(e.description!),
  ].join('\n');
}
