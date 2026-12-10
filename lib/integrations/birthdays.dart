/// ימי הולדת מאנשי הקשר - לועזי, ואם ידועה שנת הלידה גם יום הולדת עברי.
/// לבחירה בלבד (כבוי כברירת מחדל). יומן "ימי הולדת" לקריאה בלבד.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/models.dart';
import '../domain/recurrence.dart';

class ContactBirthday {
  final String id;
  final String name;
  final int? year;
  final int month;
  final int day;
  const ContactBirthday(this.id, this.name, this.year, this.month, this.day);
}

class BirthdayService extends ChangeNotifier {
  static const provider = 'birthdays';
  static const calendarId = 'birthdays:contacts';
  static const _channel = MethodChannel('calio/contacts');

  final CalioRepository repo;
  final CivilDate Function() today;
  BirthdayService(this.repo, {required this.today});

  bool get enabled => repo.setting('birthdays.enabled') == '1';
  bool get hebrew => repo.setting('birthdays.hebrew') != '0';

  /// תזכורת לימי הולדת: דקות לפני 9:00 של היום (כמו אירוע יום שלם), או -1 בלי.
  int get reminder =>
      int.tryParse(repo.setting('birthdays.reminder') ?? '') ?? 0;

  Future<void> setReminder(int v) async {
    repo.setSetting('birthdays.reminder', '$v');
    if (enabled) await sync();
    notifyListeners();
  }

  String? lastError;

  Future<bool> setEnabled(bool v) async {
    repo.setSetting('birthdays.enabled', v ? '1' : '0');
    if (!v) {
      repo.removeProviderData(provider);
      notifyListeners();
      return true;
    }
    final ok = await sync();
    if (!ok) repo.setSetting('birthdays.enabled', '0');
    notifyListeners();
    return ok;
  }

  Future<void> setHebrew(bool v) async {
    repo.setSetting('birthdays.hebrew', v ? '1' : '0');
    if (enabled) await sync();
    notifyListeners();
  }

  Future<bool> sync() async {
    try {
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'birthdays',
      );
      if (raw == null) {
        lastError = 'אין הרשאה לאנשי הקשר';
        return false;
      }
      final list = [
        for (final m in raw)
          ContactBirthday(
            '${m['id']}',
            '${m['name'] ?? ''}'.trim(),
            m['year'] as int?,
            m['month'] as int,
            m['day'] as int,
          ),
      ].where((b) => b.name.isNotEmpty).toList();
      final t = today();
      final from = CivilDate(t.year - 1, 1, 1),
          to = CivilDate(t.year + 2, 1, 1);
      final prev = repo.calendar(calendarId);
      repo.replaceProviderWindow(
        provider,
        [
          CalendarInfo(
            id: calendarId,
            provider: provider,
            displayName: 'ימי הולדת',
            color: prev?.color ?? 0xFFF48FB1,
            visible: prev?.visible ?? true,
            writable: false,
            sortOrder: prev?.sortOrder ?? 90,
          ),
        ],
        generate(
          list,
          from,
          to,
          hebrew: hebrew,
          reminders: reminder < 0 ? const [] : [reminder],
        ),
        from,
        to,
      );
      lastError = null;
      return true;
    } on MissingPluginException {
      lastError = 'לא זמין בפלטפורמה הזו';
      return false;
    } on PlatformException catch (e) {
      lastError = e.message;
      return false;
    }
  }

  /// אירועי יום שלם לכל יום הולדת בחלון [from, to). נבדק בבדיקות.
  static List<CalEvent> generate(
    List<ContactBirthday> list,
    CivilDate from,
    CivilDate to, {
    bool hebrew = true,
    List<int> reminders = const [0],
  }) {
    final out = <CalEvent>[];
    final now = DateTime.now().toUtc();
    CalEvent ev(String id, String title, CivilDate d, String? note) => CalEvent(
          id: id,
          calendarId: calendarId,
          title: title,
          description: note,
          allDay: true,
          startDate: d,
          endDateExclusive: d.addDays(1),
          timezone: 'Asia/Jerusalem',
          updatedAt: now,
          reminders: reminders,
        );
    for (final b in list) {
      for (var y = from.year; y < to.year; y++) {
        // 29 בפברואר בשנה לא מעוברת -> 28
        final last = DateTime.utc(y, b.month + 1, 0).day;
        final d = CivilDate(y, b.month, b.day > last ? last : b.day);
        if (d.isBefore(from) || !d.isBefore(to)) continue;
        final age = b.year == null ? null : y - b.year!;
        out.add(
          ev(
            '$provider:${b.id}:$y',
            '🎂 ${b.name}${age != null && age > 0 ? ' ($age)' : ''}',
            d,
            'יום הולדת${b.year == null ? '' : ' - נולד/ה ב-${b.day}.${b.month}.${b.year}'}',
          ),
        );
      }
      if (hebrew && b.year != null) {
        final birth = HebrewDate.fromCivil(CivilDate(b.year!, b.month, b.day));
        final hy0 = HebrewDate.fromCivil(from).year;
        final hy1 = HebrewDate.fromCivil(to).year;
        for (var hy = hy0; hy <= hy1; hy++) {
          final h = hebrewAnniversary(birth, hy);
          final d = h.toCivil();
          if (d.isBefore(from) || !d.isBefore(to)) continue;
          final age = hy - birth.year;
          if (age <= 0) continue;
          out.add(
            ev(
              '$provider:${b.id}:h$hy',
              '🎂 ${b.name} - יום הולדת עברי ($age)',
              d,
              'יום הולדת עברי: ${birth.format(withYear: false)}',
            ),
          );
        }
      }
    }
    return out;
  }
}
