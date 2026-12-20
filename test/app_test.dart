import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/member.dart';
import 'package:galette/session/credentials_store.dart';
import 'package:galette/session/session.dart';
import 'package:galette/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> start(
  WidgetTester tester,
  MemoryStore store,
  MockClientHandler handler, {
  SettingsStore? settingsStore,
  FakeDeviceAuth? auth,
  DateTime Function() now = DateTime.now,
}) async {
  final session = Session(
    store: store,
    client: MockClient(
      (request) async => switch (request.url.path) {
        '/oauth/token' =>
          request.bodyFields['code'] == null
              ? http.Response('{}', 400)
              : tokenResponse('new'),
        '/oauth/revoke' => http.Response('', 200),
        _ => await handler(request),
      },
    ),
    browser: agree,
  );
  addTearDown(session.dispose);
  await session.restore();
  await tester.pumpWidget(
    await galetteApp(
      session,
      settingsStore: settingsStore,
      auth: auth,
      now: now,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester, {String url = 'example.org'}) async {
  await tester.enterText(find.byKey(const Key('url')), url);
  await scrollAndTap(tester, find.text('Sign in'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signs in, shows the profile, signs out', (tester) async {
    final store = MemoryStore();
    await start(
      tester,
      store,
      (_) async => meResponse({
        'surname': 'Zoé',
        'name': 'Durand',
        'email': 'zoe@example.org',
        'due_date': '2020-01-31',
      }),
    );
    expect(find.text('Connect to Galette'), findsOneWidget);

    await signIn(tester);

    expect(find.text('Zoé Durand'), findsOneWidget);
    expect(find.text('zoe@example.org'), findsOneWidget);
    expect(find.text('Membership expired'), findsOneWidget);
    expect(find.text('Expired since'), findsOneWidget);
    expect(find.text('January 31, 2020'), findsOneWidget);
    expect(find.text('Phone'), findsNothing);
    expect(store.value!.token, 'gal_new');
    expect(store.value!.baseUrl.toString(), 'https://example.org');

    await signOut(tester);
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(store.value, isNull);
  });

  testWidgets('refuses an empty form', (tester) async {
    await start(tester, MemoryStore(), (_) => fail('no request expected'));
    await scrollAndTap(tester, find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsOneWidget);
  });

  testWidgets('does not keep a refused token', (tester) async {
    final store = MemoryStore();
    await start(tester, store, (_) async => http.Response('{}', 401));
    await signIn(tester);
    expect(
      find.text('Signing in did not complete. Try again.'),
      findsOneWidget,
    );
    expect(store.value, isNull);
  });

  testWidgets('reports a storage failure', (tester) async {
    final store = MemoryStore();
    await start(tester, store, (_) async => meResponse({}));
    store.failing = true;
    await signIn(tester);
    expect(
      find.text('Unable to access the secure storage of this device.'),
      findsOneWidget,
    );
  });

  testWidgets('asks to sign in when the storage is unreadable', (tester) async {
    await start(
      tester,
      MemoryStore(credentials)..failing = true,
      (_) => fail('no request expected'),
    );
    expect(find.text('Connect to Galette'), findsOneWidget);
  });

  testWidgets('restores the session, and retries after an error', (
    tester,
  ) async {
    var online = false;
    await start(
      tester,
      MemoryStore(credentials),
      (_) async => online
          ? meResponse({'surname': 'Zoé'})
          : throw http.ClientException('offline'),
    );
    expect(find.textContaining('Unable to reach'), findsOneWidget);

    online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Zoé'), findsOneWidget);
    expect(find.textContaining('Unable to reach'), findsNothing);
  });

  testWidgets('asks to sign in again when the token is refused', (
    tester,
  ) async {
    final store = MemoryStore(credentials);
    await start(tester, store, (_) async => http.Response('{}', 401));
    expect(find.text('Retry'), findsNothing);

    await tester.tap(find.text('Sign in again'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(store.value, isNull);
  });

  StoredMember storedMember() => (
    member: Member.fromJson({
      'id': 1,
      'surname': 'Zoé',
      'due_date': '2020-01-31',
    }),
    date: DateTime(2026, 12, 20, 9, 30),
  );

  testWidgets('shows the last card received when offline', (tester) async {
    var online = false;
    final store = MemoryStore(credentials, storedMember());
    await start(
      tester,
      store,
      (_) async => online
          ? meResponse({'surname': 'Zoé', 'due_free': true})
          : throw http.ClientException('offline'),
    );
    expect(find.text('Zoé'), findsOneWidget);
    expect(find.text('Membership expired'), findsOneWidget);
    expect(
      find.textContaining('received on December 20, 2026 at 9:30'),
      findsOneWidget,
    );
    expect(find.textContaining('showing local data'), findsOneWidget);

    online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Exempt from membership fees'), findsOneWidget);
    expect(find.textContaining('showing local data'), findsNothing);
    expect(find.textContaining('December 20, 2026 at 9:30'), findsNothing);
    expect(store.member!.member.toJson()['due_free'], isTrue);
  });

  testWidgets('asks for an old card again when coming back', (tester) async {
    var requests = 0;
    await start(tester, MemoryStore(credentials, storedMember()), (
      request,
    ) async {
      if (!request.url.path.endsWith('/me')) {
        return http.Response('{}', 403);
      }
      requests++;
      return requests == 1
          ? throw http.ClientException('offline')
          : meResponse({'surname': 'Zoé', 'due_free': true});
    });
    expect(find.text('Membership expired'), findsOneWidget);

    Future<void> comeBack() async {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    await comeBack();
    expect(find.text('Exempt from membership fees'), findsOneWidget);
    expect(requests, 2);

    await comeBack();
    expect(requests, 2, reason: 'just received');
  });

  for (final status in [401, 403]) {
    testWidgets('drops the card once the access is withdrawn ($status)', (
      tester,
    ) async {
      final store = MemoryStore(credentials, storedMember());
      await start(tester, store, (_) async => http.Response('{}', status));
      expect(find.text('Zoé'), findsNothing);
      expect(store.member, isNull);
    });
  }

  testWidgets('keeps the card while the API is disabled', (tester) async {
    var enabled = false;
    final store = MemoryStore(credentials, storedMember());
    await start(
      tester,
      store,
      (_) async =>
          enabled ? meResponse({'surname': 'Zoé'}) : disabledResponse(),
    );
    final message = find.text('The API is disabled on this Galette instance.');
    expect(message, findsOneWidget);
    final card = find.ancestor(of: message, matching: find.byType(Card));
    expect(tester.widget<Card>(card).color, isNull, reason: 'not an error');
    expect(find.text('Zoé'), findsOneWidget);
    expect(find.textContaining('December 20, 2026 at 9:30'), findsOneWidget);
    expect(find.text('Sign in again'), findsNothing);
    expect(store.member, isNotNull);
    expect(store.value, isNotNull);

    enabled = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(message, findsNothing);
    expect(find.textContaining('December 20, 2026 at 9:30'), findsNothing);
  });

  testWidgets('tells when the API is disabled without a card', (tester) async {
    final store = MemoryStore(credentials);
    await start(tester, store, (_) async => disabledResponse());
    expect(
      find.text('The API is disabled on this Galette instance.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(store.value, isNotNull);
  });

  testWidgets('asks for the card once at a time', (tester) async {
    var requests = 0;
    final answer = Completer<http.Response>();
    await start(tester, MemoryStore(credentials, storedMember()), (_) {
      requests++;
      return answer.future;
    });
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(requests, 1);

    answer.complete(meResponse({'surname': 'Zoé', 'due_free': true}));
    await tester.pumpAndSettle();
    expect(find.text('Exempt from membership fees'), findsOneWidget);
  });

  testWidgets('keeps nothing received after signing out', (tester) async {
    final answer = Completer<http.Response>();
    final store = MemoryStore(credentials, storedMember());
    await start(tester, store, (_) => answer.future);
    expect(find.text('Zoé'), findsOneWidget);

    await signOut(tester);
    expect(store.member, isNull);

    answer.complete(meResponse({'surname': 'Zoé'}));
    await tester.pumpAndSettle();
    expect(store.member, isNull);
    expect(find.text('Connect to Galette'), findsOneWidget);
  });

  testWidgets('is translated', (tester) async {
    tester.platformDispatcher.localesTestValue = [const Locale('fr', 'BE')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await start(
      tester,
      MemoryStore(credentials),
      (_) async => meResponse({'due_date': '2020-01-31'}),
    );
    expect(find.text('Ma fiche'), findsOneWidget);
    expect(find.text('Cotisation expirée'), findsOneWidget);
    expect(find.text('31 janvier 2020'), findsOneWidget);
  });

  testWidgets('fits a small screen with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final store = MemoryStore(credentials);
    await start(
      tester,
      store,
      (_) async => meResponse({
        'surname': 'Marie-Antoinette',
        'name': 'de la Rochefoucauld-Montmorency',
        'status': {'id': 1, 'label': 'Active member'},
        'active': false,
        'email': 'marie-antoinette.de-la-rochefoucauld@example.org',
        'due_date': '2020-01-31',
      }),
    );
    expect(find.text('Inactive account'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await signOut(tester);
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).last)).brightness;

  testWidgets('changes the theme, and keeps it', (tester) async {
    final settings = MemorySettingsStore();
    Future<void> launch() => start(
      tester,
      MemoryStore(credentials),
      (_) async => meResponse({'surname': 'Zoé'}),
      settingsStore: settings,
    );
    await launch();
    expect(brightness(tester), Brightness.light);

    await openSettings(tester);
    expect(find.text('https://galette.example.org'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.dark);
    expect(settings.theme, 'dark');

    await tester.pumpWidget(const SizedBox());
    await launch();
    expect(find.text('My profile'), findsOneWidget);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('follows the device unless told otherwise', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(tester, MemoryStore(), (_) => fail('no request expected'));
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('changes the theme without a working storage', (tester) async {
    await start(
      tester,
      MemoryStore(credentials),
      (_) async => meResponse({}),
      settingsStore: MemorySettingsStore()..failing = true,
    );
    await openSettings(tester);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stays on the settings when signing out fails', (tester) async {
    final store = MemoryStore(credentials);
    await start(tester, store, (_) async => meResponse({}));
    store.failing = true;
    await signOut(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(
      find.text('Unable to access the secure storage of this device.'),
      findsOneWidget,
    );
  });

  testWidgets('limits the buttons to their own row', (tester) async {
    final semantics = tester.ensureSemantics();
    await start(tester, MemoryStore(credentials), (_) async => meResponse({}));
    await openSettings(tester);
    await tester.scrollUntilVisible(find.text('Sign out'), 100);
    await tester.ensureVisible(find.widgetWithText(ListTile, 'Sign out'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('Sign out')).rect.height,
      tester.getSize(find.widgetWithText(ListTile, 'Sign out')).height,
    );
    semantics.dispose();
  });

  testWidgets('shows the licenses', (tester) async {
    await start(tester, MemoryStore(credentials), (_) async => meResponse({}));
    await openSettings(tester);
    await tester.scrollUntilVisible(find.text('Licenses'), 100);
    await scrollAndTap(tester, find.text('Licenses'));
    await tester.pumpAndSettle();
    expect(find.textContaining('GNU General Public License'), findsWidgets);
  });

  test('shows the version of the package', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains(
        RegExp('^version: ${RegExp.escape(appVersion)}\\+', multiLine: true),
      ),
    );
  });
}
