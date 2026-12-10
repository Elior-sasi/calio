import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app/services.dart';
import '../integrations/location.dart';

/// מקום שמור בהגדרות: "תווית|lat|lon".
String encodePlace(Place p) => '${p.label}|${p.lat}|${p.lon}';

Place? decodePlace(String? v) {
  if (v == null || v.isEmpty) return null;
  final parts = v.split('|');
  if (parts.length < 3) return null;
  final lat = double.tryParse(parts[1]), lon = double.tryParse(parts[2]);
  if (lat == null || lon == null) return null;
  return Place(parts[0], '', lat, lon);
}

/// בחירת מקום שמור (בית / עבודה) מההגדרות.
Future<Place?> pickSavedPlace(BuildContext context, String title) {
  final ctrl = TextEditingController();
  return showDialog<Place>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: PlaceField(
            controller: ctrl,
            onPicked: (p) => Navigator.pop(c, p),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('ביטול'),
        ),
      ],
    ),
  );
}

/// שדה מיקום עם הצעות בזמן הקלדה ו"המיקום הנוכחי" (כמו בסמסונג).
/// בחירת מקום שומרת גם את הקואורדינטות (למפה ולתזכורת לפי מקום).
class PlaceField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<Place>? onPicked;
  final String hint;
  final InputBorder? border;
  const PlaceField({
    super.key,
    required this.controller,
    this.onPicked,
    this.hint = 'מיקום',
    this.border,
  });

  @override
  State<PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends State<PlaceField> {
  final _focus = FocusNode();
  Timer? _debounce;
  List<Place> _results = const [];
  bool _loading = false;
  bool _locating = false;
  String _lastQuery = '';
  (double, double)? _near;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      _lastQuery = q;
      setState(() => _loading = true);
      // "קרוב אליי": המיקום האחרון שידוע, או עיר זמני השבת מההגדרות
      final s = CalioScope.of(context).settings;
      final near = _near ?? (s.location.latitude, s.location.longitude);
      final r = await LocationService.search(q, near: near);
      if (!mounted || _lastQuery != q) return;
      setState(() {
        _results = r;
        _loading = false;
      });
    });
  }

  void _pick(Place p) {
    final repo = CalioScope.of(context).repo;
    widget.controller.text = p.label;
    // מטמון הקואורדינטות - המפה בפרטי האירוע לא צריכה חיפוש נוסף
    repo.setSetting('geo:${p.label}', '${p.lat},${p.lon}');
    widget.onPicked?.call(p);
    setState(() => _results = const []);
    _focus.unfocus();
  }

  Future<void> _current() async {
    setState(() => _locating = true);
    final pos = await LocationService.current();
    if (!mounted) return;
    if (pos == null) {
      setState(() => _locating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('לא הצלחתי לקבל את המיקום. בדוק את הרשאת המיקום.'),
        ),
      );
      return;
    }
    _near = pos;
    final p = await LocationService.reverse(pos.$1, pos.$2) ??
        Place('המיקום הנוכחי', '', pos.$1, pos.$2);
    if (!mounted) return;
    setState(() => _locating = false);
    _pick(Place(p.name, p.address, pos.$1, pos.$2));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('place-field'),
          controller: widget.controller,
          focusNode: _focus,
          onChanged: _changed,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            hintText: widget.hint,
            border: widget.border,
            enabledBorder: widget.border,
            prefixIcon: const Icon(LucideIcons.mapPin),
            suffixIcon: _loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        // מקומות שמורים: בית ועבודה (כמו בסמסונג)
        if (_focus.hasFocus)
          for (final (icon, name, v) in [
            (
              LucideIcons.house,
              'בית',
              CalioScope.of(context).settings.homePlace,
            ),
            (
              LucideIcons.briefcase,
              'עבודה',
              CalioScope.of(context).settings.workPlace,
            ),
          ])
            if (decodePlace(v) case final p?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon, color: scheme.primary),
                title: Text(name),
                subtitle: Text(p.label),
                onTap: () => _pick(p),
              ),
        if (_focus.hasFocus)
          ListTile(
            key: const ValueKey('place-current'),
            contentPadding: EdgeInsets.zero,
            leading: _locating
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(LucideIcons.navigation, color: scheme.primary),
            title: Text(
              'המיקום הנוכחי',
              style: TextStyle(color: scheme.primary),
            ),
            onTap: _locating ? null : _current,
          ),
        for (final p in _results)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.mapPin, color: scheme.onSurfaceVariant),
            title: Text(p.name),
            subtitle: p.address.isEmpty ? null : Text(p.address),
            onTap: () => _pick(p),
          ),
      ],
    );
  }
}
