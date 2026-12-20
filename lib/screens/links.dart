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

/// The address to write to, or null when it does not look like one.
Uri? mailLink(String address) {
  final trimmed = address.trim();
  if (!RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(trimmed)) {
    return null;
  }
  return Uri(scheme: 'mailto', path: trimmed);
}

/// Opens the dialer on [link], or says why it could not.
Future<void> dial(BuildContext context, Uri link) =>
    _open(context, link, (l10n) => l10n.cannotCall);

/// Opens a new email to [link], or says why it could not.
Future<void> write(BuildContext context, Uri link) =>
    _open(context, link, (l10n) => l10n.cannotWrite);

Future<void> _open(
  BuildContext context,
  Uri link,
  String Function(AppLocalizations) failure,
) async {
  var opened = false;
  try {
    opened = await openLink(link);
  } catch (_) {
    // a device without any application for it: told below
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(failure(AppLocalizations.of(context)))),
      );
  }
}
