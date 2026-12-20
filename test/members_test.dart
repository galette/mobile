import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/galette_api.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Map<String, dynamic> someone(int id, {String? name}) => {
  'id': id,
  'parent': null,
  'name': name ?? 'Name$id',
  'surname': 'Ann',
  'status': {'id': 4, 'label': 'Active member'},
  'due_date': '2020-01-31',
  'email': 'ann$id@example.org',
};

http.Response page(List<Map<String, dynamic>> data, {int? total}) =>
    http.Response(
      jsonEncode({
        'data': data,
        'meta': {'total': total ?? data.length, 'page': 1, 'per_page': 50},
      }),
      200,
    );

bool isCheck(http.Request request) =>
    request.url.queryParameters['per_page'] == '1';

/// Opens the profile; [members] only answers to the screen of the members.
Future<MemoryStore> start(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) members, {
  http.Response Function()? check,
}) async {
  final store = MemoryStore(credentials);
  final session = Session(
    store: store,
    client: MockClient(
      (request) async => switch (request.url.path) {
        '/api/v1/me' => meResponse({'surname': 'Zoé'}),
        '/api/v1/members' when isCheck(request) =>
          check?.call() ?? page([someone(1)], total: 55),
        '/api/v1/members' => await members(request),
        '/oauth/revoke' => http.Response('', 200),
        _ => http.Response('{}', 400),
      },
    ),
  );
  addTearDown(session.dispose);
  await session.restore();
  await tester.pumpWidget(await galetteApp(session));
  await tester.pumpAndSettle();
  return store;
}

Future<MemoryStore> open(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) members,
) async {
  final store = await start(tester, members);
  await tester.tap(find.byTooltip('Members'));
  await tester.pumpAndSettle();
  return store;
}

Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

