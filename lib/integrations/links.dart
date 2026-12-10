import 'package:url_launcher/url_launcher.dart';

import '../app/settings.dart';
import 'location.dart';

/// פתיחת יעד באפליקציית ניווט ופתיחת קישורי פגישה (סעיף 8).
/// קישורי העומק של Moovit/Waze טרם אומתו במכשיר אמיתי - אם האפליקציה
/// לא מותקנת או הקישור נכשל, נפתח Google Maps בדפדפן במצב תחבורה ציבורית.
class Links {
  /// [dest]: קואורדינטות היעד. Moovit ממלא את היעד רק לפיהן - בלי
  /// קואורדינטות נפתח מסך "תכנון מסלול" עם "בחירת יעד" ריק
  static Uri navigationUri(
    String destination,
    NavApp app, {
    (double, double)? dest,
  }) {
    final q = Uri.encodeComponent(destination);
    return switch (app) {
      NavApp.moovit => Uri.parse(
          'moovit://directions?'
          '${dest == null ? '' : 'dest_lat=${dest.$1}&dest_lon=${dest.$2}&auto_run=true&'}'
          'dest_name=$q&partner_id=calio',
        ),
      NavApp.waze => Uri.parse('https://waze.com/ul?q=$q&navigate=yes'),
      NavApp.googleMaps => webDirections(destination),
      NavApp.appleMaps => Uri.parse(
          'https://maps.apple.com/?daddr=$q&dirflg=r',
        ),
    };
  }

  static Uri webDirections(String destination) => Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(destination)}&travelmode=transit',
      );

  static Future<bool> navigate(
    String destination,
    NavApp app, {
    (double, double)? dest,
  }) async {
    if (app == NavApp.moovit && dest == null) {
      dest = await LocationService.geocode(destination);
    }
    try {
      if (await launchUrl(
        navigationUri(destination, app, dest: dest),
        mode: LaunchMode.externalApplication,
      )) {
        return true;
      }
    } catch (_) {}
    return launchUrl(
      webDirections(destination),
      mode: LaunchMode.externalApplication,
    );
  }

  static Future<bool> open(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
