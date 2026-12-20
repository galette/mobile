import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';

/// Hands a link over to the application that handles it; replaced in tests.
@visibleForTesting
Future<bool> Function(Uri) openLink = launchUrl;

/// The number to dial, or null when there is none: Galette keeps phone
/// numbers as they were typed, spaces, dots and all.
Uri? phoneLink(String number) {
  final digits = number.replaceAll(RegExp('[^0-9]'), '');
  if (digits.isEmpty) {
    return null;
  }
  final international = number.trimLeft().startsWith('+');
  return Uri(scheme: 'tel', path: international ? '+$digits' : digits);
}

/// Opens the dialer on [link], or says why it could not.
Future<void> dial(BuildContext context, Uri link) async {
  var opened = false;
  try {
    opened = await openLink(link);
  } catch (_) {
    // a device without any dialer: told below
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).cannotCall)),
      );
  }
}
