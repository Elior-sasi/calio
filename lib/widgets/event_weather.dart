import 'package:flutter/material.dart';

import '../data/repositories.dart';
import '../domain/hebrew_date.dart';
import '../integrations/geocode.dart';
import '../integrations/weather.dart';

/// מזג האוויר ביום האירוע, במקום של האירוע (Open-Meteo, בלי מפתח).
/// רק לשבוע הקרוב - אחר כך התחזית לא אמינה. בלי תחזית - לא מוצג כלום.
class EventWeather extends StatefulWidget {
  final CalioRepository repo;
  final String place;
  final CivilDate day;
  final CivilDate today;
  const EventWeather({
    super.key,
    required this.repo,
    required this.place,
    required this.day,
    required this.today,
  });

  static bool applies(CivilDate day, CivilDate today) =>
      !day.isBefore(today) && day.isBefore(today.addDays(7));

  @override
  State<EventWeather> createState() => _EventWeatherState();
}

class _EventWeatherState extends State<EventWeather> {
  late final Future<DayWeather?> _w = _load();

  Future<DayWeather?> _load() async {
    final p = await Geocoder.lookup(widget.repo, widget.place);
    if (p == null) return null;
    return WeatherService.forPlace(p.$1, p.$2, widget.day);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<DayWeather?>(
      future: _w,
      builder: (context, snap) {
        final w = snap.data;
        if (w == null) return const SizedBox.shrink();
        final rain = w.rainChance != null && w.rainChance! >= 20
            ? ' · גשם ${w.rainChance}%'
            : '';
        return Semantics(
          label: w.spoken,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Text(w.emoji, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${w.min.round()}°-${w.max.round()}°$rain'
                        '${w.description.isEmpty ? '' : ' · ${w.description}'}',
                      ),
                      Text(
                        'מזג האוויר במקום, ביום האירוע',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
