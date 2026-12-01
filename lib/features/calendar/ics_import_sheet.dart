import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/format.dart';
import '../../app/services.dart';
import '../../domain/hebrew_date.dart';
import '../../domain/ics_import.dart';
import '../../domain/models.dart';
import '../../integrations/device_calendar.dart';
import '../../integrations/google_calendar.dart';
import 'extract_page.dart';

/// "פתח ב-Calio" לקובץ יומן (‎.ics): הזמנה מהמייל או קובץ מהקבצים.
class OpenFileHandler {
  static const _channel = MethodChannel('calio/open_file');
  static String? _last;
  static DateTime? _lastAt;

  /// פעולה מהירה (לחיצה ארוכה על הסמל / Siri): new_event, new_task, today, search
  static void Function(String action)? onAction;

  static void attach(BuildContext Function() context) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'action') {
        onAction?.call(call.arguments as String);
        // טופל - לא לבצע שוב בהפעלה הבאה
        unawaited(_channel
            .invokeMethod<String>('pendingAction')
            .catchError((Object _) => null));
      }
      if (call.method == 'openIcs') _open(context(), call.arguments as String);
      if (call.method == 'shared') _shared(context(), call.arguments);
      return null;
    });
    unawaited(_channel.invokeMethod<String>('pending').then((t) {
      if (t != null) _open(context(), t);
    }).catchError((Object _) => null));
    unawaited(_channel.invokeMethod<String>('pendingAction').then((a) {
      if (a != null) onAction?.call(a);
    }).catchError((Object _) => null));
    unawaited(_channel.invokeMethod<Object>('pendingShare').then((m) {
      if (m != null) _shared(context(), m);
    }).catchError((Object _) => null));
  }

  static Object? _lastShare;
  static int? _clipSeen;

  /// בפתיחת Calio: אם בלוח ההעתקה יש טקסט שנראה כמו אירוע (הודעה עם תאריך
  /// ושעה שהעתקת) - הצעה ליצור ממנו אירוע. כל העתקה מוצעת פעם אחת.
  static Future<void> checkClipboard(BuildContext context) async {
    int? n;
    try {
      n = await _channel.invokeMethod<int>('clipboardEvent');
    } catch (_) {
      return;
    }
    if (n == null || n == _clipSeen || !context.mounted) return;
    _clipSeen = n;
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentMaterialBanner();
    m.showMaterialBanner(MaterialBanner(
      leading: const Icon(Icons.content_paste),
      content: const Text('נראה שהעתקת אירוע'),
      actions: [
        TextButton(
          onPressed: m.hideCurrentMaterialBanner,
          child: const Text('לא עכשיו'),
        ),
        FilledButton(
          onPressed: () async {
            m.hideCurrentMaterialBanner();
            final t = await _channel.invokeMethod<String>('clipboardText');
            if (t == null || t.trim().isEmpty || !context.mounted) return;
            Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ExtractPage(initialText: t)));
          },
          child: const Text('יצירת אירוע'),
        ),
      ],
    ));
  }

  /// שיתוף מאפליקציה אחרת (וואטסאפ, מייל, תמונות) -> מסך "זיהוי אירועים מקובץ".
  static void _shared(BuildContext context, Object? args) {
    if (args is! Map) return;
    final text = args['text'] as String?;
    final image = args['image'];
    final key = text ?? (image is Uint8List ? image.length : null);
    final now = DateTime.now();
    if (key != null &&
        _lastShare == key &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(minutes: 1)) return;
    _lastShare = key;
    _lastAt = now;
    if (!context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ExtractPage(
          initialText: text, initialImage: image is Uint8List ? image : null),
    ));
  }

  static void _open(BuildContext context, String text) {
    // אותו קובץ יכול להגיע פעמיים (הפעלה קרה) - מתעלמים מכפילות
    final now = DateTime.now();
    if (_last == text &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(minutes: 1)) return;
    _last = text;
    _lastAt = now;
    if (!context.mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => IcsImportSheet(text: text),
    );
  }
}

class IcsImportSheet extends StatefulWidget {
  final String text;
  const IcsImportSheet({super.key, required this.text});

  @override
  State<IcsImportSheet> createState() => _IcsImportSheetState();
}

class _IcsImportSheetState extends State<IcsImportSheet> {
  String _calendarId = 'local-personal';
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final services = CalioScope.of(context);
    final events = IcsImport.parse(widget.text, calendarId: _calendarId);
    final cals = services.repo
        .calendars()
        .where((c) => c.writable && c.visible)
        .toList();
    if (!cals.any((c) => c.id == _calendarId) && cals.isNotEmpty) {
      _calendarId = cals.first.id;
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              events.isEmpty
                  ? 'לא נמצאו אירועים בקובץ'
                  : (events.length == 1
                      ? 'הוספת אירוע ליומן'
                      : 'הוספת ${events.length} אירועים ליומן'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            for (final e in events.take(5))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.calendarPlus),
                title: Text(e.title),
                subtitle: Text(e.allDay
                    ? dayLongHe(e.startDate!)
                    : '${dayLongHe(CivilDate.fromDateTime(e.startUtc!.toLocal()))} · ${hhmm(e.startUtc!.toLocal())}'),
              ),
            if (events.length > 5) Text('ועוד ${events.length - 5}'),
            if (events.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _calendarId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'ליומן'),
                items: [
                  for (final c in cals)
                    DropdownMenuItem(value: c.id, child: Text(c.displayName)),
                ],
                onChanged: (v) =>
                    setState(() => _calendarId = v ?? _calendarId),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('ics-import'),
                onPressed: _busy ? null : () => _import(events),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('הוספה'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('ביטול'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _import(List<CalEvent> events) async {
    final services = CalioScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      for (final e in events) {
        if (_calendarId.startsWith('${GoogleCalendarService.provider}:')) {
          await services.google.saveToGoogle(e);
        } else if (_calendarId
            .startsWith('${DeviceCalendarService.provider}:')) {
          await services.device.saveToDevice(e);
        } else {
          services.repo.saveEvent(e);
        }
      }
      final first = events.first;
      services.calendar.jumpTo(first.allDay
          ? first.startDate!
          : CivilDate.fromDateTime(first.startUtc!.toLocal()));
      navigator.pop();
      messenger.showSnackBar(SnackBar(
          content: Text(events.length == 1
              ? 'האירוע נוסף'
              : '${events.length} אירועים נוספו')));
    } catch (err) {
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text('ההוספה נכשלה: $err')));
    }
  }
}
