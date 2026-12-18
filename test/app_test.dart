import 'package:flutter_test/flutter_test.dart';
import 'package:galette/app.dart';
import 'package:galette/session/browser.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> start(
  WidgetTester tester,
  MemoryStore store,
  MockClientHandler handler, {
  Browser? browser,
}) async {
  final session = Session(
    store: store,
    client: MockClient(handler),
    browser: browser ?? (_) => fail('no browser expected'),
  );
  addTearDown(session.dispose);
  await session.restore();
  await tester.pumpWidget(GaletteApp(session: session));
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester, {String url = 'example.org'}) async {
  await tester.enterText(find.byKey(const Key('url')), url);
  await tester.tap(find.text('Use an API token'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('token')), ' gal_typed ');
  await tester.tap(find.text('Sign in'));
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
    expect(
      find.text('Membership expired since January 31, 2020'),
      findsOneWidget,
    );
    expect(find.text('Phone'), findsNothing);
    expect(store.value!.token, 'gal_typed');
    expect(store.value!.baseUrl.toString(), 'https://example.org');

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(store.value, isNull);
  });

  testWidgets('refuses an empty form', (tester) async {
    await start(tester, MemoryStore(), (_) => fail('no request expected'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsOneWidget);
    await tester.tap(find.text('Use an API token'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsNWidgets(2));
  });

  testWidgets('does not keep a refused token', (tester) async {
    final store = MemoryStore();
    await start(tester, store, (_) async => http.Response('{}', 401));
    await signIn(tester);
    expect(
      find.text('Your access is invalid, has expired or has been revoked.'),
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

  testWidgets('is translated', (tester) async {
    tester.platformDispatcher.localesTestValue = [const Locale('fr', 'BE')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await start(
      tester,
      MemoryStore(credentials),
      (_) async => meResponse({'due_date': '2020-01-31'}),
    );
    expect(find.text('Ma fiche'), findsOneWidget);
    expect(
      find.text('Cotisation expirée depuis le 31 janvier 2020'),
      findsOneWidget,
    );
  });
}
