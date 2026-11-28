import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'app/app.dart';
import 'app/services.dart';
import 'data/database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  final dir = await getApplicationSupportDirectory();
  final db = CalioDatabase.open(p.join(dir.path, 'calio.db'));
  runApp(CalioApp(services: AppServices(db)));
}
