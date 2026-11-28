import 'package:calio/data/database.dart';
import 'package:calio/data/repositories.dart';
import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/integrations/device_calendar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('calio/device_calendar');
  const today = CivilDate(2026, 11, 28);

  late CalioRepository repo;
  late DeviceCalendarService svc;
  late List<Map<String, Object?>> nativeEvents;
  late List<MethodCall> calls;
  var granted = true;

  setUp(() {
    repo = CalioRepository(CalioDatabase.inMemory());
    calls = [];
    granted = true;
    final start = DateTime(2026, 11, 29, 10).millisecondsSinceEpoch;
    nativeEvents = [
      {
        'id': 'EV1',
        'calendarId': 'CAL-ICLOUD',
        'title': 'רופא שיניים',
        'allDay': false,
        'start': start,
        'end': start + 3600000,
        'tz': 'Asia/Jerusalem',
      },
      {
        'id': 'EV2',
        'calendarId': 'CAL-GOOGLE',
        'title': 'יום הולדת',
        'allDay': true,
        // סגנון אנדרואיד: חצות UTC
        'start': DateTime.utc(2026, 12, 3).millisecondsSinceEpoch,
        'end': DateTime.utc(2026, 12, 4).millisecondsSinceEpoch,
      },
    ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'requestAccess':
          return granted;
        case 'status':
          return granted ? 'full' : 'denied';
        case 'calendars':
          return [
            {
              'id': 'CAL-ICLOUD',
              'title': 'בית',
              'color': 0xFF38C9A5,
              'writable': true,
              'source': 'iCloud'
            },
            {
              'id': 'CAL-GOOGLE',
              'title': 'Google',
              'color': 0xFF419CF5,
              'writable': true,
              'source': 'me@gmail.com'
            },
            {
              'id': 'CAL-HOL',
              'title': 'חגים',
              'color': 0xFFF2C14E,
              'writable': false,
              'source': 'Subscribed'
            },
          ];
        case 'events':
          return nativeEvents;
        case 'saveEvent':
          return 'EV-NEW';
        case 'deleteEvent':
          return true;
      }
      return null;
    });
    svc = DeviceCalendarService(repo, today: () => today);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('חיבור מסנכרן יומנים ואירועים, כולל לקריאה בלבד', () async {
    expect(await svc.connect(), isTrue);
    expect(svc.connected, isTrue);
    final cals = repo.calendars().where((c) => c.provider == 'device').toList();
    expect(cals.length, 3);
    expect(cals.firstWhere((c) => c.id == 'device:CAL-HOL').writable, isFalse);
    expect(cals.firstWhere((c) => c.id == 'device:CAL-GOOGLE').accountId,
        'me@gmail.com');
    final ev = repo.eventsInRange(
        const CivilDate(2026, 11, 29), const CivilDate(2026, 11, 30));
    expect(ev.single.title, 'רופא שיניים');
    final bd = repo.eventsInRange(
        const CivilDate(2026, 12, 3), const CivilDate(2026, 12, 4));
    expect(bd.single.allDay, isTrue);
    expect(bd.single.startDate, const CivilDate(2026, 12, 3));
    expect(
        repo.eventsInRange(
            const CivilDate(2026, 12, 4), const CivilDate(2026, 12, 5)),
        isEmpty);
  });

  test('סנכרון חוזר: אין כפילויות, אירוע שנמחק במקור נמחק מהמטמון', () async {
    await svc.connect();
    await svc.sync();
    expect(
        repo
            .eventsInRange(
                const CivilDate(2026, 11, 29), const CivilDate(2026, 11, 30))
            .length,
        1);
    nativeEvents.removeAt(0);
    await svc.sync();
    expect(
        repo.eventsInRange(
            const CivilDate(2026, 11, 29), const CivilDate(2026, 11, 30)),
        isEmpty);
  });

  test('סירוב להרשאה: לא מחובר, הודעה ברורה', () async {
    granted = false;
    expect(await svc.connect(), isFalse);
    expect(svc.connected, isFalse);
    expect(svc.lastError, isNotNull);
  });

  test('הסתרת יומן נשמרת בסנכרון הבא', () async {
    await svc.connect();
    final c = repo.calendar('device:CAL-ICLOUD')!;
    repo.saveCalendar(c.copyWith(visible: false));
    await svc.sync();
    expect(repo.calendar('device:CAL-ICLOUD')!.visible, isFalse);
  });

  test('ניתוק מסיר רק את העותק המקומי', () async {
    await svc.connect();
    calls.clear();
    svc.disconnect();
    expect(repo.calendars().where((c) => c.provider == 'device'), isEmpty);
    expect(calls.where((c) => c.method == 'deleteEvent'), isEmpty);
  });

  test('כתיבה ליומן המכשיר שולחת מופע ויומן נכונים', () async {
    await svc.connect();
    final e = repo
        .eventsInRange(
            const CivilDate(2026, 11, 29), const CivilDate(2026, 11, 30))
        .single;
    await svc.saveToDevice(e.copyWith(title: 'רופא שיניים - דחוי'));
    final save = calls.lastWhere((c) => c.method == 'saveEvent');
    final args = save.arguments as Map;
    expect(args['id'], 'EV1');
    expect(args['calendarId'], 'CAL-ICLOUD');
    expect(args['occurrenceStart'], isA<int>());
    expect(args['title'], 'רופא שיניים - דחוי');
  });
}
