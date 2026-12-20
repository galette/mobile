import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/galette_api.dart';
import 'package:galette/api/member.dart';
import 'package:galette/api/oauth.dart';
import 'package:galette/session/browser.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// A Galette instance: one valid pair of tokens at a time.
class FakeInstance {
  String valid = 'new';
  String? challenge;
  int refreshes = 0;
  final revoked = <String>[];
  bool offline = false;

  /// Whether the API gives no access for now.
  bool disabled = false;

  Future<http.Response> call(http.Request request) async {
    if (offline) {
      throw http.ClientException('offline');
    }
    switch (request.url.path) {
      case '/api/v1/me':
        return request.headers['Authorization'] == 'Bearer gal_$valid'
            ? meResponse({'surname': 'Zoé'})
            : http.Response('{}', 401);
      case '/oauth/revoke':
        revoked.add(request.bodyFields['token']!);
        return http.Response('', 200);
      case '/oauth/token' when disabled:
        return disabledTokenResponse();
      case '/oauth/token':
        final body = request.bodyFields;
        expectSync(body['client_id'], 'galette-mobile');
        if (body['grant_type'] == 'refresh_token') {
          refreshes++;
          if (body['refresh_token'] != 'refresh_old') {
            return http.Response('{"error": "invalid_grant"}', 400);
          }
          return tokenResponse(valid = 'renewed');
        }
        if (body['code'] != 'the-code') {
          return http.Response('{"error": "unsupported_grant_type"}', 400);
        }
        final hash = sha256.convert(ascii.encode(body['code_verifier']!));
        expectSync(base64Url.encode(hash.bytes).replaceAll('=', ''), challenge);
        return tokenResponse(valid);
    }
    return http.Response('', 404);
  }

  /// The member agrees.
  Future<String> browser(Uri url) async {
    expectSync(url.path, '/oauth/authorize');
    final params = url.queryParameters;
    expectSync(params['code_challenge_method'], 'S256');
    challenge = params['code_challenge'];
    return agree(url);
  }
}

