import 'package:calio/domain/hebrew_date.dart';
import 'package:calio/integrations/weather.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('פענוח תחזית', () {
    final m = WeatherService.parse({
      'daily': {
        'time': ['2026-11-29', '2026-11-30'],
        'weather_code': [61, 0],
        'temperature_2m_max': [18.4, 21],
        'temperature_2m_min': [11.6, 12],
        'precipitation_probability_max': [80, 0],
      }
    });
    final d = m[const CivilDate(2026, 11, 29)]!;
    expect(d.short, '🌧️ 18°/12°');
    expect(d.spoken, contains('סיכוי לגשם 80'));
  });
}
