import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'session/session.dart';

class GaletteApp extends StatelessWidget {
  const GaletteApp({super.key, required this.session});

  static const _galetteColor = Color(0xFFFFB619);

  final Session session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Galette',
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _galetteColor),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _galetteColor,
          brightness: Brightness.dark,
        ),
      ),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!session.restored) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final api = session.api;
          return api == null
              ? LoginScreen(session: session)
              : ProfileScreen(session: session, api: api);
        },
      ),
    );
  }
}
