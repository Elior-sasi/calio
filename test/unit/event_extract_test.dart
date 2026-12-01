import 'package:calio/domain/event_extract.dart';
import 'package:calio/integrations/ai_extract.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const today = CivilDate(2026, 11, 29);
  test('הודעת וואטסאפ', () {
    final r = EventExtractor.extract(
        '[28/11/2026, 21:03] דנה: יום הולדת לנועה 5.12 ב-17:00\n'
        '[28/11/2026, 21:04] דנה: ולא לשכוח להביא עוגה',
        today);
    expect(r.length, 2);
    expect(r[0].title, 'יום הולדת לנועה');
    expect(r[0].date, const CivilDate(2026, 12, 5));
    expect(r[0].hour, 17);
    expect(r[1].isTask, isTrue);
  });
  test('לוח משמרות עם כותרת תאריך', () {
    final r = EventExtractor.extract(
        'יום ראשון 6.12\nמשמרת בוקר 7:00-15:00\n', today);
    expect(r.single.date, const CivilDate(2026, 12, 6));
    expect(r.single.hour, 7);
    expect(r.single.durationMinutes, 480);
  });
  test('מודעה עם מיקום', () {
    final r = EventExtractor.extract(
        'הופעה של הלהקה 10.1.2027 בשעה 21:00\nמקום: בארבי, תל אביב', today);
    expect(r.single.location, 'בארבי, תל אביב');
    expect(r.single.date, const CivilDate(2027, 1, 10));
  });

  test('פענוח תשובת Groq', () {
    final r = AiExtractService.parseItems(
        'הנה: {"items":[{"title":"משמרת ערב","date":"2026-12-02","start":"15:00","end":"23:00","location":null,"task":false,"source":"ערב 15-23"}]}');
    expect(r.single.title, 'משמרת ערב');
    expect(r.single.durationMinutes, 480);
    expect(r.single.date, const CivilDate(2026, 12, 2));
  });
  test('"כל יום" בלי תאריך או שעה הוא לא אירוע', () {
    final r = EventExtractor.extract('אני מתקשר לסבתא כל יום', today);
    expect(r.where((x) => !x.isTask && x.date == null), isEmpty);
  });
}
