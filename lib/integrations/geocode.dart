/// מיקום טקסטואלי -> קואורדינטות (OpenStreetMap Nominatim), עם מטמון מקומי.
/// נשלח רק טקסט המיקום של האירוע, ורק כשפותחים את פרטי האירוע.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/repositories.dart';

class Geocoder {
  static final Map<String, (double, double)?> _mem = {};

  static Future<(double, double)?> lookup(
      CalioRepository repo, String place) async {
    final q = place.trim();
    if (q.isEmpty) return null;
    if (_mem.containsKey(q)) return _mem[q];
    final cached = repo.setting('geo:$q');
    if (cached != null) {
      // '-' ישן (לפני הניסיון החוזר בלי החלק הראשון) - מנסים שוב
      if (cached == '--') return _mem[q] = null;
      if (cached != '-') {
        final p = cached.split(',');
        return _mem[q] = (double.parse(p[0]), double.parse(p[1]));
      }
    }
    // אם המקום המלא לא נמצא (שם עסק / שגיאת כתיב), מנסים בלי החלק הראשון -
    // "סינמטק, דרך חברון 11, ירושלים" -> "דרך חברון 11, ירושלים"
    // (לא מחפשים עיר לבדה - נעץ במרכז העיר מטעה)
    final parts = q
        .split(',')
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    final tries = parts.length <= 1 ? 1 : parts.length - 1;
    for (var i = 0; i < tries; i++) {
      final r = await _query(parts.sublist(i).join(', '));
      if (r != null && r.$1.isNaN) return null; // רשת - לא שומרים "לא נמצא"
      if (r != null) {
        repo.setSetting('geo:$q', '${r.$1},${r.$2}');
        return _mem[q] = r;
      }
    }
    repo.setSetting('geo:$q', '--');
    return _mem[q] = null;
  }

  static const _failed = (double.nan, double.nan);

  static Future<(double, double)?> _query(String q) async {
    try {
      final r = await http.get(
          Uri.https('nominatim.openstreetmap.org', '/search', {
            'q': q,
            'format': 'json',
            'limit': '1',
            'accept-language': 'he'
          }),
          headers: {
            'User-Agent': 'Calio calendar app (Elior-sasi/calio)'
          }).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return _failed;
      final list = jsonDecode(r.body) as List;
      if (list.isEmpty) return null;
      final m = list.first as Map<String, dynamic>;
      return (
        double.parse(m['lat'] as String),
        double.parse(m['lon'] as String)
      );
    } catch (_) {
      return _failed;
    }
  }
}
