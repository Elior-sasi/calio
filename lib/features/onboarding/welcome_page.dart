import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../domain/holidays.dart';
import '../../integrations/device_calendar.dart';
import '../../widgets/brand.dart';

/// מסך פתיחה בהפעלה ראשונה (סעיף 5.1): לוגו, הסבר קצר על סנכרון ופרטיות,
/// חיבור יומנים או המשך בלי חשבון. מוצג פעם אחת בלבד.
class WelcomePage extends StatefulWidget {
  final VoidCallback onDone;
  const WelcomePage({super.key, required this.onDone});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  bool _busy = false;
  // לוח עברי וזמני שבת - לבחירה, כבויים עד שהמשתמש מפעיל
  bool _hebrew = false;
  bool _shabbat = false;

  Future<void> _connectDevice() async {
    final services = CalioScope.of(context);
    setState(() => _busy = true);
    final ok = await services.device.connect();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            services.device.lastError ??
                'לא התקבלה הרשאה. אפשר לחבר מאוחר יותר בהגדרות.',
          ),
        ),
      );
    }
    _finish();
  }

  void _finish() {
    final s = CalioScope.of(context);
    s.settings.update((x) {
      x.showHebrewDate = _hebrew;
      x.showShabbatTimes = _shabbat;
      x.candleReminder = _shabbat ? x.candleReminder : 0;
      x.muteOnShabbat = _shabbat && x.muteOnShabbat;
      if (!_hebrew) x.holidayCategories = <HolidayCategory>{};
    });
    s.repo.setSetting('onboarded', '1');
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final supported = DeviceCalendarService.supportedPlatform;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: [
            const Center(child: CalioLogo(size: 96)),
            const SizedBox(height: 16),
            const Center(child: CalioWordmark(fontSize: 36)),
            const SizedBox(height: 8),
            Semantics(
              header: true,
              child: Text(
                'יומן עברי, ברור לכל עין',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 24),
            _Point(
              icon: LucideIcons.calendarSync,
              text: ios
                  ? 'אפשר לחבר את יומני האייפון - iCloud, Google וכל חשבון אחר שכבר מחובר ליומן.'
                  : 'אפשר לחבר את יומני המכשיר - סמסונג, Google וכל חשבון אחר שמחובר ליומן.',
            ),
            const _Point(
              icon: LucideIcons.lock,
              text: 'הכול נשמר במכשיר. אין שרת, אין מעקב, ואין צורך בסיסמה.',
            ),
            const SizedBox(height: 8),
            Text(
              'מה להציג ביומן? (אפשר לשנות בכל עת בתפריט הצד)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            SwitchListTile(
              key: const ValueKey('welcome-hebrew'),
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(LucideIcons.star),
              title: const Text('לוח עברי'),
              subtitle: const Text('תאריך עברי, חגים ופרשת השבוע'),
              value: _hebrew,
              onChanged: (v) => setState(() => _hebrew = v),
            ),
            SwitchListTile(
              key: const ValueKey('welcome-shabbat'),
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(LucideIcons.flame),
              title: const Text('זמני שבת וחג'),
              subtitle: const Text('הדלקת נרות והבדלה לפי היישוב'),
              value: _shabbat,
              onChanged: (v) => setState(() => _shabbat = v),
            ),
            const SizedBox(height: 28),
            if (supported)
              FilledButton.icon(
                key: const ValueKey('welcome-connect-device'),
                onPressed: _busy ? null : _connectDevice,
                icon: const Icon(LucideIcons.calendarSync),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    ios ? 'חיבור יומני האייפון' : 'חיבור יומני המכשיר',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const ValueKey('welcome-skip'),
              onPressed: _busy ? null : _finish,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('המשך ללא חיבור'),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'אפשר לחבר, לנתק ולבחור יומנים בכל עת בהגדרות.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Point({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
            ),
          ],
        ),
      );
}
