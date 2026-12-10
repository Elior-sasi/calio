import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/services.dart';
import '../../domain/color_rules.dart';
import '../../domain/models.dart';

/// בחירת צבע מהפלטה (עם שם צבע לקורא המסך).
Future<int?> pickPaletteColor(BuildContext context, {int? current}) =>
    showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final p in eventPalette)
                Semantics(
                  label: p.name,
                  selected: p.value == current,
                  button: true,
                  excludeSemantics: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(c, p.value),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Color(p.value),
                        shape: BoxShape.circle,
                        border: p.value == current
                            ? Border.all(
                                color: Theme.of(c).colorScheme.onSurface,
                                width: 3,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

/// יצירה / עריכה של קטגוריה.
Future<EventCategory?> editCategory(
  BuildContext context, {
  EventCategory? existing,
}) async {
  final name = TextEditingController(text: existing?.name ?? '');
  var color = existing?.color ?? eventPalette.first.value;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        // טקסט גדול / מקלדת: התוכן נגלל ולא נחתך
        scrollable: true,
        title: Text(existing == null ? 'קטגוריה חדשה' : 'עריכת קטגוריה'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'שם'),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: Color(color), radius: 10),
              title: Text('צבע: ${colorName(color)}'),
              onTap: () async {
                final v = await pickPaletteColor(c, current: color);
                if (v != null) set(() => color = v);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('שמירה'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return null;
  final cat = EventCategory(
    id: existing?.id ?? newId(),
    name: name.text.trim(),
    color: color,
  );
  if (context.mounted) CalioScope.of(context).repo.saveCategory(cat);
  return cat;
}

/// בחירת קטגוריות לאירוע (כמה במקביל).
Future<List<String>?> pickCategories(
  BuildContext context,
  List<String> selected,
) {
  final chosen = {...selected};
  return showModalBottomSheet<List<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final cats = CalioScope.of(c).repo.categories();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            // טקסט גדול / הרבה קטגוריות: נגלל ולא נחתך
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('קטגוריות', style: Theme.of(c).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  const Text('אפשר לבחור כמה'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in cats)
                        FilterChip(
                          avatar: CircleAvatar(
                            backgroundColor: Color(k.color),
                            radius: 7,
                          ),
                          label: Text(k.name),
                          selected: chosen.contains(k.id),
                          onSelected: (v) => set(
                            () => v ? chosen.add(k.id) : chosen.remove(k.id),
                          ),
                        ),
                      ActionChip(
                        avatar: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('קטגוריה חדשה'),
                        onPressed: () async {
                          final k = await editCategory(c);
                          if (k != null) set(() => chosen.add(k.id));
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, [
                      for (final k in cats)
                        if (chosen.contains(k.id)) k.id,
                    ]),
                    child: const Text('סיום'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// ניהול קטגוריות (הגדרות).
class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = CalioScope.of(context).repo;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final cats = repo.categories();
        return Scaffold(
          appBar: AppBar(title: const Text('קטגוריות')),
          floatingActionButton: FloatingActionButton.extended(
            // צורת גלולה - בעיגול הטקסט יוצא מהכפתור
            shape: const StadiumBorder(),
            onPressed: () => editCategory(context),
            icon: const Icon(LucideIcons.plus),
            label: const Text('קטגוריה חדשה'),
          ),
          body: cats.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'אין עדיין קטגוריות. קטגוריה עוזרת לקבץ אירועים (למשל עבודה, משפחה, בריאות), ואפשר לשייך אירוע לכמה קטגוריות.',
                  ),
                )
              : ListView(
                  children: [
                    for (final k in cats)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Color(k.color),
                          radius: 10,
                        ),
                        title: Text(k.name),
                        subtitle: Text(colorName(k.color)),
                        onTap: () => editCategory(context, existing: k),
                        trailing: IconButton(
                          tooltip: 'מחיקת ${k.name}',
                          icon: const Icon(LucideIcons.trash2),
                          onPressed: () => repo.deleteCategory(k.id),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

/// צביעה לפי תנאים (הגדרות).
class ColorRulesPage extends StatefulWidget {
  const ColorRulesPage({super.key});

  @override
  State<ColorRulesPage> createState() => _ColorRulesPageState();
}

class _ColorRulesPageState extends State<ColorRulesPage> {
  Future<void> _edit({int? index}) async {
    final settings = CalioScope.of(context).settings;
    final old = index == null ? null : settings.colorRules[index];
    var field = old?.field ?? ColorRuleField.title;
    var color = old?.color ?? eventPalette.first.value;
    final text = TextEditingController(text: old?.text ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(old == null ? 'כלל צביעה חדש' : 'עריכת כלל'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<ColorRuleField>(
                  initialValue: field,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'אם'),
                  items: [
                    for (final f in ColorRuleField.values)
                      DropdownMenuItem(value: f, child: Text(f.label)),
                  ],
                  onChanged: (v) => set(() => field = v ?? field),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: text,
                  decoration: const InputDecoration(
                    labelText: 'מכיל/ה את הטקסט',
                    hintText: 'למשל: רופא',
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: Color(color),
                    radius: 10,
                  ),
                  title: Text('לצבוע ב: ${colorName(color)}'),
                  onTap: () async {
                    final v = await pickPaletteColor(c, current: color);
                    if (v != null) set(() => color = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ביטול'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('שמירה'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || text.text.trim().isEmpty) return;
    final rule = ColorRule(field, text.text.trim(), color);
    setState(() {
      final list = [...settings.colorRules];
      index == null ? list.add(rule) : list[index] = rule;
      settings.update((s) => s.colorRules = list);
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = CalioScope.of(context).settings;
    final rules = settings.colorRules;
    return Scaffold(
      appBar: AppBar(title: const Text('צביעה לפי תנאים')),
      floatingActionButton: FloatingActionButton.extended(
        shape: const StadiumBorder(),
        onPressed: () => _edit(),
        icon: const Icon(LucideIcons.plus),
        label: const Text('כלל חדש'),
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'אירוע שמתאים לכלל נצבע אוטומטית. צבע שנבחר ידנית באירוע גובר. אם כמה כללים מתאימים - הראשון קובע.',
            ),
          ),
          for (var i = 0; i < rules.length; i++)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(rules[i].color),
                radius: 10,
              ),
              title: Text(rules[i].describe),
              subtitle: Text('צבע: ${colorName(rules[i].color)}'),
              onTap: () => _edit(index: i),
              trailing: IconButton(
                tooltip: 'מחיקת הכלל',
                icon: const Icon(LucideIcons.trash2),
                onPressed: () => setState(
                  () => settings.update(
                    (s) => s.colorRules = [...rules]..removeAt(i),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// תבניות שמורות (הגדרות): רשימה ומחיקה. יצירה - מעורך האירוע.
class TemplatesPage extends StatelessWidget {
  const TemplatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = CalioScope.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final list = settings.templates;
        return Scaffold(
          appBar: AppBar(title: const Text('תבניות שמורות')),
          body: list.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'אין עדיין תבניות. בעורך האירוע, תחת "עוד אפשרויות", יש "שמירה כתבנית". התבניות מופיעות אחר כך מתחת לכותרת של אירוע חדש.',
                  ),
                )
              : ListView(
                  children: [
                    for (final t in list)
                      ListTile(
                        leading: Text(
                          t.sticker ?? '⭐',
                          style: const TextStyle(fontSize: 22),
                        ),
                        title: Text(t.name),
                        subtitle: Text(
                          [
                            t.title,
                            t.timeLabel,
                            if (t.location != null) t.location!,
                          ].join(' · '),
                        ),
                        trailing: IconButton(
                          tooltip: 'מחיקת ${t.name}',
                          icon: const Icon(LucideIcons.trash2),
                          onPressed: () => settings.update(
                            (x) => x.templates = x.templates
                                .where((o) => o.name != t.name)
                                .toList(),
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}
