import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app/format.dart';
import '../domain/ics.dart' as ics;
import '../domain/models.dart';

/// שיתוף אירוע כטקסט (וואטסאפ וכו׳) או כקובץ ICS, דרך חלון השיתוף של המערכת.
class ShareService {
  static Future<void> shareText(CalEvent e) =>
      SharePlus.instance.share(ShareParams(text: buildShareText(e)));

  static String buildShareText(CalEvent e) => ics.shareText(e, dayLongHe, hhmm);

  static Future<void> shareIcs(
    List<CalEvent> events, {
    String name = 'calio',
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, '$name.ics'));
    await file.writeAsString(ics.buildIcs(events));
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, mimeType: 'text/calendar')]),
    );
  }
}
