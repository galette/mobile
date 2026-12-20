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

/// Takes the address the browser came back to while nothing was waiting for it.
typedef LateAnswer = Future<String?> Function();

const _channel = MethodChannel('eu.galette/sign_in');

/// Android may close the application while the browser is open: the answer is
/// then kept by the activity, see SignInCallbackActivity.
Future<String?> systemLateAnswer() async {
  try {
    return await _channel.invokeMethod<String>('takeLateAnswer');
  } on MissingPluginException {
    // only on Android
    return null;
  }
}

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
