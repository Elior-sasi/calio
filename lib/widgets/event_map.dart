import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app/services.dart';
import '../app/settings.dart';
import '../integrations/geocode.dart';
import '../integrations/links.dart';

/// המיקום כפי שמוצג: רק שם המקום (החלק הראשון) כשההגדרה פעילה.
String placeDisplay(AppSettings s, String location) {
  final l = location.trim();
  if (!s.showPlaceNames) return l;
  final i = l.indexOf(',');
  return i <= 0 ? l : l.substring(0, i).trim();
}

/// "ניווט": שואל באיזו אפליקציה (עם "לזכור את הבחירה"), או פותח ישר.
Future<void> showNavigationChooser(BuildContext context, String place) async {
  final settings = CalioScope.of(context).settings;
  if (!settings.navAsk) {
    await Links.navigate(place, settings.navApp);
    return;
  }
  var remember = false;
  final app = await showModalBottomSheet<NavApp>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        // טקסט גדול: נגלל ולא נחתך ("לזכור את הבחירה" נחתך)
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ניווט ל${placeDisplay(settings, place)}',
                        style: Theme.of(c).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'ביטול',
                      icon: const Icon(LucideIcons.x),
                      onPressed: () => Navigator.pop(c),
                    ),
                  ],
                ),
              ),
              for (final a in NavApp.values)
                ListTile(
                  leading: Icon(
                    a == settings.navApp
                        ? LucideIcons.circleCheck
                        : LucideIcons.navigation,
                  ),
                  title: Text(a.label),
                  selected: a == settings.navApp,
                  onTap: () => Navigator.pop(c, a),
                ),
              CheckboxListTile(
                value: remember,
                title: const Text('לזכור את הבחירה'),
                subtitle: const Text('אפשר לשנות בהגדרות'),
                onChanged: (v) => set(() => remember = v ?? false),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (app == null) return;
  settings.update((x) {
    x.navApp = app;
    if (remember) x.navAsk = false;
  });
  await Links.navigate(place, app);
}

/// מפה קטנה של המיקום (OpenStreetMap, בהירה תמיד - גם במצב כהה). הקשה פותחת ניווט.
/// [onRemove] מוסיף X להסרת המיקום (בעורך, כמו בסמסונג).
class EventMap extends StatefulWidget {
  final String place;
  final double height;
  final bool navigate;
  final VoidCallback? onRemove;
  const EventMap({
    super.key,
    required this.place,
    this.height = 150,
    this.navigate = true,
    this.onRemove,
  });

  @override
  State<EventMap> createState() => _EventMapState();
}

class _EventMapState extends State<EventMap> {
  Future<(double, double)?>? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _f ??= Geocoder.lookup(CalioScope.of(context).repo, widget.place);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = placeDisplay(CalioScope.of(context).settings, widget.place);
    return FutureBuilder<(double, double)?>(
      future: _f,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return const SizedBox.shrink();
        final at = LatLng(p.$1, p.$2);
        void go() => showNavigationChooser(context, widget.place);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: widget.height,
              child: Stack(
                children: [
                  Semantics(
                    button: widget.navigate,
                    label: widget.navigate
                        ? 'מפה: $shown. הקשה לניווט'
                        : 'מפה: $shown',
                    excludeSemantics: true,
                    onTap: widget.navigate ? go : null,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: at,
                        initialZoom: 15,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.none,
                        ),
                        onTap: widget.navigate ? (_, __) => go() : null,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.eliorsasi.calio',
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: at,
                              width: 36,
                              height: 36,
                              alignment: Alignment.topCenter,
                              child: Icon(
                                LucideIcons.mapPin,
                                size: 34,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (widget.navigate)
                    PositionedDirectional(
                      bottom: 6,
                      end: 6,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: go,
                        icon: const Icon(LucideIcons.navigation, size: 18),
                        label: const Text('ניווט'),
                      ),
                    ),
                  if (widget.onRemove != null)
                    PositionedDirectional(
                      top: 4,
                      end: 4,
                      child: IconButton.filledTonal(
                        tooltip: 'הסרת המיקום',
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: widget.onRemove,
                      ),
                    ),
                  PositionedDirectional(
                    bottom: 2,
                    start: 6,
                    child: ExcludeSemantics(
                      child: Text(
                        '© OpenStreetMap',
                        style: TextStyle(fontSize: 10, color: Colors.black54),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
