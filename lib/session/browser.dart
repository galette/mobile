import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../api/oauth.dart';

/// The user closed the browser before the end.
class BrowserCancelled implements Exception {
  const BrowserCancelled();
}

/// The browser could not be opened.
class BrowserException implements Exception {
  const BrowserException();
}

/// Opens a page, and returns the address it ends up redirecting to.
typedef Browser = Future<String> Function(Uri url);

/// The browser of the system: the application never sees the password.
Future<String> systemBrowser(Uri url) async {
  try {
    return await FlutterWebAuth2.authenticate(
      url: url.toString(),
      callbackUrlScheme: oauthRedirectScheme,
    );
  } on PlatformException catch (e) {
    throw e.code == 'CANCELED'
        ? const BrowserCancelled()
        : const BrowserException();
  }
}
