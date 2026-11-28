import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../app/settings.dart';
import '../../domain/models.dart';
import '../../widgets/brand.dart';
import '../calendar/calendars_page.dart';
import 'home_shell.dart';

/// תפריט צד מימין: ניווט ראשי (תמיד זמין, גם כשהסרגל מוסתר), תצוגות ויומנים.
class SideMenu extends StatelessWidget {
  final int currentTab;
  final ValueChanged<int> onSelectTab;
  const SideMenu(
      {super.key, required this.currentTab, required this.onSelectTab});

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Drawer(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([services.calendar, services.repo]),
          builder: (context, _) {
            final calendars = services.repo.calendars();
            return ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(children: const [
                    CalioLogo(size: 36),
                    SizedBox(width: 10),
                    CalioWordmark(fontSize: 24)
                  ]),
                ),
                _SectionTitle('ניווט'),
                for (var i = 0; i < tabDestinations.length; i++)
                  _MenuTile(
                    icon: Icon(tabDestinations[i].icon),
                    label: tabDestinations[i].label,
                    selected: i == currentTab,
                    onTap: () {
                      Navigator.of(context).pop();
                      onSelectTab(i);
                    },
                  ),
                const Divider(),
                _SectionTitle('תצוגה'),
                for (final v in CalendarViewKind.values)
                  _MenuTile(
                    icon: Icon(_viewIcon(v)),
                    label: v.label,
                    selected: currentTab == 0 && services.calendar.view == v,
                    onTap: () {
                      Navigator.of(context).pop();
                      services.calendar.setView(v);
                      services.settings.update((s) => s.lastView = v);
                      onSelectTab(0);
                    },
                  ),
                const Divider(),
                _SectionTitle('יומנים'),
                for (final c in calendars)
                  CheckboxListTile(
                    value: c.visible,
                    onChanged: (v) => services.repo
                        .saveCalendar(c.copyWith(visible: v ?? true)),
                    title: Text(c.displayName),
                    subtitle: Text(
                        '${c.accountId?.isNotEmpty == true ? c.accountId : _providerLabel(c.provider)} · ${colorName(c.color)}'),
                    secondary:
                        Icon(LucideIcons.calendar, color: Color(c.color)),
                    controlAffinity: ListTileControlAffinity.trailing,
                  ),
                ListTile(
                  leading: Icon(LucideIcons.slidersHorizontal,
                      color: scheme.onSurfaceVariant),
                  title: const Text('ניהול יומנים'),
                  onTap: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const CalendarsPage()));
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _providerLabel(String p) => switch (p) {
        'local' => 'מקומי',
        'hebcal' => 'מחושב',
        'google' => 'Google',
        'eventkit' => 'Apple',
        'device' => 'יומן המכשיר',
        _ => p,
      };

  static IconData _viewIcon(CalendarViewKind v) => switch (v) {
        CalendarViewKind.agenda => LucideIcons.list,
        CalendarViewKind.day => LucideIcons.calendar1,
        CalendarViewKind.threeDays => LucideIcons.columns3,
        CalendarViewKind.week => LucideIcons.calendarRange,
        CalendarViewKind.twoWeeks => LucideIcons.calendarRange,
        CalendarViewKind.month => LucideIcons.calendarDays,
        CalendarViewKind.year => LucideIcons.grid3x3,
      };
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Semantics(
          header: true,
          child: Text(text,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ),
      );
}

class _MenuTile extends StatelessWidget {
  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _MenuTile(
      {required this.icon,
      required this.label,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Semantics(
        selected: selected,
        child: ListTile(
          leading: icon,
          title:
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          selected: selected,
          selectedColor: scheme.primary,
          selectedTileColor: scheme.primary.withValues(alpha: 0.14),
          shape: const StadiumBorder(),
          // מקום שמור לסימון - אין קפיצה של הטקסט בבחירה
          trailing: SizedBox(
            width: 24,
            child: selected
                ? Icon(LucideIcons.check,
                    color: scheme.primary, semanticLabel: 'נבחר')
                : null,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