void main() {
  late FakeInstance instance;
  late MemoryStore store;

  setUp(() {
    instance = FakeInstance();
    store = MemoryStore();
  });

  Future<void> start(WidgetTester tester, {Browser? browser}) async {
    final session = Session(
      store: store,
      client: MockClient(instance.call),
      browser: browser ?? instance.browser,
    );
    addTearDown(session.dispose);
    await session.restore();
    await tester.pumpWidget(await galetteApp(session));
    await tester.pumpAndSettle();
  }

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('url')), 'example.org');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
  }

  testWidgets('signs in with the browser, and revokes on sign out', (
    tester,
  ) async {
    await start(tester);
    await signIn(tester);
    expect(find.text('Zoé'), findsOneWidget);
    expect(store.value!.refreshToken, 'refresh_new');

    await signOut(tester);
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(store.value, isNull);
    expect(instance.revoked, ['refresh_new']);

    // the address does not have to be typed again
    expect(find.text('https://example.org'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Zoé'), findsOneWidget);
  });

  testWidgets('signs out offline', (tester) async {
    await start(tester);
    await signIn(tester);
    instance.offline = true;
    await signOut(tester);
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(store.value, isNull);
  });

  for (final (name, browser, message) in <(String, Browser, String?)>[
    ('closed', (_) => throw const BrowserCancelled(), null),
    (
      'missing',
      (_) => throw const BrowserException(),
      'Unable to open the browser.',
    ),
    (
      'refusing',
      (url) async =>
          'eu.galette:/oauth?error=access_denied'
          '&state=${url.queryParameters['state']}',
      'Access to your account was not granted.',
    ),
    (
      'answering to something else',
      (_) async => 'eu.galette:/oauth?code=the-code&state=other',
      'Access to your account was not granted.',
    ),
    (
      'giving a wrong code',
      (url) async =>
          'eu.galette:/oauth?code=wrong&state=${url.queryParameters['state']}',
      'Signing in did not complete. Try again.',
    ),
    (
      'answering nonsense',
      (_) async => 'eu.galette:/oauth?code=%FF',
      'Access to your account was not granted.',
    ),
    (
      'failing unexpectedly',
      (_) => throw StateError('unexpected'),
      'Signing in did not complete. Try again.',
    ),
  ]) {
    testWidgets('does not sign in with a browser $name', (tester) async {
      await start(tester, browser: browser);
      await signIn(tester);
      expect(find.text('Connect to Galette'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      if (message != null) {
        expect(find.text(message), findsOneWidget);
      }
      expect(store.value, isNull);
      expect(store.attempt, isNull);
    });
  }

  group('closed by the system while the browser is open', () {
    late String answer;
    late List<String> answers;

    /// Open the browser, then forget everything but what is stored.
    Future<void> interrupt() async {
      final opened = Completer<void>();
      final session = Session(
        store: store,
        client: MockClient(instance.call),
        browser: (url) async {
          answer = await instance.browser(url);
          opened.complete();
          return Completer<String>().future;
        },
      );
      unawaited(session.signInWithBrowser(Uri.parse('https://example.org')));
      await opened.future;
      expect(store.attempt, isNotNull);
      answers = [answer];
    }

    Future<void> restart(WidgetTester tester) async {
      final session = Session(
        store: store,
        client: MockClient(instance.call),
        browser: instance.browser,
        lateAnswer: () async => answers.isEmpty ? null : answers.removeLast(),
      );
      addTearDown(session.dispose);
      await session.restore();
      await tester.pumpWidget(await galetteApp(session));
      await tester.pumpAndSettle();
    }

    testWidgets('finishes signing in', (tester) async {
      await interrupt();
      await restart(tester);
      expect(find.text('Zoé'), findsOneWidget);
      expect(store.value!.refreshToken, 'refresh_new');
      expect(store.attempt, isNull);
    });

    testWidgets('finishes when the answer comes after the screen', (
      tester,
    ) async {
      await interrupt();
      answers.clear();
      await restart(tester);
      // the address does not have to be typed again
      expect(find.text('https://example.org'), findsOneWidget);

      answers.add(answer);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Zoé'), findsOneWidget);
    });

    testWidgets('refuses the answer to something else', (tester) async {
      await interrupt();
      answers = ['eu.galette:/oauth?code=the-code&state=other'];
      await restart(tester);
      expect(
        find.text('Access to your account was not granted.'),
        findsOneWidget,
      );
      expect(store.value, isNull);
      expect(store.attempt, isNull);
    });

    testWidgets('forgets an old attempt', (tester) async {
      await interrupt();
      store.attempt!['date'] = DateTime.now()
          .subtract(const Duration(minutes: 31))
          .toIso8601String();
      await restart(tester);
      expect(find.text('Connect to Galette'), findsOneWidget);
      expect(store.value, isNull);
      expect(store.attempt, isNull);
    });

    testWidgets('only uses an attempt once', (tester) async {
      await interrupt();
      store.attempt = null;
      await restart(tester);
      expect(find.text('Connect to Galette'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(store.value, isNull);
    });
  });

  testWidgets('does not open the browser when OAuth is not available', (
    tester,
  ) async {
    final session = Session(
      store: store,
      client: MockClient((_) async => http.Response('', 404)),
      browser: (_) => fail('no browser expected'),
    );
    addTearDown(session.dispose);
    await session.restore();
    await tester.pumpWidget(await galetteApp(session));
    await tester.pumpAndSettle();
    await signIn(tester);
    expect(find.textContaining('is not available at'), findsOneWidget);
  });

  group('while the API is disabled', () {
    final message = find.text('The API is disabled on this Galette instance.');

    testWidgets('does not open the browser', (tester) async {
      instance.disabled = true;
      await start(tester, browser: (_) => fail('no browser expected'));
      await signIn(tester);
      expect(message, findsOneWidget);
      expect(store.value, isNull);
    });

    testWidgets('does not finish signing in', (tester) async {
      await start(
        tester,
        browser: (url) async {
          final answer = await instance.browser(url);
          instance.disabled = true;
          return answer;
        },
      );
      await signIn(tester);
      expect(message, findsOneWidget);
      expect(store.value, isNull);
    });

    testWidgets('keeps an access that cannot be renewed', (tester) async {
      instance.disabled = true;
      store
        ..value = oauthCredentials
        ..member = (
          member: Member.fromJson({'id': 1, 'surname': 'Zoé'}),
          date: DateTime(2026),
        );
      await start(tester);
      expect(message, findsOneWidget);
      expect(find.text('Zoé'), findsOneWidget);
      expect(store.value!.refreshToken, 'refresh_old');

      instance.disabled = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(message, findsNothing);
      expect(store.value!.refreshToken, 'refresh_renewed');
    });
  });

  testWidgets('finds the instance from the address of a page', (tester) async {
    final asked = <String>[];
    final session = Session(
      store: store,
      client: MockClient((request) async {
        final path = request.url.path;
        if (!path.startsWith('/galette/oauth/') &&
            !path.startsWith('/galette/api/')) {
          asked.add(path);
          return http.Response('', 404);
        }
        return instance(
          http.Request(
              request.method,
              request.url.replace(path: path.substring('/galette'.length)),
            )
            ..headers.addAll(request.headers)
            ..bodyBytes = request.bodyBytes,
        );
      }),
      browser: (url) {
        expect(url.path, '/galette/oauth/authorize');
        instance.challenge = url.queryParameters['code_challenge'];
        return agree(url);
      },
    );
    addTearDown(session.dispose);
    await session.signInWithBrowser(
      Uri.parse('https://example.org/galette/member/1'),
    );
    expect(asked, [
      '/galette/member/1/oauth/token',
      '/galette/member/oauth/token',
    ]);
    expect(store.value!.baseUrl.toString(), 'https://example.org/galette');
  });

  test('looks for the instance up to the root of the site', () async {
    final session = Session(
      store: store,
      client: MockClient(instance.call),
      browser: instance.browser,
    );
    addTearDown(session.dispose);
    await session.signInWithBrowser(Uri.parse('https://example.org/login'));
    expect(store.value!.baseUrl.toString(), 'https://example.org');
  });

  test('keeps the access renewed while signing in', () async {
    final session = Session(store: store, client: MockClient(instance.call));
    addTearDown(session.dispose);
    await session.signIn(oauthCredentials);
    expect(store.value!.refreshToken, 'refresh_renewed');
  });

  test('gives up an access that cannot be stored', () async {
    store.failing = true;
    final session = Session(
      store: store,
      client: MockClient(instance.call),
      browser: instance.browser,
    );
    addTearDown(session.dispose);
    await expectLater(
      session.signInWithBrowser(Uri.parse('https://example.org')),
      throwsA(isA<StorageException>()),
    );
    await pumpEventQueue();
    expect(instance.revoked, ['refresh_new']);
  });

  test('does not keep the card of someone else', () async {
    store
      ..member = (
        member: Member.fromJson({'id': 2, 'surname': 'Ana'}),
        date: DateTime(2026),
      )
      ..memberFailing = true;
    final session = Session(
      store: store,
      client: MockClient(instance.call),
      browser: instance.browser,
    );
    addTearDown(session.dispose);
    await session.signInWithBrowser(Uri.parse('https://example.org'));
    expect(session.member!.displayName, 'Zoé');
    expect(store.member, isNull);
  });

  test('stays signed in when signing out twice fails', () async {
    store.value = oauthCredentials;
    final session = Session(store: store, client: MockClient(instance.call));
    addTearDown(session.dispose);
    await session.restore();

    store.failing = true;
    final first = expectLater(
      session.signOut(),
      throwsA(isA<StorageException>()),
    );
    store.failing = false;
    await session.signOut();
    await first;
    expect(session.api, isNotNull);
    expect(store.value, isNotNull);
  });

  test('keeps an access renewed too slowly', () async {
    final slow = Completer<void>();
    final api = GaletteApi(
      MockClient((request) async {
        final response = await instance(request);
        if (request.url.path == '/oauth/token') {
          await slow.future;
        }
        return response;
      }),
      oauthCredentials,
      timeout: const Duration(milliseconds: 10),
      onRefreshed: store.write,
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(
        api.getMe(),
        throwsA(
          isA<ApiException>().having((e) => e.error, 'error', ApiError.network),
        ),
      );
    }
    slow.complete();
    await pumpEventQueue();
    expect(store.value!.refreshToken, 'refresh_renewed');
    expect((await api.getMe()).displayName, 'Zoé');
    expect(instance.refreshes, 1);
  });

  testWidgets('renews an expired access, and keeps it', (tester) async {
    store.value = oauthCredentials;
    await start(tester);
    expect(find.text('Zoé'), findsOneWidget);
    expect(store.value!.token, 'gal_renewed');
    expect(store.value!.refreshToken, 'refresh_renewed');
  });

  testWidgets('asks to sign in again when the renewal is refused', (
    tester,
  ) async {
    store.value = Credentials(
      baseUrl: oauthCredentials.baseUrl,
      token: 'gal_old',
      refreshToken: 'refresh_revoked',
    );
    await start(tester);
    expect(find.text('Sign in again'), findsOneWidget);
    expect(instance.refreshes, 1);
  });

  test('concurrent requests renew the access once', () async {
    final api = GaletteApi(MockClient(instance.call), oauthCredentials);
    await Future.wait([api.getMe(), api.getMe(), api.getMe()]);
    expect(instance.refreshes, 1);
    expect(api.credentials.token, 'gal_renewed');
  });

  test('does not store renewed credentials after signing out', () async {
    store.value = oauthCredentials;
    final session = Session(
      store: store,
      client: MockClient(instance.call),
      browser: instance.browser,
    );
    addTearDown(session.dispose);
    await session.restore();
    final loading = session.api!.getMe();
    await session.signOut();
    await loading;
    expect(store.value, isNull);
  });

  test('every attempt is different', () {
    final url = Uri.parse('https://example.org/galette');
    final first = AuthorizationAttempt(url).url;
    final second = AuthorizationAttempt(url).url;
    expect(first.path, '/galette/oauth/authorize');
    for (final name in ['state', 'code_challenge']) {
      expect(first.queryParameters[name], hasLength(43));
      expect(first.queryParameters[name], isNot(second.queryParameters[name]));
    }
  });
}
