import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../session/session.dart';

/// Sign out, and tell when the device did not let the access be erased.
Future<void> signOut(BuildContext context, Session session) async {
  final message = AppLocalizations.of(context).errorStorage;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await session.signOut();
  } on StorageException {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Closes a screen opened above the login one once signed out.
mixin CloseOnceSignedOut<T extends StatefulWidget> on State<T> {
  Session get session;

  @override
  void initState() {
    super.initState();
    session.addListener(_closeOnceSignedOut);
  }

  @override
  void dispose() {
    session.removeListener(_closeOnceSignedOut);
    super.dispose();
  }

  void _closeOnceSignedOut() {
    if (session.api == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }
}
