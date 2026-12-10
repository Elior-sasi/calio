import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/repositories.dart';
import '../../domain/models.dart';

/// מפתח רשימת התיוג של אירוע: באירוע חוזר - לכל מופע בנפרד.
String checklistKey(CalEvent e) => e.seriesId != null
    ? 'evcheck:${CalioRepository.metaKey(e)}@${e.occurrenceDate.iso}'
    : 'evcheck:${CalioRepository.metaKey(e)}';

/// הפריטים: [(טקסט, סומן)].
List<(String, bool)> readChecklist(CalioRepository repo, CalEvent e) {
  final v = repo.setting(checklistKey(e));
  if (v == null || v.isEmpty) return [];
  try {
    return [
      for (final x in jsonDecode(v) as List)
        ((x as Map)['t'] as String, x['d'] == true),
    ];
  } catch (_) {
    return [];
  }
}

void writeChecklist(
  CalioRepository repo,
  CalEvent e,
  List<(String, bool)> items,
) {
  if (items.isEmpty) {
    repo.removeSetting(checklistKey(e));
  } else {
    repo.setSetting(
      checklistKey(e),
      jsonEncode([
        for (final (t, d) in items) {'t': t, 'd': d},
      ]),
    );
  }
  repo.notifyListeners();
}

/// רשימת תיוג בתוך אירוע ("מה להביא"). נשמרת ב-Calio בלבד (גם לאירוע של
/// Google או של האייפון - שם אין לה מקום).
class ChecklistSection extends StatefulWidget {
  final CalioRepository repo;
  final CalEvent event;

  /// בלי פריטים: רק כפתור "רשימת תיוג" (בחלון האירוע), או השדה פתוח (בעורך).
  final bool startOpen;
  const ChecklistSection({
    super.key,
    required this.repo,
    required this.event,
    this.startOpen = false,
  });

  @override
  State<ChecklistSection> createState() => _ChecklistSectionState();
}

class _ChecklistSectionState extends State<ChecklistSection> {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  late List<(String, bool)> _items = readChecklist(widget.repo, widget.event);
  late bool _open = widget.startOpen || _items.isNotEmpty;

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save(List<(String, bool)> items) {
    setState(() => _items = items);
    writeChecklist(widget.repo, widget.event, items);
  }

  void _add() {
    final t = _ctl.text.trim();
    if (t.isEmpty) return;
    _ctl.clear();
    _save([..._items, (t, false)]);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!_open) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('checklist-open'),
          onPressed: () {
            setState(() => _open = true);
            _focus.requestFocus();
          },
          icon: const Icon(LucideIcons.listChecks),
          label: const Text('רשימת תיוג'),
        ),
      );
    }
    final done = _items.where((x) => x.$2).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Row(
            children: [
              const Icon(LucideIcons.listChecks, size: 20),
              const SizedBox(width: 8),
              Text(
                _items.isEmpty
                    ? 'רשימת תיוג'
                    : 'רשימת תיוג · $done מתוך ${_items.length}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        for (var i = 0; i < _items.length; i++)
          Semantics(
            customSemanticsActions: {
              CustomSemanticsAction(label: 'מחיקה: ${_items[i].$1}'): () =>
                  _save([..._items]..removeAt(i)),
            },
            child: Dismissible(
              key: ValueKey('check-$i-${_items[i].$1}'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => _save([..._items]..removeAt(i)),
              background: Container(
                color: scheme.errorContainer,
                alignment: AlignmentDirectional.centerEnd,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: const Icon(Icons.delete_outline),
              ),
              child: CheckboxListTile(
                key: ValueKey('check-item-$i'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                checkboxShape: const CircleBorder(),
                value: _items[i].$2,
                onChanged: (v) {
                  final l = [..._items];
                  l[i] = (l[i].$1, v ?? false);
                  _save(l);
                },
                title: Text(
                  _items[i].$1,
                  style: _items[i].$2
                      ? TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: scheme.onSurfaceVariant,
                        )
                      : null,
                ),
              ),
            ),
          ),
        TextField(
          key: const ValueKey('checklist-field'),
          controller: _ctl,
          focusNode: _focus,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            hintText: 'הוספת פריט',
            prefixIcon: const Icon(Icons.add),
            suffixIcon: IconButton(
              tooltip: 'הוספה',
              onPressed: _add,
              icon: const Icon(Icons.check),
            ),
            border: InputBorder.none,
          ),
        ),
      ],
    );
  }
}
