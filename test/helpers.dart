import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/galette_api.dart';
import 'package:galette/api/oauth.dart';
import 'package:galette/app.dart';
import 'package:galette/session/app_lock.dart';
import 'package:galette/session/credentials_store.dart';
import 'package:galette/session/device_auth.dart';
import 'package:galette/session/session.dart';
import 'package:galette/settings.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

final credentials = Credentials(
  baseUrl: Uri.parse('https://galette.example.org'),
  token: 'gal_test',
  refreshToken: 'refresh_test',
);

final oauthCredentials = Credentials(
  baseUrl: Uri.parse('https://galette.example.org'),
  token: 'gal_old',
  refreshToken: 'refresh_old',
);

http.Response tokenResponse(String suffix) => http.Response(
  jsonEncode({
    'token_type': 'Bearer',
    'expires_in': 3600,
    'access_token': 'gal_$suffix',
    'refresh_token': 'refresh_$suffix',
  }),
  200,
);

/// The member agrees.
Future<String> agree(Uri url) async =>
    Uri.parse(url.queryParameters['redirect_uri']!)
        .replace(
          queryParameters: {
            'code': 'the-code',
            'state': url.queryParameters['state'],
          },
        )
        .toString();

class MemoryStore implements CredentialsStore {
  MemoryStore([this.value, this.member]) : address = value?.baseUrl;

  Credentials? value;
  Uri? address;
  StoredMember? member;
  Map<String, dynamic>? attempt;
  bool failing = false;
  bool memberFailing = false;

  /// When set, erasing lasts until completed.
  Completer<void>? clearing;

  void _check() {
    if (failing) {
      throw Exception('storage');
    }
  }

  @override
  Future<Credentials?> read() async {
    _check();
    return value;
  }

  @override
  Future<void> write(Credentials credentials) async {
    _check();
    value = credentials;
    address = credentials.baseUrl;
  }

  @override
  Future<void> clear() async {
    if (clearing case final clearing?) {
      await clearing.future;
    }
    _check();
    value = null;
    member = null;
  }

  @override
  Future<StoredMember?> readMember() async {
    _check();
    return member;
  }

  @override
  Future<void> writeMember(StoredMember stored) async {
    _check();
    if (memberFailing) {
      throw Exception('storage');
    }
    member = stored;
  }

  @override
  Future<void> clearMember() async {
    _check();
    member = null;
  }

  @override
  Future<AuthorizationAttempt?> readAttempt() async {
    _check();
    return attempt == null ? null : AuthorizationAttempt.fromJson(attempt!);
  }

  @override
  Future<void> writeAttempt(AuthorizationAttempt attempt) async {
    _check();
    this.attempt = attempt.toJson();
  }

  @override
  Future<void> clearAttempt() async {
    _check();
    attempt = null;
  }

  @override
  Future<Uri?> readAddress() async {
    _check();
    return address;
  }
}

class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore({this.theme, this.lock = false, this.start});

  String? theme;
  String? start;
  bool lock;
  bool failing = false;

  @override
  Future<String?> readTheme() async =>
      failing ? throw Exception('storage') : theme;

  @override
  Future<void> writeTheme(String name) async =>
      failing ? throw Exception('storage') : theme = name;

  @override
  Future<String?> readStart() async =>
      failing ? throw Exception('storage') : start;

  @override
  Future<void> writeStart(String name) async =>
      failing ? throw Exception('storage') : start = name;

  @override
  Future<bool> readLock() async => failing ? throw Exception('storage') : lock;

  @override
  Future<void> writeLock(bool enabled) async =>
      failing ? throw Exception('storage') : lock = enabled;
}

class FakeDeviceAuth implements DeviceAuth {
  AuthOutcome outcome = AuthOutcome.success;
  int asked = 0;
  String? title;
  bool hidden = false;

  /// When set, the question stays open until completed.
  Completer<void>? open;

  @override
  Future<AuthOutcome> authenticate({
    required String title,
    required String reason,
    required String cancel,
  }) async {
    asked++;
    this.title = title;
    await open?.future;
    return outcome;
  }

  @override
  Future<void> hideInRecents(bool hide) async => hidden = hide;
}

Future<GaletteApp> galetteApp(
  Session session, {
  SettingsStore? settingsStore,
  DeviceAuth? auth,
  DateTime Function() now = DateTime.now,
}) async {
  // as on a device, once the application is on screen
  TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
    AppLifecycleState.resumed,
  );
  final settings = Settings(store: settingsStore ?? MemorySettingsStore());
  addTearDown(settings.dispose);
  await settings.restore();
  final lock = AppLock(
    session: session,
    settings: settings,
    auth: auth ?? FakeDeviceAuth(),
    now: now,
  );
  addTearDown(lock.dispose);
  return GaletteApp(session: session, settings: settings, lock: lock);
}

/// What the API answers while it is disabled.
http.Response disabledResponse() => http.Response(
  jsonEncode({
    'type': 'tag:galette.eu,2026:api-disabled',
    'title': 'API disabled',
    'status': 403,
    'detail': 'The API is disabled on this instance.',
  }),
  403,
  headers: {'content-type': 'application/problem+json'},
);

/// What OAuth answers while the API is disabled.
http.Response disabledTokenResponse() => http.Response(
  jsonEncode({
    'error': 'unauthorized_client',
    'error_description': 'The API is disabled on this instance.',
  }),
  403,
  headers: {'content-type': 'application/json'},
);

http.Response meResponse(Map<String, dynamic> member) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'data': {'id': 1, 'parent': null, ...member},
      'meta': {
        'token': {
          'id': 1,
          'name': 'test',
          'scopes': ['read'],
          'expiration_date': null,
        },
      },
    }),
  ),
  200,
  headers: {'content-type': 'application/json'},
);

Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

Future<void> signOut(WidgetTester tester) async {
  await openSettings(tester);
  await tester.scrollUntilVisible(find.text('Sign out'), 100);
  await scrollAndTap(tester, find.text('Sign out'));
  await tester.pumpAndSettle();
}
