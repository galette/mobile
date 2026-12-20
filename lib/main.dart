import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'app.dart';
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
  // first: the screen must not change color once shown
  await settings.restore();
  runApp(GaletteApp(session: session, settings: settings));
}
