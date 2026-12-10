/// חילוץ אירועים ומשימות מטקסט חופשי (הודעת וואטסאפ, מודעה, מסמך, טקסט מצילום).
/// רץ במכשיר בלבד, על בסיס פענוח "הוספה מהירה".
library;

import 'hebrew_date.dart';
import 'quick_add.dart';

class ExtractedItem {
  final String title;
  final CivilDate? date;
  final int? hour;
  final int? minute;
  final int? durationMinutes;
  final String? location;
  final bool isTask;

  /// השורה המקורית - נשמרת בתיאור האירוע כקישור למקור.
  final String source;

  const ExtractedItem({
    required this.title,
    this.date,
    this.hour,
    this.minute,
    this.durationMinutes,
    this.location,
    this.isTask = false,
    required this.source,
  });

  bool get hasTime => hour != null;
}

class EventExtractor {
  // [12/11/2026, 14:03] דנה: ...   או   12.11.26, 14:03 - דנה: ...
  static final _waPrefix = RegExp(
    r'^\[?\d{1,2}[./]\d{1,2}[./]\d{2,4},?\s+\d{1,2}:\d{2}(?::\d{2})?\]?\s*-?\s*[^:]{1,40}:\s*',
  );
  static final _bareTime = RegExp(
    r'(^|[\s(])(?<!ב)(?<!ב-)(\d{1,2}:\d{2})(?=$|[\s),.])',
  );
  static final _taskWords = RegExp(
    r'(^|\s)(לזכור|לא לשכוח|צריך ל|צריכה ל|להביא|לקנות|לשלם|להתקשר|לשלוח|להגיש|משימה)',
  );
  static final _location = RegExp(
    r'(?:^|\s)(?:ב?מקום|כתובת|מיקום)\s*:\s*(.+)$',
  );
  static final _datesInText = RegExp(r'\d{1,2}[./]\d{1,2}');

  /// כל הפריטים שנמצאו בטקסט.
  static List<ExtractedItem> extract(String text, CivilDate today) {
    final out = <ExtractedItem>[];
    CivilDate?
        contextDate; // תאריך מכותרת (למשל שורה "יום ראשון 3.12" בלוח משמרות)
    String? lastLocation;
    for (var raw in text.split(RegExp(r'[\n\r]+'))) {
      var line = raw.replaceFirst(_waPrefix, '').trim();
      if (line.isEmpty) continue;
      final loc = _location.firstMatch(line);
      if (loc != null) {
        lastLocation = loc.group(1)!.trim();
        if (out.isNotEmpty && out.last.location == null && !out.last.isTask) {
          final p = out.removeLast();
          out.add(
            ExtractedItem(
              title: p.title,
              date: p.date,
              hour: p.hour,
              minute: p.minute,
              durationMinutes: p.durationMinutes,
              location: lastLocation,
              source: '${p.source}\n$line',
            ),
          );
        }
        continue;
      }
      final norm = line.replaceAllMapped(
        _bareTime,
        (m) => '${m.group(1)}בשעה ${m.group(2)}',
      );
      final r = QuickAdd.parse(norm, today);
      final title = _clean(r.title);
      if (r.date != null &&
          !r.hasTime &&
          (title.length < 3 || _onlyDate(title))) {
        // שורת כותרת עם תאריך בלבד - חל על השורות שאחריה
        contextDate = r.date;
        continue;
      }
      // רק עם תאריך או שעה ("כל יום" לבד הוא לא אירוע)
      if ((r.date != null || r.hasTime) && title.length >= 2) {
        out.add(
          ExtractedItem(
            title: title,
            date: r.date == null ||
                    (r.date == today &&
                        contextDate != null &&
                        !_hasDateWord(line))
                ? (contextDate ?? r.date)
                : r.date,
            hour: r.hour,
            minute: r.minute,
            durationMinutes: r.durationMinutes,
            source: line,
          ),
        );
      } else if (_taskWords.hasMatch(line) && line.length <= 120) {
        out.add(
          ExtractedItem(
            title: _clean(line),
            date: contextDate,
            isTask: true,
            source: line,
          ),
        );
      }
    }
    return out;
  }

  static bool _hasDateWord(String s) =>
      _datesInText.hasMatch(s) || RegExp(r'היום|מחר|יום\s').hasMatch(s);

  static bool _onlyDate(String t) =>
      RegExp(r'^(יום\s+)?(ראשון|שני|שלישי|רביעי|חמישי|שישי|שבת)?[\s,]*$')
          .hasMatch(t);

  static String _clean(String s) => s
      .replaceAll(RegExp(r'^[\s\-–•*:,]+|[\s\-–•*:,]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
