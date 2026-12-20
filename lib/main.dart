import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'session/credentials_store.dart';
import 'session/session.dart';

void main() {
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
  runApp(GaletteApp(session: session));
}
