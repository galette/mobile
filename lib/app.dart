import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'screens/lock_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'session/app_lock.dart';
import 'session/session.dart';
import 'settings.dart';
import 'theme.dart';

class GaletteApp extends StatefulWidget {
  const GaletteApp({
    super.key,
    required this.session,
    required this.settings,
    required this.lock,
  });

  final Session session;
  final Settings settings;
  final AppLock lock;

  @override
  State<GaletteApp> createState() => _GaletteAppState();
}

class _GaletteAppState extends State<GaletteApp> {
  late final _lockedBack = LockedBack(widget.lock);

  @override
  void dispose() {
    _lockedBack.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final GaletteApp(:session, :settings, :lock) = widget;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'Galette',
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: galetteTheme(Brightness.light),
        darkTheme: galetteTheme(Brightness.dark),
        themeMode: settings.themeMode,
        navigatorObservers: [_lockedBack],
        builder: (context, child) =>
            LockGate(lock: lock, session: session, child: child!),
        home: ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            if (!session.restored) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            return session.api == null
                ? LoginScreen(session: session)
                : ProfileScreen(
                    session: session,
                    settings: settings,
                    lock: lock,
                  );
          },
        ),
      ),
    );
  }
}
