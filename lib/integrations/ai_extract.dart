/// חילוץ אירועים בענן דרך Groq (OpenAI-compatible) - רק אם הוגדר מפתח.
/// התמונה / הטקסט נשלחים ל-Groq; בלי מפתח הכל נשאר במכשיר.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/event_extract.dart';
import '../domain/hebrew_date.dart';

class AiExtractService {
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'groq_api_key';
  static const _modelName = 'groq_model';
  static const defaultModel = 'qwen/qwen3.8-27b';

  String? _key;
  String model = defaultModel;
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    try {
      _key = await _storage.read(key: _keyName);
      model = await _storage.read(key: _modelName) ?? defaultModel;
    } catch (_) {}
    _loaded = true;
  }

  bool get configured => _key != null && _key!.isNotEmpty;

  Future<void> setKey(String? key, {String? modelId}) async {
    _key = key?.trim().isEmpty ?? true ? null : key!.trim();
    if (_key == null) {
      await _storage.delete(key: _keyName);
    } else {
      await _storage.write(key: _keyName, value: _key);
    }
    if (modelId != null && modelId.trim().isNotEmpty) {
      model = modelId.trim();
      await _storage.write(key: _modelName, value: model);
    }
  }

  Future<void> setModel(String id) async {
    if (id.trim().isEmpty) return;
    model = id.trim();
    await _storage.write(key: _modelName, value: model);
  }

  static String _prompt(CivilDate today) => '''
את/ה עוזר/ת שמחלץ אירועים ומשימות מתוך תמונה או טקסט (לוח משמרות, מודעה, כרטיס, הודעת וואטסאפ, מסמך).
היום: ${today.iso}. אזור זמן: Asia/Jerusalem.
החזר JSON בלבד, בלי טקסט נוסף, במבנה:
{"items":[{"title":"...","date":"YYYY-MM-DD או null","start":"HH:MM או null","end":"HH:MM או null","location":"... או null","task":false,"source":"הקטע המקורי הקצר"}]}
כללים: כותרת קצרה בעברית כמו במקור. שנה חסרה - התאריך הקרוב הבא. משימה (task=true) רק לדבר שצריך לעשות בלי שעה. אל תמציא פריטים.''';

  Future<List<ExtractedItem>> extract({
    Uint8List? image,
    String mime = 'image/jpeg',
    String? text,
    required CivilDate today,
  }) async {
    await load();
    if (!configured) throw StateError('לא הוגדר מפתח Groq');
    final content = <Map<String, Object>>[
      {
        'type': 'text',
        'text': _prompt(today) + (text == null ? '' : '\n\nהטקסט:\n$text'),
      },
      if (image != null)
        {
          'type': 'image_url',
          'image_url': {'url': 'data:$mime;base64,${base64Encode(image)}'},
        },
    ];
    final res = await http
        .post(
          Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer $_key',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': model,
            'temperature': 0,
            'response_format': {'type': 'json_object'},
            'messages': [
              {'role': 'user', 'content': content},
            ],
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) {
      final msg = switch (res.statusCode) {
        401 => 'המפתח של Groq לא תקין',
        404 => 'המודל "$model" לא נמצא ב-Groq - אפשר לשנות אותו בהגדרות',
        413 => 'התמונה גדולה מדי',
        429 => 'הגעת למגבלת השימוש של Groq - נסה שוב בעוד דקה',
        _ => 'שגיאה מ-Groq (${res.statusCode})',
      };
      throw Exception(msg);
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final raw = ((body['choices'] as List).first as Map)['message']['content']
        as String;
    return parseItems(raw);
  }

  /// פענוח תשובת ה-JSON (סובלני לטקסט מסביב).
  static List<ExtractedItem> parseItems(String raw) {
    final i = raw.indexOf('{'), j = raw.lastIndexOf('}');
    if (i < 0 || j <= i) return const [];
    final m = jsonDecode(raw.substring(i, j + 1)) as Map<String, dynamic>;
    final out = <ExtractedItem>[];
    for (final x in (m['items'] as List? ?? const [])) {
      if (x is! Map) continue;
      final title = (x['title'] as String?)?.trim();
      if (title == null || title.isEmpty) continue;
      CivilDate? date;
      final ds = x['date'] as String?;
      if (ds != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(ds)) {
        date = CivilDate.parse(ds);
      }
      (int, int)? hm(Object? v) {
        final mm = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch('${v ?? ''}');
        return mm == null
            ? null
            : (int.parse(mm.group(1)!), int.parse(mm.group(2)!));
      }

      final s = hm(x['start']), e = hm(x['end']);
      int? dur;
      if (s != null && e != null) {
        dur = (e.$1 * 60 + e.$2) - (s.$1 * 60 + s.$2);
        if (dur <= 0) dur += 24 * 60;
      }
      out.add(
        ExtractedItem(
          title: title,
          date: date,
          hour: s?.$1,
          minute: s?.$2,
          durationMinutes: dur,
          location: (x['location'] as String?)?.trim().isEmpty ?? true
              ? null
              : (x['location'] as String).trim(),
          isTask: x['task'] == true,
          source: (x['source'] as String?) ?? title,
        ),
      );
    }
    return out;
  }
}
