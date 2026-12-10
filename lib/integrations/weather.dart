/// תחזית ל-10 ימים מ-Open-Meteo (בלי מפתח, בלי חשבון). לבחירה בלבד - כבוי כברירת מחדל.
/// נשלח רק מיקום היישוב שנבחר בהגדרות (לא המיקום המדויק של הטלפון).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../domain/zmanim.dart';

class DayWeather {
  final int code;
  final double max;
  final double min;
  final int? rainChance;
  const DayWeather(this.code, this.max, this.min, this.rainChance);

  String get emoji => switch (code) {
        0 => '☀️',
        1 || 2 => '🌤️',
        3 => '☁️',
        45 || 48 => '🌫️',
        >= 51 && <= 67 => '🌧️',
        >= 71 && <= 77 => '🌨️',
        >= 80 && <= 82 => '🌦️',
        >= 95 => '⛈️',
        _ => '🌡️',
      };

  String get description => switch (code) {
        0 => 'בהיר',
        1 || 2 => 'מעונן חלקית',
        3 => 'מעונן',
        45 || 48 => 'ערפל',
        >= 51 && <= 57 => 'טפטוף',
        >= 61 && <= 67 => 'גשם',
        >= 71 && <= 77 => 'שלג',
        >= 80 && <= 82 => 'ממטרים',
        >= 95 => 'סופות רעמים',
        _ => '',
      };

  String get short => '$emoji ${max.round()}°/${min.round()}°';

  String get spoken =>
      'מזג אוויר: $description, ${max.round()} עד ${min.round()} מעלות${rainChance != null && rainChance! >= 30 ? ', סיכוי לגשם $rainChance אחוז' : ''}';
}

class WeatherService extends ChangeNotifier {
  final CalioRepository repo;
  WeatherService(this.repo);

  bool get enabled => repo.setting('weather.enabled') == '1';
  final Map<CivilDate, DayWeather> _days = {};
  DateTime? _fetched;
  String? _forPlace;

  DayWeather? on(CivilDate d) => enabled ? _days[d] : null;

  Future<void> setEnabled(bool v, GeoLocation loc) async {
    repo.setSetting('weather.enabled', v ? '1' : '0');
    if (v) await refresh(loc, force: true);
    notifyListeners();
  }

  Future<void> refresh(GeoLocation loc, {bool force = false}) async {
    if (!enabled) return;
    if (!force &&
        _forPlace == loc.name &&
        _fetched != null &&
        DateTime.now().difference(_fetched!) < const Duration(hours: 3)) return;
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': loc.latitude.toStringAsFixed(3),
        'longitude': loc.longitude.toStringAsFixed(3),
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
        'timezone': 'Asia/Jerusalem',
        'forecast_days': '10',
      });
      final r = await http.get(uri).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return;
      _days
        ..clear()
        ..addAll(parse(jsonDecode(r.body) as Map<String, dynamic>));
      _fetched = DateTime.now();
      _forPlace = loc.name;
      notifyListeners();
    } catch (_) {}
  }

  static Map<CivilDate, DayWeather> parse(Map<String, dynamic> j) {
    final d = j['daily'] as Map<String, dynamic>? ?? const {};
    final times = (d['time'] as List?) ?? const [];
    final out = <CivilDate, DayWeather>{};
    for (var i = 0; i < times.length; i++) {
      num? at(String k) {
        final l = d[k] as List?;
        return l == null || i >= l.length ? null : l[i] as num?;
      }

      final max = at('temperature_2m_max'), min = at('temperature_2m_min');
      if (max == null || min == null) continue;
      out[CivilDate.parse(times[i] as String)] = DayWeather(
        (at('weather_code') ?? -1).toInt(),
        max.toDouble(),
        min.toDouble(),
        at('precipitation_probability_max')?.toInt(),
      );
    }
    return out;
  }

  static final Map<String, (DateTime, Map<CivilDate, DayWeather>)> _placeCache =
      {};

  /// תחזית לנקודה (מיקום של אירוע), עד 7 ימים קדימה. מטמון לשעה.
  static Future<DayWeather?> forPlace(
    double lat,
    double lon,
    CivilDate d,
  ) async {
    final key = '${lat.toStringAsFixed(2)},${lon.toStringAsFixed(2)}';
    final hit = _placeCache[key];
    if (hit != null &&
        DateTime.now().difference(hit.$1) < const Duration(hours: 1)) {
      return hit.$2[d];
    }
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat.toStringAsFixed(3),
        'longitude': lon.toStringAsFixed(3),
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
        'timezone': 'Asia/Jerusalem',
        'forecast_days': '8',
      });
      final r = await http.get(uri).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final days = parse(jsonDecode(r.body) as Map<String, dynamic>);
      _placeCache[key] = (DateTime.now(), days);
      return days[d];
    } catch (_) {
      return null;
    }
  }
}
