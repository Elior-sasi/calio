/// מיקום: המיקום הנוכחי, חיפוש מקומות (OpenStreetMap), ותזכורות לפי מקום
/// ("כשאגיע אל" / "כשאצא מ") דרך ניטור אזורים של המערכת.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../domain/zmanim.dart';
import '../app/settings.dart';

import 'package:http/http.dart' as http;

import '../data/repositories.dart';

/// מקום שנמצא בחיפוש.
class Place {
  final String name;
  final String address;
  final double lat;
  final double lon;
  const Place(this.name, this.address, this.lat, this.lon);

  /// הטקסט שנכתב בשדה המיקום של האירוע.
  String get label => address.isEmpty ? name : '$name, $address';
}

class LocationService {
  static const _ch = MethodChannel('calio/location');

  /// המיקום הנוכחי (מבקש הרשאת "בזמן השימוש"), או null.
  static Future<(double, double)?> current() async {
    try {
      final r = await _ch.invokeMapMethod<String, dynamic>('current');
      if (r == null) return null;
      return ((r['lat'] as num).toDouble(), (r['lon'] as num).toDouble());
    } catch (_) {
      return null;
    }
  }

  /// זמן נסיעה בדקות מהמיקום הנוכחי ליעד (Apple Maps באייפון), או null.
  /// [mode]: car / transit / walk.
  static Future<int?> eta({
    double? lat,
    double? lon,
    String? address,
    required DateTime arrival,
    String mode = 'car',
  }) async {
    try {
      return await _ch.invokeMethod<int>('eta', {
        if (lat != null && lon != null) ...{'lat': lat, 'lon': lon},
        if (address != null) 'address': address,
        'arrival': arrival.millisecondsSinceEpoch,
        'mode': mode,
      });
    } catch (_) {
      return null;
    }
  }

  /// כתובת -> קואורדינטות: Apple באייפון, ואם אין - חיפוש OpenStreetMap.
  static Future<(double, double)?> geocode(String address) async {
    try {
      final r = await _ch.invokeMapMethod<String, dynamic>('geocode', {
        'address': address,
      });
      if (r != null) {
        return ((r['lat'] as num).toDouble(), (r['lon'] as num).toDouble());
      }
    } catch (_) {}
    try {
      final p = await search(address);
      if (p.isNotEmpty) return (p.first.lat, p.first.lon);
    } catch (_) {}
    return null;
  }

  /// מעדכן את האזורים שהמערכת מנטרת (עד 20 באייפון).
  static Future<bool> syncRegions(List<Map<String, Object>> regions) async {
    try {
      return await _ch.invokeMethod<bool>('syncRegions', regions) ?? false;
    } catch (_) {
      return false;
    }
  }

  static const _headers = {
    'User-Agent': 'Calio calendar app (Elior-sasi/calio)',
  };

  static Place _place(Map<String, dynamic> m) {
    final a = (m['address'] as Map?)?.cast<String, dynamic>() ?? const {};
    final name = (m['name'] as String?)?.trim();
    final street = [
      a['road'],
      a['house_number'],
    ].whereType<String>().join(' ').trim();
    final city =
        (a['city'] ?? a['town'] ?? a['village'] ?? a['suburb']) as String?;
    final addr = [
      if (street.isNotEmpty) street,
      if (city != null) city,
    ].where((x) => x != name).join(', ');
    final display = m['display_name'] as String? ?? '';
    return Place(
      (name == null || name.isEmpty) ? display.split(',').first : name,
      addr,
      double.parse(m['lat'] as String),
      double.parse(m['lon'] as String),
    );
  }

