import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// שומר את צילומי הסימולטור ואת דוח הטקסט החתוך בתיקייה SHOTS_DIR.
Future<void> main() {
  final dir = Platform.environment['SHOTS_DIR'] ?? 'ios_shots';
  return integrationDriver(
    onScreenshot: (name, bytes, [args]) async {
      File('$dir/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
      return true;
    },
    responseDataCallback: (data) async {
      final list = (data?['truncated'] as List?) ?? const [];
      File('$dir/truncated.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync(list.join('\n'));
      final today = (data?['today'] as List?) ?? const [];
      if (today.isNotEmpty) {
        File('$dir/today_report.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync(today.join('\n'));
      }
    },
  );
}
