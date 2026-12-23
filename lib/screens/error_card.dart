import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../l10n/app_localizations.dart';
import 'error_message.dart';

/// Why Galette did not answer, and what to do about it.
class ErrorCard extends StatelessWidget {
  const ErrorCard({
    super.key,
    required this.error,
    required this.hasData,
    required this.onRetry,
    required this.onSignInAgain,
  });

  final ApiError error;

  /// Whether what was received before is still on screen.
  final bool hasData;
  final VoidCallback onRetry;
  final VoidCallback onSignInAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    // nothing to worry about once there is something to show
    final offline = hasData && error == ApiError.network;
    final calm = offline || (hasData && error == ApiError.disabled);
    // trying a refused token again is pointless
    final refused = error == ApiError.unauthorized;
    return Card(
      color: calm ? null : colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                offline ? l10n.offline : errorMessage(l10n, error),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: calm ? colors.onSurface : colors.onErrorContainer,
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: refused ? onSignInAgain : onRetry,
              child: Text(refused ? l10n.signInAgain : l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
