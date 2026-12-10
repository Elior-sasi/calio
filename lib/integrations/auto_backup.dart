import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../app/services.dart';

/// גיבוי אוטומטי שבועי: קובץ JSON בתיקיית "גיבויים" של Calio, שמופיעה
/// באפליקציית הקבצים (בטלפון שלי ← Calio). נשמרים 4 הגיבויים האחרונים.
class AutoBackup {
  static const keep = 4;

  static Future<bool> run(AppServices s, {bool force = false}) async {
    final st = s.settings;
    if (!st.autoBackup) return false;
    final last = st.lastAutoBackup == null
        ? null
        : DateTime.tryParse(st.lastAutoBackup!);
    final now = DateTime.now();
    if (!force && last != null && now.difference(last).inDays < 7) {
      return false;
    }
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/גיבויים');
      await dir.create(recursive: true);
      String two(int n) => n.toString().padLeft(2, '0');
      final f = File(
        '${dir.path}/calio-backup-${now.year}-${two(now.month)}-${two(now.day)}.json',
      );
      await f.writeAsString(jsonEncode(s.repo.exportBackup()));
      // רק האחרונים נשמרים
      final old = dir
          .listSync()
          .whereType<File>()
          .where((x) => x.path.contains('calio-backup-'))
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      for (final x in old.skip(keep)) {
        await x.delete();
      }
      st.update((x) => x.lastAutoBackup = now.toIso8601String());
      return true;
    } catch (_) {
      return false;
    }
  }
}
