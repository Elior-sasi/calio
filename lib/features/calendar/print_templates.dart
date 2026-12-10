import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/holidays.dart';
import '../../domain/models.dart';
import 'day_items.dart';

/// תבניות ההדפסה / PDF.
enum PrintTemplate {
  month('לוח חודשי', 'החודש כולו במבט אחד, עם צבעי האירועים'),
  list('רשימה', 'כל האירועים לפי יום, עם שעה ומקום. הכי נוח לקריאה'),
  week('מתכנן שבועי', 'שבוע בעמוד, עם מקום לכתוב ביד'),
  year('שנתי', '12 חודשים בעמוד אחד, עם חגים וימים מסומנים'),
  day('יומי', 'יום בעמוד: שעות, אירועים ומשימות לסימון'),
  tasks('רשימת משימות', 'משימות ותתי-משימות עם תיבות סימון ותאריכי יעד');

  final String label;
  final String description;
  const PrintTemplate(this.label, this.description);

  bool get defaultLandscape =>
      this == PrintTemplate.month || this == PrintTemplate.year;

  /// מה סופרים בטווח: חודשים, ימים או שנים.
  PrintUnit get unit => switch (this) {
        PrintTemplate.day => PrintUnit.days,
        PrintTemplate.year => PrintUnit.years,
        _ => PrintUnit.months,
      };
}

enum PrintUnit { months, days, years }

class PrintOptions {
  final PrintTemplate template;

  /// תחילת הטווח (חודש: היום הראשון בו; יומי: היום עצמו; שנתי: השנה).
  final CivilDate start;

  /// כמה חודשים / ימים / שנים.
  final int count;
  final bool color;
  final bool landscape;
  final bool includeDone;

  PrintOptions({
    required this.template,
    required this.start,
    this.count = 1,
    this.color = true,
    bool? landscape,
    this.includeDone = false,
  }) : landscape = landscape ?? template.defaultLandscape;

  PdfPageFormat get pageFormat =>
      landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;

  /// היום הראשון אחרי הטווח.
  CivilDate get end => switch (template.unit) {
        PrintUnit.days => start.addDays(count),
        PrintUnit.years => CivilDate(start.year + count, 1, 1),
        PrintUnit.months => _monthStart(start.year, start.month + count),
      };

  CivilDate get rangeStart => switch (template.unit) {
        PrintUnit.days => start,
        PrintUnit.years => CivilDate(start.year, 1, 1),
        PrintUnit.months => CivilDate(start.year, start.month, 1),
      };

  String get title {
    final s = rangeStart;
    final last = end.addDays(-1);
    switch (template.unit) {
      case PrintUnit.years:
        return count == 1 ? '${s.year}' : '${s.year}-${last.year}';
      case PrintUnit.days:
        return count == 1
            ? dayLongHe(s)
            : '${dayShortHe(s)} - ${dayShortHe(last)}';
      case PrintUnit.months:
        return count == 1
            ? monthYearHe(s.year, s.month)
            : '${monthYearHe(s.year, s.month)} - ${monthYearHe(last.year, last.month)}';
    }
  }
}

CivilDate _monthStart(int year, int month) {
  final d = DateTime.utc(year, month, 1);
  return CivilDate(d.year, d.month, 1);
}

