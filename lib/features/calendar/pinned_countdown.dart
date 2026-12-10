import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../data/repositories.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import 'day_items.dart' show countdownText;
import 'event_preview.dart' show openEvent;

/// אירוע מוצמד לראש הלוח (ספירה לאחור) - לכל יומן, נשמר ב-Calio.
String pinKey(CalEvent e) => 'pin:${CalioRepository.metaKey(e)}';
bool isPinned(CalioRepository repo, CalEvent e) =>
    e.countdown || repo.setting(pinKey(e)) == '1';

void setPinned(CalioRepository repo, CalEvent e, bool v) {
  if (v) {
    repo.setSetting(pinKey(e), '1');
  } else {
    repo.removeSetting(pinKey(e));
  }
  repo.notifyListeners();
}

/// האירוע המוצמד הקרוב (היום והלאה, עד חצי שנה).
(CalEvent, CivilDate)? nextPinned(AppServices s) {
  final t = s.calendar.today;
  final pinnedKeys = s.repo.settingKeys('pin:').toSet();
  for (final e in s.repo.eventsInRange(t, t.addDays(180))) {
    if (!e.countdown && !pinnedKeys.contains(pinKey(e))) continue;
    if (!(s.repo.calendar(e.calendarId)?.visible ?? true)) continue;
    final d =
        e.allDay ? e.startDate! : CivilDate.fromDateTime(e.startUtc!.toLocal());
    if (d.isBefore(t)) continue;
    return (e, d);
  }
  return null;
}

/// פס "עוד 12 ימים" מתחת לכותרת החודש. הקשה - פותחת את האירוע.
class PinnedCountdownBanner extends StatelessWidget {
  const PinnedCountdownBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final s = CalioScope.of(context);
    // מתעדכן כשמצמידים / משנים אירוע
    return ListenableBuilder(
      listenable: s.repo,
      builder: (context, _) => _build(context, s),
    );
  }

  Widget _build(BuildContext context, AppServices s) {
    final p = nextPinned(s);
    if (p == null) return const SizedBox.shrink();
    final (e, d) = p;
    final scheme = Theme.of(context).colorScheme;
    final left = countdownText(d, s.calendar.today);
    final title = e.sticker == null ? e.title : '${e.sticker} ${e.title}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
      child: Semantics(
        button: true,
        label: 'מוצמד: $title, $left',
        excludeSemantics: true,
        child: Material(
          color: scheme.primaryContainer.withValues(alpha: 0.45),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.primary.withValues(alpha: 0.6)),
          ),
          child: InkWell(
            key: const ValueKey('pinned-banner'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => openEvent(context, e),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.push_pin_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      left,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
