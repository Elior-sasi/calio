/// תבניות שמורות לאירועים ("משמרת בוקר", "חוג") - הוספה בלחיצה.
library;

class EventTemplate {
  final String name;
  final String title;
  final bool allDay;
  final int startMinutes; // משעת חצות
  final int durationMinutes;
  final String? calendarId;
  final int? color;
  final String? sticker;
  final String? location;
  final List<int> reminders;
  final List<String> categories;

  const EventTemplate({
    required this.name,
    required this.title,
    this.allDay = false,
    this.startMinutes = 9 * 60,
    this.durationMinutes = 60,
    this.calendarId,
    this.color,
    this.sticker,
    this.location,
    this.reminders = const [],
    this.categories = const [],
  });

  String get timeLabel {
    if (allDay) return 'כל היום';
    String hm(int m) =>
        '${(m ~/ 60 % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    return '${hm(startMinutes)}-${hm(startMinutes + durationMinutes)}';
  }

  Map<String, Object?> toJson() => {
        'n': name,
        't': title,
        'a': allDay,
        's': startMinutes,
        'd': durationMinutes,
        'c': calendarId,
        'col': color,
        'st': sticker,
        'l': location,
        'r': reminders,
        'cat': categories,
      };

  factory EventTemplate.fromJson(Map<String, dynamic> j) => EventTemplate(
        name: j['n'] as String? ?? '',
        title: j['t'] as String? ?? '',
        allDay: j['a'] == true,
        startMinutes: j['s'] as int? ?? 540,
        durationMinutes: j['d'] as int? ?? 60,
        calendarId: j['c'] as String?,
        color: j['col'] as int?,
        sticker: j['st'] as String?,
        location: j['l'] as String?,
        reminders: [...?(j['r'] as List?)?.whereType<int>()],
        categories: [...?(j['cat'] as List?)?.whereType<String>()],
      );
}