int _daysIn(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// הגופנים: Open Sans (עברית, ספרות ולטינית) ו-Noto Sans Hebrew לגרש
/// ולגרשיים. מצורפים לאפליקציה, כך שההדפסה עובדת גם בלי אינטרנט.
class PrintFonts {
  final pw.Font regular;
  final pw.Font bold;
  final pw.Font hebrewRegular;
  final pw.Font hebrewBold;
  const PrintFonts(
    this.regular,
    this.bold,
    this.hebrewRegular,
    this.hebrewBold,
  );

  static const files = [
    'OpenSans-Regular.ttf',
    'OpenSans-Bold.ttf',
    'NotoSansHebrew-Regular.ttf',
    'NotoSansHebrew-Bold.ttf',
  ];

  factory PrintFonts.fromBytes(List<ByteData> b) => PrintFonts(
        pw.Font.ttf(b[0]),
        pw.Font.ttf(b[1]),
        pw.Font.ttf(b[2]),
        pw.Font.ttf(b[3]),
      );
}

/// שורה אחת ביום (אירוע, חג, זמן שבת או משימה).
class _Line {
  final String text;
  final String? time;
  final String? detail;
  final int? argb;
  final bool isTask;
  final bool done;
  final bool holiday;
  final DateTime? sortAt;
  const _Line(
    this.text, {
    this.time,
    this.detail,
    this.argb,
    this.isTask = false,
    this.done = false,
    this.holiday = false,
    this.sortAt,
  });
}

class _Builder {
  final AppServices s;
  final PrintOptions o;
  _Builder(this.s, this.o);

  static const _ink = PdfColors.black;
  static const _muted = PdfColors.grey700;
  static const _rule = PdfColors.grey400;
  static const _fill = PdfColors.grey200;

  PdfColor? _c(int? argb) =>
      (o.color && argb != null) ? PdfColor.fromInt(argb) : null;

  PdfColor get _holidayColor => o.color ? PdfColors.red800 : _ink;

  List<_Line> lines(CivilDate d, {bool withTasks = true}) => [
        for (final i in itemsForDay(s, d, includeTasks: withTasks))
          switch (i) {
            final EventItem e => _Line(
                e.event.sticker == null
                    ? e.event.title
                    : '${e.event.sticker} ${e.event.title}',
                time: e.event.allDay ? null : _timeRange(e.event),
                detail: e.event.location,
                argb: e.color,
                sortAt: e.event.allDay ? null : e.event.startUtc!.toLocal(),
              ),
            HolidayItem(:final title) => _Line(title, holiday: true),
            ShabbatItem(:final time) => _Line(
                time.title,
                time: hhmm(time.time.toLocal()),
                holiday: true,
                sortAt: time.time.toLocal(),
              ),
            TaskItem t => _Line(t.task.title, isTask: true, done: t.done),
          },
      ];

  String _timeRange(CalEvent e) {
    final a = hhmm(e.startUtc!.toLocal());
    final end = e.endUtc;
    if (end == null || !end.isAfter(e.startUtc!)) return a;
    return '$a-${hhmm(end.toLocal())}';
  }

  String _shortTime(_Line l) => l.time?.split('-').first ?? '';

  pw.Widget box({bool done = false, double size = 8}) => pw.Container(
        width: size,
        height: size,
        decoration: pw.BoxDecoration(
          color: done ? PdfColors.grey600 : null,
          border: pw.Border.all(color: _ink, width: 0.7),
        ),
      );

  pw.Widget swatch(int? argb, {double h = 7}) {
    final c = _c(argb);
    if (c == null) return pw.SizedBox(width: 0);
    return pw.Container(
      width: 2.5,
      height: h,
      margin: const pw.EdgeInsets.only(left: 2),
      color: c,
    );
  }

  /// שורה קצרה בתוך תא (חודשי, שבועי).
  pw.Widget compactLine(_Line l, double size) {
    final style = pw.TextStyle(
      fontSize: size,
      color: l.holiday ? _holidayColor : _ink,
      fontWeight: l.holiday ? pw.FontWeight.bold : null,
      decoration: l.done ? pw.TextDecoration.lineThrough : null,
    );
    final t = l.time == null ? l.text : '${_shortTime(l)} ${l.text}';
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 1),
      child: pw.Row(
        children: [
          if (l.isTask) ...[
            box(done: l.done, size: size - 1),
            pw.SizedBox(width: 2),
          ],
          if (!l.isTask && !l.holiday) swatch(l.argb, h: size),
          pw.Expanded(
            child: pw.Text(
              t,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: style,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget header(String title, String subtitle) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Text(
                subtitle,
                style: const pw.TextStyle(fontSize: 12, color: _muted),
              ),
            ),
            pw.Text('Calio',
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ],
        ),
      );

  String hebDay(CivilDate d, {bool withMonth = false}) {
    final h = HebrewDate.fromCivil(d);
    return withMonth || h.day == 1
        ? '${gematria(h.day)} ${h.monthName}'
        : gematria(h.day);
  }

  pw.Widget footer(pw.Context ctx) => pw.Container(
        alignment: pw.Alignment.center,
        margin: const pw.EdgeInsets.only(top: 6),
        child: pw.Text(
          'עמוד ${ctx.pageNumber} מתוך ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      );

  pw.EdgeInsets get margin => const pw.EdgeInsets.all(22);

  // ---------- 1. לוח חודשי ----------
  List<pw.Page> monthPages() {
    final out = <pw.Page>[];
    for (var m = o.rangeStart;
        m.isBefore(o.end);
        m = _monthStart(m.year, m.month + 1)) {
      out.add(_monthPage(m.year, m.month));
    }
    return out;
  }

  pw.Page _monthPage(int year, int month) {
    final first = CivilDate(year, month, 1);
    final start = first.addDays(-first.weekday);
    final rows = ((first.weekday + _daysIn(year, month)) / 7).ceil();
    final fmt = o.pageFormat;
    final avail = fmt.height - margin.vertical - 34 - 18;
    final cellH = avail / rows;
    final maxLines = ((cellH - 16) / 9).floor().clamp(1, 12);
    return pw.Page(
      pageFormat: fmt,
      margin: margin,
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          header(monthYearHe(year, month), hebrewMonthRange(year, month)),
          pw.Row(
            children: [
              for (final l in weekdayNamesHe)
                pw.Expanded(
                  child: pw.Container(
                    height: 18,
                    alignment: pw.Alignment.center,
                    decoration: pw.BoxDecoration(
                      color: _fill,
                      border: pw.Border.all(color: _rule, width: 0.5),
                    ),
                    child: pw.Text(
                      l,
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          for (var w = 0; w < rows; w++)
            pw.Row(
              children: [
                for (var i = 0; i < 7; i++)
                  pw.Expanded(
                    child: _monthCell(
                      start.addDays(w * 7 + i),
                      month,
                      cellH,
                      maxLines,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  pw.Widget _monthCell(CivilDate d, int month, double h, int maxLines) {
    final border = pw.Border.all(color: _rule, width: 0.5);
    if (d.month != month) {
      return pw.Container(
        height: h,
        decoration: pw.BoxDecoration(
          color: o.color ? PdfColors.grey100 : null,
          border: border,
        ),
      );
    }
    final ls = lines(d);
    final shown = ls.length > maxLines ? ls.take(maxLines - 1).toList() : ls;
    final more = ls.length - shown.length;
    return pw.Container(
      height: h,
      padding: const pw.EdgeInsets.all(2.5),
      decoration: pw.BoxDecoration(border: border),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            children: [
              pw.Text(
                '${d.day}',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 10,
                ),
              ),
              pw.SizedBox(width: 3),
              if (s.settings.showHebrewDate)
                pw.Text(
                  hebDay(d),
                  style: const pw.TextStyle(fontSize: 7, color: _muted),
                ),
            ],
          ),
          for (final l in shown) compactLine(l, 7),
          if (more > 0)
            pw.Text(
              'ועוד $more',
              style: const pw.TextStyle(fontSize: 6.5, color: _muted),
            ),
        ],
      ),
    );
  }

  // ---------- 2. רשימה ----------
  pw.Page listPage() => pw.MultiPage(
        pageFormat: o.pageFormat,
        margin: margin,
        textDirection: pw.TextDirection.rtl,
        header: (ctx) =>
            ctx.pageNumber == 1 ? header(o.title, _hebRange()) : pw.SizedBox(),
        footer: footer,
        build: (_) {
          final out = <pw.Widget>[];
          int? month;
          for (var d = o.rangeStart; d.isBefore(o.end); d = d.addDays(1)) {
            final ls = lines(d);
            if (ls.isEmpty) continue;
            if (month != d.month && o.count > 1) {
              month = d.month;
              out.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 10, bottom: 2),
                  child: pw.Text(
                    monthYearHe(d.year, d.month),
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              );
            }
            out.add(
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 8, bottom: 2),
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: _rule)),
                ),
                child: pw.Text(
                  '${dayLongHe(d)} · ${hebDay(d, withMonth: true)}',
                  style: pw.TextStyle(
                      fontSize: 11, fontWeight: pw.FontWeight.bold),
                ),
              ),
            );
            for (final l in ls) out.add(_listRow(l));
          }
          if (out.isEmpty) {
            out.add(
              pw.Text(
                'אין אירועים בטווח הזה',
                style: const pw.TextStyle(fontSize: 12, color: _muted),
              ),
            );
          }
          return out;
        },
      );

  pw.Widget _listRow(_Line l) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 62,
              child: l.isTask
                  ? pw.Row(children: [box(done: l.done)])
                  : pw.Text(
                      l.time ?? (l.holiday ? '' : 'כל היום'),
                      style: const pw.TextStyle(fontSize: 10, color: _muted),
                    ),
            ),
            if (!l.isTask && !l.holiday) swatch(l.argb, h: 11),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    l.text,
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      color: l.holiday ? _holidayColor : _ink,
                      decoration: l.done ? pw.TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (l.detail case final loc? when loc.trim().isNotEmpty)
                    pw.Text(
                      'מקום: $loc',
                      style: const pw.TextStyle(fontSize: 9, color: _muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  String _hebRange() {
    final a = HebrewDate.fromCivil(o.rangeStart);
    final b = HebrewDate.fromCivil(o.end.addDays(-1));
    if (a.year == b.year && a.month == b.month) {
      return '${a.monthName} ${gematriaYear(a.year)}';
    }
    return '${a.monthName} ${gematriaYear(a.year)} - ${b.monthName} ${gematriaYear(b.year)}';
  }

  // ---------- 3. מתכנן שבועי ----------
  List<pw.Page> weekPages() {
    final out = <pw.Page>[];
    final first = o.rangeStart.addDays(-o.rangeStart.weekday);
    for (var w = first; w.isBefore(o.end); w = w.addDays(7)) {
      out.add(_weekPage(w));
    }
    return out;
  }

  pw.Page _weekPage(CivilDate sunday) {
    final last = sunday.addDays(6);
    final title = sunday.month == last.month
        ? 'שבוע ${sunday.day}-${last.day} ב${gregorianMonthsHe[sunday.month - 1]} ${sunday.year}'
        : 'שבוע ${dayShortHe(sunday)} - ${dayShortHe(last)} ${last.year}';
    final cols = o.landscape ? 4 : 2;
    final rows = 8 ~/ cols;
    final fmt = o.pageFormat;
    final cellH = (fmt.height - margin.vertical - 34) / rows;
    final maxLines = ((cellH - 22) / 10).floor().clamp(1, 20);
    pw.Widget cell(int i) {
      if (i == 7) {
        return _cellBox(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'הערות',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              ..._writingLines(maxLines),
            ],
          ),
          cellH,
        );
      }
      final d = sunday.addDays(i);
      final ls = lines(d);
      final shown = ls.take(maxLines).toList();
      return _cellBox(
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              children: [
                pw.Text(
                  '${weekdayNamesHe[d.weekday]} ${d.day}.${d.month}',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(width: 4),
                pw.Text(
                  hebDay(d, withMonth: true),
                  style: const pw.TextStyle(fontSize: 8, color: _muted),
                ),
              ],
            ),
            pw.SizedBox(height: 2),
            for (final l in shown) compactLine(l, 8.5),
            ..._writingLines(maxLines - shown.length),
          ],
        ),
        cellH,
      );
    }

    return pw.Page(
      pageFormat: fmt,
      margin: margin,
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          header(
            title,
            '${hebDay(sunday, withMonth: true)} - ${hebDay(last, withMonth: true)}',
          ),
          for (var r = 0; r < rows; r++)
            pw.Row(
              children: [
                for (var c = 0; c < cols; c++)
                  pw.Expanded(child: cell(r * cols + c)),
              ],
            ),
        ],
      ),
    );
  }

  pw.Widget _cellBox(pw.Widget child, double h) => pw.Container(
        height: h,
        padding: const pw.EdgeInsets.all(4),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _rule, width: 0.5),
        ),
        child: child,
      );

  List<pw.Widget> _writingLines(int n) => [
        for (var i = 0; i < n; i++)
          pw.Container(
            height: 10,
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
              ),
            ),
          ),
      ];

  // ---------- 4. שנתי ----------
  List<pw.Page> yearPages() => [
        for (var y = o.rangeStart.year; y < o.end.year; y++) _yearPage(y),
      ];

  static const _marked = {
    HolidayCategory.major,
    HolidayCategory.cholHamoed,
    HolidayCategory.minor,
    HolidayCategory.fast,
  };

  pw.Page _yearPage(int year) {
    final from = CivilDate(year, 1, 1);
    final to = CivilDate(year + 1, 1, 1);
    final events = s.repo.eventsInRange(from, to);
    final cols = o.landscape ? 4 : 3;
    final rows = 12 ~/ cols;
    final fmt = o.pageFormat;
    final monthH = (fmt.height - margin.vertical - 34 - 18) / rows;
    final dayH = (monthH - 26) / 7;
    final dot = o.color ? PdfColors.blue700 : _ink;

    pw.Widget mini(int month) {
      final first = CivilDate(year, month, 1);
      final start = first.addDays(-first.weekday);
      return pw.Container(
        height: monthH,
        padding: const pw.EdgeInsets.all(4),
        child: pw.Column(
          children: [
            pw.Text(
              gregorianMonthsHe[month - 1],
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
            pw.Row(
              children: [
                for (final l in weekdayLettersHe)
                  pw.Expanded(
                    child: pw.Text(
                      l,
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 6.5, color: _muted),
                    ),
                  ),
              ],
            ),
            for (var w = 0; w < 6; w++)
              pw.Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    pw.Expanded(
                      child: () {
                        final d = start.addDays(w * 7 + i);
                        if (d.month != month) return pw.SizedBox(height: dayH);
                        final holiday = s
                            .dayInfo(d)
                            .holidays
                            .any((h) => _marked.contains(h.category));
                        final busy = events.any((e) => e.occursOn(d));
                        return pw.SizedBox(
                          height: dayH,
                          child: pw.Column(
                            mainAxisAlignment: pw.MainAxisAlignment.center,
                            children: [
                              pw.Container(
                                padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 1.5,
                                ),
                                decoration: holiday
                                    ? pw.BoxDecoration(
                                        border: pw.Border.all(
                                          color: _holidayColor,
                                          width: 0.6,
                                        ),
                                        borderRadius: pw.BorderRadius.circular(
                                          3,
                                        ),
                                      )
                                    : null,
                                child: pw.Text(
                                  '${d.day}',
                                  style: pw.TextStyle(
                                    fontSize: 7,
                                    color: holiday ? _holidayColor : _ink,
                                    fontWeight:
                                        busy ? pw.FontWeight.bold : null,
                                  ),
                                ),
                              ),
                              if (busy)
                                pw.Container(
                                  width: 2.2,
                                  height: 2.2,
                                  margin: const pw.EdgeInsets.only(top: 0.6),
                                  decoration: pw.BoxDecoration(
                                    color: dot,
                                    shape: pw.BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        );
                      }(),
                    ),
                ],
              ),
          ],
        ),
      );
    }

    final h1 = HebrewDate.fromCivil(from).year;
    final h2 = HebrewDate.fromCivil(to.addDays(-1)).year;
    return pw.Page(
      pageFormat: fmt,
      margin: margin,
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          header('$year', '${gematriaYear(h1)}-${gematriaYear(h2)}'),
          for (var r = 0; r < rows; r++)
            pw.Row(
              children: [
                for (var c = 0; c < cols; c++)
                  pw.Expanded(child: mini(r * cols + c + 1)),
              ],
            ),
          pw.Spacer(),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Container(
                width: 4,
                height: 4,
                decoration: pw.BoxDecoration(
                  color: dot,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.SizedBox(width: 3),
              pw.Text(
                'נקודה ומספר מודגש: יש אירועים',
                style: const pw.TextStyle(fontSize: 8, color: _muted),
              ),
              pw.SizedBox(width: 14),
              pw.Container(
                width: 9,
                height: 7,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: _holidayColor, width: 0.6),
                  borderRadius: pw.BorderRadius.circular(3),
                ),
              ),
              pw.SizedBox(width: 3),
              pw.Text(
                'מסגרת: חג או מועד',
                style: const pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- 5. יומי ----------
  List<pw.Page> dayPages() => [
        for (var d = o.rangeStart; d.isBefore(o.end); d = d.addDays(1))
          _dayPage(d),
      ];

  pw.Page _dayPage(CivilDate d) {
    final all = lines(d, withTasks: false);
    final untimed = all.where((l) => l.sortAt == null).toList();
    final timed = all.where((l) => l.sortAt != null).toList();
    var fromH = 7, toH = 22;
    for (final l in timed) {
      final h = l.sortAt!.hour;
      if (h < fromH) fromH = h;
      if (h > toH) toH = h;
    }
    final tasks = [
      ...s.repo.tasksDueOn(d).where((t) => o.includeDone || !t.done),
    ];
    final fmt = o.pageFormat;
    final hours = toH - fromH + 1;
    final taskLines = tasks.fold<int>(
      0,
      (n, t) => n + 1 + t.subtasks.length.clamp(0, 6),
    );
    final reserved =
        40 + untimed.length * 13 + 30 + taskLines.clamp(0, 14) * 12 + 60;
    final rowH = ((fmt.height - margin.vertical - reserved) / hours)
        .clamp(14.0, 40.0)
        .toDouble();

    pw.Widget hourRow(int h) {
      final inHour = timed.where((l) => l.sortAt!.hour == h).toList();
      return pw.Container(
        height: rowH,
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _rule, width: 0.5)),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 36,
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(top: 2),
                child: pw.Text(
                  '${h.toString().padLeft(2, '0')}:00',
                  style: const pw.TextStyle(fontSize: 9, color: _muted),
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final l in inHour.take(
                    ((rowH - 2) / 11).floor().clamp(1, 3),
                  ))
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1.5),
                      child: pw.Row(
                        children: [
                          if (!l.holiday) swatch(l.argb, h: 9),
                          pw.Expanded(
                            child: pw.Text(
                              '${l.time} ${l.text}',
                              maxLines: 1,
                              overflow: pw.TextOverflow.clip,
                              style: pw.TextStyle(
                                fontSize: 9.5,
                                color: l.holiday ? _holidayColor : _ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return pw.Page(
      pageFormat: fmt,
      margin: margin,
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          header(dayLongHe(d), hebDay(d, withMonth: true)),
          for (final l in untimed)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Row(
                children: [
                  if (!l.holiday) swatch(l.argb, h: 10),
                  pw.Text(
                    l.holiday ? l.text : 'כל היום: ${l.text}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: l.holiday ? pw.FontWeight.bold : null,
                      color: l.holiday ? _holidayColor : _ink,
                    ),
                  ),
                ],
              ),
            ),
          for (var h = fromH; h <= toH; h++) hourRow(h),
          pw.SizedBox(height: 10),
          pw.Text(
            'משימות',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 3),
          if (tasks.isEmpty)
            ..._writingLines(3)
          else
            for (final t in tasks.take(8)) ..._taskRows(t, compact: true),
          pw.SizedBox(height: 10),
          pw.Text(
            'הערות',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.Expanded(
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 6. רשימת משימות ----------
  pw.Page tasksPage() {
    final all = s.repo
        .tasks(includeCompleted: o.includeDone)
        .where((t) => t.deletedAt == null)
        .toList();
    final dated = all
        .where(
          (t) =>
              t.dueDate != null &&
              !t.dueDate!.isBefore(o.rangeStart) &&
              t.dueDate!.isBefore(o.end),
        )
        .toList()
      ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final undated = all.where((t) => t.dueDate == null).toList();
    pw.Widget section(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 4),
          child: pw.Text(
            t,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
        );
    return pw.MultiPage(
      pageFormat: o.pageFormat,
      margin: margin,
      textDirection: pw.TextDirection.rtl,
      header: (ctx) => ctx.pageNumber == 1
          ? header('משימות · ${o.title}', _hebRange())
          : pw.SizedBox(),
      footer: footer,
      build: (_) => [
        if (dated.isEmpty && undated.isEmpty)
          pw.Text(
            'אין משימות בטווח הזה',
            style: const pw.TextStyle(fontSize: 12, color: _muted),
          ),
        if (dated.isNotEmpty) section('לפי תאריך יעד'),
        for (final t in dated) ..._taskRows(t),
        if (undated.isNotEmpty) section('בלי תאריך יעד'),
        for (final t in undated) ..._taskRows(t),
      ],
    );
  }

  List<pw.Widget> _taskRows(CalTask t, {bool compact = false}) {
    final size = compact ? 10.0 : 11.0;
    final due = t.dueDate;
    return [
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: compact ? 1.5 : 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: box(done: t.done, size: size - 1),
            ),
            pw.SizedBox(width: 5),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    [
                      t.title,
                      if (t.priority > 0) '(חשוב)',
                      if (!compact && due != null) '· עד ${dayShortHe(due)}',
                    ].join(' '),
                    style: pw.TextStyle(
                      fontSize: size,
                      fontWeight: t.priority > 0 ? pw.FontWeight.bold : null,
                      decoration: t.done ? pw.TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (!compact && (t.notes ?? '').trim().isNotEmpty)
                    pw.Text(
                      t.notes!.trim(),
                      style: const pw.TextStyle(fontSize: 9, color: _muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      for (final st in compact ? t.subtasks.take(6) : t.subtasks)
        pw.Padding(
          padding: pw.EdgeInsets.only(
            right: 16,
            top: 1,
            bottom: compact ? 0.5 : 1.5,
          ),
          child: pw.Row(
            children: [
              box(done: st.done, size: size - 2),
              pw.SizedBox(width: 5),
              pw.Expanded(
                child: pw.Text(
                  st.title,
                  style: pw.TextStyle(
                    fontSize: size - 1,
                    decoration: st.done ? pw.TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// בונה את ה-PDF לפי התבנית והאפשרויות.
Future<Uint8List> buildPrintPdf(
  AppServices s,
  PrintOptions o,
  PrintFonts fonts,
) {
  final b = _Builder(s, o);
  final doc = pw.Document(
    title: '${o.template.label} · ${o.title}',
    creator: 'Calio',
    theme: pw.ThemeData.withFont(
      base: fonts.regular,
      bold: fonts.bold,
      fontFallback: [fonts.hebrewRegular, fonts.hebrewBold],
    ),
  );
  final pages = switch (o.template) {
    PrintTemplate.month => b.monthPages(),
    PrintTemplate.list => [b.listPage()],
    PrintTemplate.week => b.weekPages(),
    PrintTemplate.year => b.yearPages(),
    PrintTemplate.day => b.dayPages(),
    PrintTemplate.tasks => [b.tasksPage()],
  };
  for (final p in pages) {
    doc.addPage(p);
  }
  return doc.save();
}
