import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../domain/hebrew_date.dart';

/// בחירת כמה תאריכים בלוח (למשל העתקת משמרת לכמה ימים).
Future<Set<CivilDate>?> pickMultipleDates(
  BuildContext context,
  CivilDate around,
) {
  return showDialog<Set<CivilDate>>(
    context: context,
    builder: (_) => _MultiDateDialog(around: around),
  );
}

class _MultiDateDialog extends StatefulWidget {
  final CivilDate around;
  const _MultiDateDialog({required this.around});

  @override
  State<_MultiDateDialog> createState() => _MultiDateDialogState();
}

class _MultiDateDialogState extends State<_MultiDateDialog> {
  late int _year = widget.around.year;
  late int _month = widget.around.month;
  final Set<CivilDate> _chosen = {};

  void _shift(int d) => setState(() {
        final m0 = _month - 1 + d;
        _year += (m0 / 12).floor();
        _month = m0 % 12 + 1;
      });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = CivilDate(_year, _month, 1);
    final start = first.addDays(-first.weekday);
    final days = DateTime.utc(_year, _month + 1, 0).day;
    final rows = ((first.weekday + days) / 7).ceil();
    return AlertDialog(
      title: const Text('העתקה לימים'),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'החודש הקודם',
                  icon: const Icon(LucideIcons.chevronRight),
                  onPressed: () => _shift(-1),
                ),
                Expanded(
                  child: Text(
                    monthYearHe(_year, _month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'החודש הבא',
                  icon: const Icon(LucideIcons.chevronLeft),
                  onPressed: () => _shift(1),
                ),
              ],
            ),
            Row(
              children: [
                for (final l in weekdayLettersHe)
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        l,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ),
              ],
            ),
            for (var w = 0; w < rows; w++)
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(child: _cell(start.addDays(w * 7 + i), scheme)),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              _chosen.isEmpty
                  ? 'לא נבחרו ימים'
                  : 'נבחרו ${_chosen.length} ימים',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ביטול'),
        ),
        FilledButton(
          onPressed:
              _chosen.isEmpty ? null : () => Navigator.pop(context, _chosen),
          child: Text('העתקה (${_chosen.length})'),
        ),
      ],
    );
  }

  Widget _cell(CivilDate d, ColorScheme scheme) {
    if (d.month != _month) return const SizedBox(height: 44);
    final on = _chosen.contains(d);
    return Semantics(
      button: true,
      selected: on,
      label: dayLongHe(d),
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => setState(() => on ? _chosen.remove(d) : _chosen.add(d)),
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? scheme.primary : null,
            border: d == widget.around
                ? Border.all(color: scheme.primary, width: 1.5)
                : null,
          ),
          child: Text(
            '${d.day}',
            style: TextStyle(
              color: on ? scheme.onPrimary : scheme.onSurface,
              fontWeight: on ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
