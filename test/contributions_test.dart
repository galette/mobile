import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/contribution.dart';
import 'package:galette/api/galette_api.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final fee = {
  'id': 12,
  'kind': 'membership',
  'type': {'id': 1, 'label': 'Yearly'},
  'amount': 30,
  'currency': 'EUR',
  'payment_type': {'id': 4, 'label': 'Transfer'},
  'date': '2026-01-12',
  'begin_date': '2026-01-01',
  'end_date': '2026-12-31',
  'transaction_id': null,
  'member': {'id': 1},
};

final donation = {
  ...fee,
  'id': 13,
  'kind': 'donation',
  'type': {'id': 5, 'label': 'In money'},
  'amount': 12.5,
  'currency': null,
  'payment_type': {'id': 20, 'label': 'Barter'},
  'date': '2026-02-03',
  'end_date': null,
};

http.Response page(List<Map<String, dynamic>> data, {int? total}) =>
    http.Response(
      jsonEncode({
        'data': data,
        'meta': {'total': total ?? data.length, 'page': 1, 'per_page': 100},
      }),
      200,
    );

Future<MemoryStore> open(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) contributions, {
  http.Response Function()? me,
}) async {
  final store = MemoryStore(credentials);
  final session = Session(
    store: store,
    client: MockClient(
      (request) async => switch (request.url.path) {
        '/api/v1/me' => me?.call() ?? meResponse({'surname': 'Zoé'}),
        '/api/v1/contributions' => await contributions(request),
        '/oauth/revoke' => http.Response('', 200),
        _ => http.Response('{}', 400),
      },
    ),
  );
  addTearDown(session.dispose);
  await session.restore();
  await tester.pumpWidget(await galetteApp(session));
  await tester.pumpAndSettle();
  await scrollAndTap(tester, find.text('My contributions'));
  await tester.pumpAndSettle();
  return store;
}

void main() {
  test('reads every page, for the given member only', () async {
    final asked = <Map<String, String>>[];
    final api = GaletteApi(
      MockClient((request) async {
        asked.add(request.url.queryParameters);
        return request.url.queryParameters['page'] == '1'
            ? page([fee], total: 2)
            : page([donation], total: 2);
      }),
      credentials,
    );
    final contributions = await api.getContributions(7);
    expect(contributions.map((c) => c.id), [12, 13]);
    expect(asked.map((q) => q['page']), ['1', '2']);
    expect(asked.map((q) => q['member']), everyElement('7'));
  });

  test('stops when entries are removed meanwhile', () async {
    var requests = 0;
    final api = GaletteApi(
      MockClient(
        (_) async =>
            ++requests == 1 ? page([fee], total: 2) : page([], total: 2),
      ),
      credentials,
    );
    expect(await api.getContributions(7), hasLength(1));
    expect(requests, 2);
  });

  test('refuses an unexpected answer', () {
    for (final body in ['{}', '{"data": [{}], "meta": {"total": 1}}']) {
      final api = GaletteApi(
        MockClient((_) async => http.Response(body, 200)),
        credentials,
      );
      expect(
        api.getContributions(7),
        throwsA(
          isA<ApiException>().having(
            (e) => e.error,
            'error',
            ApiError.unavailable,
          ),
        ),
      );
    }
  });

  test('copes with missing fields', () {
    final empty = Contribution.fromJson({'id': 1, 'kind': 'new'});
    expect(empty.kind, isNull);
    expect(empty.type, isNull);
    expect(empty.amount, isNull);
    expect(empty.paymentTypeId, isNull);
    expect(empty.endDate, isNull);
  });

  testWidgets('shows fees and donations', (tester) async {
    await open(tester, (_) async => page([donation, fee]));
    expect(find.text('Membership fee'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('€30.00'), findsOneWidget);
    expect(
      find.text('From January 1, 2026 to December 31, 2026'),
      findsOneWidget,
    );
    expect(find.text('Transfer · January 12, 2026'), findsOneWidget);
    expect(find.text('Donation'), findsOneWidget);
    // no currency on the instance, and a payment type of its own
    expect(find.text('12.50'), findsOneWidget);
    expect(find.text('Barter · February 3, 2026'), findsOneWidget);
  });

  testWidgets('says when there is none', (tester) async {
    await open(tester, (_) async => page([]));
    expect(find.text('No contribution recorded.'), findsOneWidget);
  });

  testWidgets('keeps the list when a refresh fails', (tester) async {
    var online = false;
    await open(
      tester,
      (_) async => online ? page([fee]) : throw http.ClientException('offline'),
    );
    expect(find.textContaining('Unable to reach'), findsOneWidget);
    expect(find.text('No contribution recorded.'), findsNothing);

    online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Membership fee'), findsOneWidget);

    online = false;
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Membership fee'), findsOneWidget);
    expect(find.textContaining('showing local data'), findsOneWidget);
  });

  testWidgets('forgets the member once the access is refused', (tester) async {
    var refused = false;
    final store = await open(
      tester,
      (_) async {
        refused = true;
        return http.Response('{}', 401);
      },
      me: () =>
          refused ? http.Response('{}', 401) : meResponse({'surname': 'Zoé'}),
    );
    expect(store.member, isNull);
    expect(find.text('Sign in again'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Zoé'), findsNothing);
    expect(find.text('Sign in again'), findsOneWidget);
  });

  testWidgets('signs in again from the list', (tester) async {
    await open(tester, (_) async => http.Response('{}', 401));
    await tester.tap(find.text('Sign in again'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(find.text('My contributions'), findsNothing);
  });

  testWidgets('keeps the card when only contributions are refused', (
    tester,
  ) async {
    final store = await open(tester, (_) async => http.Response('{}', 403));
    expect(find.text('Retry'), findsOneWidget);
    expect(store.member, isNotNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Zoé'), findsOneWidget);
  });
}
