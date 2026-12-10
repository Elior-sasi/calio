import 'package:flutter/foundation.dart';

import '../app/services.dart';
import '../data/repositories.dart';
import 'location.dart';

/// "הגיע הזמן לצאת" לפי המפה: בחזרה לאפליקציה, זמן הנסיעה של אירועי היום
/// ומחר מתעדכן מהמיקום הנוכחי (Apple Maps), וההתראה זזה בהתאם.
class TravelRefresh {
  static DateTime? _last;

  static Future<void> run(AppServices s) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    if (!s.settings.transitEnabled) return;
    final now = DateTime.now();
    // לא יותר מפעם ב-10 דקות
    if (_last != null && now.difference(_last!).inMinutes < 10) return;
    _last = now;
    final t = s.calendar.today;
    for (final e in s.repo.eventsInRange(t, t.addDays(2))) {
      if (e.allDay || e.seriesId != null) continue;
      final mode = s.repo.setting('autotravel:${CalioRepository.metaKey(e)}');
      if (mode == null || mode.isEmpty) continue;
      final start = e.startUtc!.toLocal();
      if (!start.isAfter(now)) continue;
      final loc = e.location?.trim() ?? '';
      if (loc.isEmpty) continue;
      final m = await LocationService.eta(
        address: loc,
        arrival: start,
        mode: mode,
      );
      if (m != null && m != e.travelMinutes) {
        s.repo.saveEvent(e.copyWith(travelMinutes: m));
      }
    }
  }
}
