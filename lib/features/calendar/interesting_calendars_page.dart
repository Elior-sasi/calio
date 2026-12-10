import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

/// יומנים מעניינים (כמו ב-Fantastical): מינוי בהקשה ללוחות מוכנים.
/// המינוי נעשה ביומן של המערכת (באייפון: "להירשם ללוח?"), ומשם הוא מופיע
/// ב-Calio כמו כל יומן אחר - בלי שרת ובלי חשבון.
class InterestingCalendarsPage extends StatelessWidget {
  const InterestingCalendarsPage({super.key});

  /// חגים לפי מדינה - הלוחות הציבוריים של Google (ICS)
  static const _countries = [
    ('🇺🇸', 'ארה״ב', 'usa'),
    ('🇬🇧', 'בריטניה', 'uk'),
    ('🇫🇷', 'צרפת', 'french'),
    ('🇩🇪', 'גרמניה', 'german'),
    ('🇯🇵', 'יפן', 'japanese'),
    ('🇷🇺', 'רוסיה', 'russian'),
    ('🇺🇦', 'אוקראינה', 'ukrainian'),
    ('🇦🇷', 'ארגנטינה', 'ar.official'),
  ];

  static const _religions = [
    ('☪️', 'חגים מוסלמיים', 'islamic'),
    ('✝️', 'חגים נוצריים', 'christian'),
    ('☦️', 'חגים אורתודוקסיים', 'orthodox_christianity'),
  ];

  static String _google(String id) =>
      'https://calendar.google.com/calendar/ical/${Uri.encodeComponent('en.$id#holiday@group.v.calendar.google.com')}/public/basic.ics';

  /// באייפון: webcal:// פותח את חלון המינוי של המערכת.
  /// באנדרואיד: דף ההוספה של יומן Google.
  static Future<void> subscribe(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final https = url.replaceFirst(RegExp(r'^(webcal|http)://'), 'https://');
    final Uri target = defaultTargetPlatform == TargetPlatform.iOS
        ? Uri.parse(https.replaceFirst('https://', 'webcal://'))
        : Uri.parse(
            'https://calendar.google.com/calendar/r?cid=${Uri.encodeComponent(https.replaceFirst('https://', 'webcal://'))}',
          );
    final ok = await launchUrl(target, mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('לא הצלחתי לפתוח את המינוי')),
      );
    }
  }

  Future<void> _byLink(BuildContext context) async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('הוספה מקישור'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'קישור ללוח (ICS / webcal)',
            hintText: 'https://...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text.trim()),
            child: const Text('הוספה'),
          ),
        ],
      ),
    );
    if (url == null || url.isEmpty || !context.mounted) return;
    await subscribe(context, url);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget head(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Semantics(
            header: true,
            child: Text(
              t,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(color: scheme.primary),
            ),
          ),
        );
    Widget tile(String emoji, String name, String url) => ListTile(
          leading: ExcludeSemantics(
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
          title: Text(name),
          trailing: Text('הוספה', style: TextStyle(color: scheme.primary)),
          onTap: () => subscribe(context, url),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('יומנים מעניינים')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              defaultTargetPlatform == TargetPlatform.iOS
                  ? 'הלוח נוסף ליומני האייפון (יופיע חלון "להירשם?"), ומשם ל-Calio'
                  : 'הלוח נוסף ליומן Google שלך, ומשם ל-Calio',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          head('ספורט'),
          ListTile(
            leading: const ExcludeSemantics(
              child: Text('⚽', style: TextStyle(fontSize: 22)),
            ),
            title: const Text('משחקי הקבוצה שלך'),
            subtitle: const Text(
              'באתר FotMob: מחפשים את הקבוצה ← "Sync calendar" ← Apple',
            ),
            trailing: Icon(LucideIcons.externalLink, color: scheme.primary),
            onTap: () => launchUrl(
              Uri.parse('https://www.fotmob.com/'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          head('חגים בעולם'),
          for (final (e, n, id) in _countries) tile(e, 'חגים ב$n', _google(id)),
          head('חגים של דתות אחרות'),
          for (final (e, n, id) in _religions) tile(e, n, _google(id)),
          head('אחר'),
          ListTile(
            leading: const Icon(LucideIcons.link),
            title: const Text('הוספה מקישור (ICS)'),
            onTap: () => _byLink(context),
          ),
        ],
      ),
    );
  }
}
