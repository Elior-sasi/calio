import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// שמירה / מחיקה באירוע חוזר - חלון אחד לכל היומנים (כמו ב-Google וסמסונג):
/// 'one' רק האירוע הזה, 'next' האירוע הזה והבאים, 'all' כל האירועים;
/// null = ביטול.
Future<String?> askRecurringScope(
  BuildContext context, {
  required bool save,
  String? subtitle,
}) {
  Widget option(BuildContext c, String value, IconData icon, String label) =>
      ListTile(
        key: ValueKey('scope-$value'),
        leading: Icon(icon, color: Theme.of(c).colorScheme.primary),
        title: Text(label),
        minTileHeight: 48,
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        onTap: () => Navigator.pop(c, value),
      );
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      contentPadding: const EdgeInsets.only(top: 12, bottom: 4),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(save ? 'שמירה באירוע חוזר' : 'מחיקת אירוע חוזר'),
          if (subtitle != null)
            Text(
              subtitle,
              style: Theme.of(c)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: Theme.of(c).colorScheme.onSurfaceVariant),
            ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          option(c, 'one', LucideIcons.calendar, 'רק האירוע הזה'),
          option(c, 'next', LucideIcons.chevronsLeft, 'האירוע הזה והבאים'),
          option(c, 'all', LucideIcons.repeat, 'כל האירועים'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('ביטול'),
        ),
      ],
    ),
  );
}