void main() {
  test('asks for a page of members', () async {
    late Uri asked;
    final api = GaletteApi(
      MockClient((request) async {
        asked = request.url;
        return page([someone(7)], total: 80);
      }),
      credentials,
    );
    final answer = await api.getMembers(search: 'du & co', page: 2);
    expect(answer.total, 80);
    expect(answer.members.single.sortedName, 'Name7 Ann');
    expect(asked.queryParameters, {
      'q': 'du & co',
      'per_page': '50',
      'page': '2',
    });
  });

  test('refuses an unexpected answer', () {
    for (final body in ['{}', '{"data": [{}], "meta": {"total": 1}}']) {
      final api = GaletteApi(
        MockClient((_) async => http.Response(body, 200)),
        credentials,
      );
      expect(
        api.getMembers(),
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

  testWidgets('is not offered to simple members', (tester) async {
    await start(
      tester,
      (_) => fail('no request expected'),
      check: () => http.Response('{}', 403),
    );
    expect(find.text('Zoé'), findsOneWidget);
    expect(find.byTooltip('Members'), findsNothing);
  });

  testWidgets('is withdrawn along with the rights', (tester) async {
    var status = 200;
    await start(
      tester,
      (_) => fail('no request expected'),
      check: () =>
          status == 200 ? page([someone(1)]) : http.Response('{}', status),
    );
    Future<void> refresh() async {
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
    }

    // a failure says nothing about the rights
    status = 500;
    await refresh();
    expect(find.byTooltip('Members'), findsOneWidget);
    status = 403;
    await refresh();
    expect(find.byTooltip('Members'), findsNothing);
  });

  testWidgets('shows the members, then one of them', (tester) async {
    await open(tester, (_) async => page([someone(1), someone(2)]));
    expect(find.text('2 members'), findsOneWidget);
    expect(find.text('Name1 Ann'), findsOneWidget);
    expect(find.text('Active member · Membership expired'), findsNWidgets(2));

    await tester.tap(find.text('Name2 Ann'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Member 2 of 2'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('Ann Name2'), findsOneWidget);
    expect(find.text('ann2@example.org'), findsOneWidget);
    expect(find.text('My contributions'), findsNothing);
  });

  testWidgets('goes from one member to the next', (tester) async {
    final asked = <String?>[];
    await open(tester, (request) async {
      final number = request.url.queryParameters['page'];
      asked.add(number);
      return number == '1'
          ? page([for (var i = 1; i <= 50; i++) someone(i)], total: 52)
          : page([someone(51), someone(52)], total: 52);
    });
    await tester.tap(find.text('Name1 Ann'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Member 1 of 52'), findsOneWidget);
    expect(find.byTooltip('Previous member'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.chevron_left),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Member 2 of 52'), findsOneWidget);
    expect(find.text('Ann Name2'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous member'));
    await tester.pumpAndSettle();
    expect(find.text('Ann Name1'), findsOneWidget);
    expect(asked, ['1'], reason: 'far from the end');

    // close to the end, the next members are asked for
    for (var i = 0; i < 48; i++) {
      await tester.tap(find.byTooltip('Next member'));
      await tester.pumpAndSettle();
    }
    expect(find.bySemanticsLabel('Member 49 of 52'), findsOneWidget);
    expect(asked, ['1', '2']);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Next member'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Ann Name52'), findsOneWidget);

    // back on the list, where the last member seen is
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Name52 Ann'), findsOneWidget);
    expect(tester.getRect(find.text('Name52 Ann')).top, greaterThan(0));
  });

  testWidgets('says why the next members are missing', (tester) async {
    await open(
      tester,
      (request) async => request.url.queryParameters['page'] == '1'
          ? page([someone(1), someone(2)], total: 3)
          : throw http.ClientException('offline'),
    );
    await tester.tap(find.text('Name2 Ann'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next member'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to reach'), findsOneWidget);
    expect(find.textContaining(' / '), findsNothing);
  });

  testWidgets('searches once typing stops', (tester) async {
    final asked = <String?>[];
    await open(tester, (request) async {
      final q = request.url.queryParameters['q'];
      asked.add(q);
      return q == null ? page([someone(1)]) : page([]);
    });
    await tester.enterText(find.byType(TextField), 'd');
    await tester.pump(const Duration(milliseconds: 100));
    await search(tester, 'du ');
    expect(asked, [null, 'du']);
    expect(find.text('No member found.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear the search'));
    await tester.pumpAndSettle();
    expect(asked, [null, 'du', null]);
    expect(find.text('Name1 Ann'), findsOneWidget);
  });

  testWidgets('ignores the answer to a previous search', (tester) async {
    final late = Completer<http.Response>();
    await open(
      tester,
      (request) async => switch (request.url.queryParameters['q']) {
        'old' => await late.future,
        'new' => page([someone(2, name: 'New')]),
        _ => page([someone(1)]),
      },
    );
    await tester.enterText(find.byType(TextField), 'old');
    await tester.pump(const Duration(milliseconds: 500));
    await search(tester, 'new');
    late.complete(page([someone(3, name: 'Old')]));
    await tester.pumpAndSettle();
    expect(find.text('New Ann'), findsOneWidget);
    expect(find.text('Old Ann'), findsNothing);
  });

  testWidgets('drops the list when a search fails', (tester) async {
    await open(
      tester,
      (request) async => request.url.queryParameters['q'] == null
          ? page([someone(1)])
          : throw http.ClientException('offline'),
    );
    await search(tester, 'du');
    expect(find.text('Name1 Ann'), findsNothing);
    expect(find.textContaining('Unable to reach'), findsOneWidget);
  });

  testWidgets('loads the next members while scrolling', (tester) async {
    var online = false;
    final asked = <String?>[];
    await open(tester, (request) async {
      final number = request.url.queryParameters['page'];
      asked.add(number);
      if (number == '1') {
        return page([for (var i = 1; i <= 50; i++) someone(i)], total: 52);
      }
      // one of them moved from the first page
      return online
          ? page([for (var i = 50; i <= 52; i++) someone(i)], total: 52)
          : throw http.ClientException('offline');
    });
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Retry'),
      400,
      scrollable: list,
      maxScrolls: 100,
    );
    expect(asked, ['1', '2']);

    // what is being typed does not change the list yet
    await tester.ensureVisible(find.text('Retry'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'x');
    online = true;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Name52 Ann'),
      400,
      scrollable: list,
      maxScrolls: 100,
    );
    expect(find.text('Name50 Ann'), findsOneWidget);
    expect(asked, ['1', '2', '2']);
  });

  testWidgets('only says why once the next members are refused', (
    tester,
  ) async {
    await open(
      tester,
      (request) async => request.url.queryParameters['page'] == '1'
          ? page([for (var i = 1; i <= 50; i++) someone(i)], total: 52)
          : http.Response('{}', 403),
    );
    await tester.fling(find.byType(ListView), const Offset(0, -9000), 9000);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('No member found.'), findsNothing);
    expect(find.textContaining('Name'), findsNothing);
  });

  testWidgets('forgets everyone once the access is refused', (tester) async {
    var refused = false;
    final store = await open(
      tester,
      (_) async => refused ? http.Response('{}', 401) : page([someone(1)]),
    );
    refused = true;
    await search(tester, 'du');
    expect(find.text('Name1 Ann'), findsNothing);
    expect(store.member, isNull);

    await tester.tap(find.text('Sign in again'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Galette'), findsOneWidget);
  });
}
