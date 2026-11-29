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
      if (cached == '-') return _mem[q] = null;
      final p = cached.split(',');
      return _mem[q] = (double.parse(p[0]), double.parse(p[1]));
    }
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
      if (r.statusCode != 200) return null;
      final list = jsonDecode(r.body) as List;
      if (list.isEmpty) {
        repo.setSetting('geo:$q', '-');
        return _mem[q] = null;
      }
      final m = list.first as Map<String, dynamic>;
      final lat = double.parse(m['lat'] as String),
          lon = double.parse(m['lon'] as String);
      repo.setSetting('geo:$q', '$lat,$lon');
      return _mem[q] = (lat, lon);
    } catch (_) {
      return null;
    }
  }
}
