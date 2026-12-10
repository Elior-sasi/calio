import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/event_extract.dart';
import '../../domain/models.dart';

/// צילום / טקסט -> אירועים ומשימות. בלי מפתח Groq הכל רץ במכשיר.
class ExtractPage extends StatefulWidget {
  final String? initialText;
  final Uint8List? initialImage;
  const ExtractPage({super.key, this.initialText, this.initialImage});

  @override
  State<ExtractPage> createState() => _ExtractPageState();
}

class _ExtractPageState extends State<ExtractPage> {
  static const _ocr = MethodChannel('calio/ocr');
  List<ExtractedItem> _items = [];
  final Set<int> _chosen = {};
  bool _busy = false;
  String? _message;
  String _calendarId = 'local-personal';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await CalioScope.of(context).ai.load();
      if (mounted) setState(() {});
    });
    if (widget.initialImage != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _fromBytes(widget.initialImage!),
      );
    } else if (widget.initialText != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _fromText(widget.initialText!),
      );
    }
  }

  void _show(List<ExtractedItem> items, {String? via}) => setState(() {
        _items = items;
        _chosen
          ..clear()
          ..addAll(List.generate(items.length, (i) => i));
        _message = items.isEmpty
            ? 'לא נמצאו אירועים. אפשר לנסות צילום חד יותר או להדביק את הטקסט.'
            : 'נמצאו ${items.length} פריטים${via == null ? '' : ' ($via)'}. אפשר לבטל סימון לפני השמירה.';
      });

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await job();
    } catch (e) {
      setState(() => _message = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fromImage(ImageSource src) async {
    final x = await ImagePicker().pickImage(
      source: src,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (x == null) return;
    await _fromBytes(await x.readAsBytes());
  }

  Future<void> _fromBytes(Uint8List bytes) async {
    final services = CalioScope.of(context);
    await _run(() async {
      final ai = services.ai;
      await ai.load();
      if (ai.configured) {
        _show(
          await ai.extract(image: bytes, today: services.calendar.today),
          via: 'Groq',
        );
        return;
      }
      final text = await _recognize(bytes);
      if (text == null) {
        throw Exception(
          'זיהוי טקסט בתמונה במכשיר זמין רק באייפון. להוספת זיהוי בענן - מפתח Groq בהגדרות.',
        );
      }
      _show(
        EventExtractor.extract(text, services.calendar.today),
        via: 'במכשיר',
      );
    });
  }

  Future<String?> _recognize(Uint8List bytes) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      return await _ocr.invokeMethod<String>('recognize', bytes);
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _fromText(String text) async {
    final services = CalioScope.of(context);
    await _run(() async {
      final local = EventExtractor.extract(text, services.calendar.today);
      final ai = services.ai;
      await ai.load();
      if (local.isEmpty && ai.configured) {
        _show(
          await ai.extract(text: text, today: services.calendar.today),
          via: 'Groq',
        );
      } else {
        _show(local, via: 'במכשיר');
      }
    });
  }

  Future<void> _pasteText() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final ctrl = TextEditingController(text: clip?.text ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('טקסט להמרה'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          minLines: 4,
          decoration: const InputDecoration(
            hintText: 'הודעת וואטסאפ, מייל, מודעה...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('ביטול'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('חיפוש אירועים'),
          ),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) await _fromText(text);
  }

  String _when(ExtractedItem i) {
    final parts = <String>[
      if (i.date != null) dayLongHe(i.date!) else 'בלי תאריך',
      if (i.hasTime)
        '${i.hour!.toString().padLeft(2, '0')}:${(i.minute ?? 0).toString().padLeft(2, '0')}'
            '${i.durationMinutes == null ? '' : ' (${i.durationMinutes! ~/ 60 > 0 ? '${i.durationMinutes! ~/ 60} ש׳ ' : ''}${i.durationMinutes! % 60 > 0 ? '${i.durationMinutes! % 60} ד׳' : ''})'}',
      if (i.location != null) i.location!,
    ];
    return parts.join(' · ');
  }

  void _save() {
    final services = CalioScope.of(context);
    final today = services.calendar.today;
    var events = 0, tasks = 0;
    for (final idx in _chosen.toList()..sort()) {
      final i = _items[idx];
      final note = 'נוצר מ: ${i.source}';
      if (i.isTask || (i.date == null && !i.hasTime)) {
        services.repo.saveTask(
          CalTask.create(i.title, due: i.date).copyWith(notes: note),
        );
        tasks++;
        continue;
      }
      final d = i.date ?? today;
      final CalEvent e;
      if (i.hasTime) {
        final start = DateTime(d.year, d.month, d.day, i.hour!, i.minute ?? 0);
        e = CalEvent.timed(
          calendarId: _calendarId,
          title: i.title,
          start: start,
          end: start.add(Duration(minutes: i.durationMinutes ?? 60)),
          location: i.location,
          description: note,
        );
      } else {
        e = CalEvent.allDayEvent(
          calendarId: _calendarId,
          title: i.title,
          start: d,
          location: i.location,
          description: note,
        );
      }
      services.repo.saveEvent(e);
      events++;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          [
            if (events > 0) 'נוספו $events אירועים',
            if (tasks > 0) 'נוספו $tasks משימות',
          ].join(' ו'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final cals =
        services.repo.calendars().where((c) => c.provider == 'local').toList();
    return Scaffold(
      appBar: AppBar(title: const Text('זיהוי אירועים מקובץ')),
      bottomNavigationBar: _chosen.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  key: const ValueKey('extract-save'),
                  onPressed: _save,
                  icon: const Icon(LucideIcons.check),
                  label: Text('שמירת ${_chosen.length} פריטים'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _fromImage(ImageSource.camera),
                icon: const Icon(LucideIcons.camera),
                label: const Text('צילום'),
              ),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _fromImage(ImageSource.gallery),
                icon: const Icon(LucideIcons.image),
                label: const Text('מהגלריה'),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('extract-text'),
                onPressed: _busy ? null : _pasteText,
                icon: const Icon(LucideIcons.clipboard),
                label: const Text('הדבקת טקסט'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            services.ai.configured
                ? 'צילומים מפוענחים ב-Groq (התמונה נשלחת אליהם). טקסט מפוענח קודם במכשיר.'
                : 'הכל מפוענח במכשיר. לזיהוי מדויק יותר של צילומים (למשל לוח משמרות) - מפתח Groq בהגדרות.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_busy)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Semantics(
                  label: 'מחפש אירועים',
                  child: const CircularProgressIndicator(),
                ),
              ),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Semantics(liveRegion: true, child: Text(_message!)),
            ),
          if (_items.isNotEmpty && cals.length > 1)
            DropdownButtonFormField<String>(
              initialValue: _calendarId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'יומן לאירועים'),
              items: [
                for (final c in cals)
                  DropdownMenuItem(value: c.id, child: Text(c.displayName)),
              ],
              onChanged: (v) => setState(() => _calendarId = v ?? _calendarId),
            ),
          for (var i = 0; i < _items.length; i++)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _chosen.contains(i),
              onChanged: (v) => setState(
                () => v == true ? _chosen.add(i) : _chosen.remove(i),
              ),
              secondary: Icon(
                _items[i].isTask
                    ? LucideIcons.listChecks
                    : LucideIcons.calendarPlus,
              ),
              title: Text(_items[i].title),
              subtitle: Text(
                '${_items[i].isTask ? 'משימה · ' : ''}${_when(_items[i])}',
              ),
            ),
        ],
      ),
    );
  }
}
