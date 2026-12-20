import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'session/app_lock.dart';
import 'session/credentials_store.dart';
import 'session/session.dart';
import 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'PT Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final session = Session(
    store: const SecureCredentialsStore(),
    client: http.Client(),
  );
  session.restore();
  final settings = Settings(store: const SecureSettingsStore());
  // first: the screen must not change color, nor be locked, once shown
  await settings.restore();
  final lock = AppLock(session: session, settings: settings);
  runApp(GaletteApp(session: session, settings: settings, lock: lock));
}