  /// הצעות למקומות בזמן הקלדה (עדיפות לקרבה כשהמיקום ידוע).
  static Future<List<Place>> search(String q, {(double, double)? near}) async {
    if (q.trim().length < 2) return const [];
    try {
      final r = await http
          .get(
            Uri.https('nominatim.openstreetmap.org', '/search', {
              'q': q.trim(),
              'format': 'json',
              'limit': near == null ? '6' : '10',
              'addressdetails': '1',
              'accept-language': 'he',
              if (near != null)
                'viewbox':
                    '${near.$2 - 0.5},${near.$1 + 0.5},${near.$2 + 0.5},${near.$1 - 0.5}',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return const [];
      final out = [
        for (final m
            in (jsonDecode(r.body) as List).cast<Map<String, dynamic>>())
          _place(m),
      ];
      // הקרובים קודם (כמו "קרוב אליי" בסמסונג)
      if (near != null) {
        double d(Place p) =>
            (p.lat - near.$1) * (p.lat - near.$1) +
            (p.lon - near.$2) * (p.lon - near.$2);
        out.sort((a, b) => d(a).compareTo(d(b)));
      }
      return out.take(6).toList();
    } catch (_) {
      return const [];
    }
  }

  /// שם וכתובת לנקודה (המיקום הנוכחי).
  static Future<Place?> reverse(double lat, double lon) async {
    try {
      final r = await http
          .get(
            Uri.https('nominatim.openstreetmap.org', '/reverse', {
              'lat': '$lat',
              'lon': '$lon',
              'format': 'json',
              'addressdetails': '1',
              'accept-language': 'he',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      return _place(jsonDecode(r.body) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}

/// תזכורת לפי מקום של אירוע.
class GeoReminder {
  final String place;
  final double lat;
  final double lon;
  final int radius; // מטרים
  final bool onEnter; // true = כשאגיע; false = כשאצא
  const GeoReminder(
    this.place,
    this.lat,
    this.lon, {
    this.radius = 200,
    this.onEnter = true,
  });

  String get label =>
      '${onEnter ? 'כשאגיע אל' : 'כשאצא מ'}: $place · $radius מ׳';

  Map<String, Object> toJson() => {
        'p': place,
        'la': lat,
        'lo': lon,
        'r': radius,
        'e': onEnter,
      };
  factory GeoReminder.fromJson(Map<String, dynamic> j) => GeoReminder(
        j['p'] as String? ?? '',
        (j['la'] as num).toDouble(),
        (j['lo'] as num).toDouble(),
        radius: (j['r'] as num?)?.toInt() ?? 200,
        onEnter: j['e'] != false,
      );
}

class GeoReminders {
  static String _k(String eventKey) => 'georem:$eventKey';

  static List<GeoReminder> load(CalioRepository repo, String eventKey) {
    final raw = repo.setting(_k(eventKey));
    if (raw == null || raw.isEmpty) return [];
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return [
        for (final x in (j['l'] as List).cast<Map<String, dynamic>>())
          GeoReminder.fromJson(x),
      ];
    } catch (_) {
      return [];
    }
  }

  static void save(
    CalioRepository repo,
    String eventKey,
    List<GeoReminder> list,
    String title,
  ) {
    repo.setSetting(
      _k(eventKey),
      list.isEmpty
          ? ''
          : jsonEncode({
              't': title,
              'l': [for (final g in list) g.toJson()],
            }),
    );
    sync(repo);
  }

  /// כל התזכורות לפי מקום -> אזורים לניטור (עד 20, החדשות קודם).
  static Future<bool> sync(CalioRepository repo) {
    final regions = <Map<String, Object>>[];
    for (final key in repo.settingKeys('georem:')) {
      final raw = repo.setting(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final title = j['t'] as String? ?? 'תזכורת';
        final list = (j['l'] as List).cast<Map<String, dynamic>>();
        for (var i = 0; i < list.length; i++) {
          final g = GeoReminder.fromJson(list[i]);
          regions.add({
            'id': '${key.substring(7)}#$i',
            'lat': g.lat,
            'lon': g.lon,
            'radius': g.radius,
            'enter': g.onEnter,
            'title': title,
            'body': g.onEnter ? 'הגעת אל ${g.place}' : 'יצאת מ${g.place}',
          });
        }
      } catch (_) {}
    }
    return LocationService.syncRegions(regions.take(20).toList());
  }
}

/// זמני שבת לפי המיקום: מעדכן את מיקום החישוב לפי הטלפון (אם הופעל בהגדרות).
/// השם - היישוב המובנה הקרוב (עד 15 ק״מ), אחרת "המיקום שלי". עדכון רק אם זזת מעל 2 ק״מ.
Future<bool> refreshAutoLocation(
  AppSettings settings, {
  bool force = false,
}) async {
  if (!settings.autoLocation && !force) return false;
  final pos = await LocationService.current();
  if (pos == null) return false;
  final (lat, lon) = pos;
  double km(double a1, double o1, double a2, double o2) {
    const r = 6371.0;
    final da = (a2 - a1) * math.pi / 180, dO = (o2 - o1) * math.pi / 180;
    final h = math.sin(da / 2) * math.sin(da / 2) +
        math.cos(a1 * math.pi / 180) *
            math.cos(a2 * math.pi / 180) *
            math.sin(dO / 2) *
            math.sin(dO / 2);
    return 2 * r * math.asin(math.sqrt(h));
  }

  final cur = settings.location;
  if (!force && km(cur.latitude, cur.longitude, lat, lon) < 2) return true;
  GeoLocation? near;
  var best = double.infinity;
  for (final l in builtInLocations) {
    final d = km(l.latitude, l.longitude, lat, lon);
    if (d < best) {
      best = d;
      near = l;
    }
  }
  settings.update(
    (x) => x.location = GeoLocation(
      name: best <= 15 && near != null ? near.name : 'המיקום שלי',
      latitude: lat,
      longitude: lon,
      tzid: near?.tzid ?? cur.tzid,
    ),
  );
  return true;
}
