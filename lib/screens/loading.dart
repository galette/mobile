import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';

/// Takes the place of what is being received, and says so to screen readers.
class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      child: CircularProgressIndicator(
        semanticsLabel: AppLocalizations.of(context).loading,
      ),
    ),
  );
}
