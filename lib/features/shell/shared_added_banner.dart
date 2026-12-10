import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/models.dart';
import '../calendar/event_preview.dart';

/// "נוספו אירועים ביומנים משותפים": אירועים שאנשים אחרים הוסיפו ליומני Google
/// משותפים מאז הפעם הקודמת. מוצג בפתיחת Calio (אין שרת להתראה מיידית).
class SharedAddedBanner {
  static String? _shown;

  static String when(CalEvent e) {
    if (e.allDay && e.startDate != null) return dayShortHe(e.startDate!);
    final s = e.startUtc?.toLocal();
    if (s == null) return '';
    return '${dayShortHe(CivilDate.fromDateTime(s))} ${hhmm(s)}';
  }

  static void check(BuildContext context, AppServices s) {
    final pending = <(CalEvent, String)>[
      for (final m in s.google.fromOthers)
        if (s.repo.event(m['id']!) case final e?) (e, m['by'] ?? ''),
    ];
    final sig = pending.map((p) => p.$1.id).join('|');
    final m = ScaffoldMessenger.of(context);
    if (pending.isEmpty) {
      if (_shown != null) m.hideCurrentMaterialBanner();
      _shown = null;
      return;
    }
    if (sig == _shown) return;
    _shown = sig;
    final n = pending.length;
    m.hideCurrentMaterialBanner();
    m.showMaterialBanner(
      MaterialBanner(
        leading: const Icon(LucideIcons.calendarPlus),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              n == 1
                  ? 'נוסף אירוע ביומן משותף'
                  : 'נוספו $n אירועים ביומנים משותפים',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final (e, by) in pending.take(3))
              Text('• ${e.title} - ${when(e)}${by.isEmpty ? '' : ' ($by)'}'),
            if (n > 3) Text('ועוד ${n - 3}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              m.hideCurrentMaterialBanner();
              s.google.clearFromOthers();
            },
            child: const Text('הבנתי'),
          ),
          FilledButton(
            onPressed: () {
              m.hideCurrentMaterialBanner();
              s.google.clearFromOthers();
              if (n == 1) {
                openEvent(context, pending.first.$1);
              } else {
                _list(context, pending);
              }
            },
            child: const Text('הצגה'),
          ),
        ],
      ),
    );
  }

  static void _list(BuildContext context, List<(CalEvent, String)> items) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Semantics(
                  header: true,
                  child: Text(
                    'נוספו ביומנים משותפים',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ),
              for (final (e, by) in items)
                ListTile(
                  minVerticalPadding: 12,
                  title: Text(e.title),
                  subtitle: Text(
                    [when(e), if (by.isNotEmpty) 'הוסיף/ה: $by'].join(' · '),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    openEvent(context, e);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
