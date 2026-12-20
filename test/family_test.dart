import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/galette_api.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'members_test.dart' show page, someone;

/// Opens the profile; [children] answers for the family.
Future<void> start(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) children,
) async {
  final session = Session(
    store: MemoryStore(credentials),
    client: MockClient(
      (request) async => switch (request.url.path) {
        '/api/v1/me' => meResponse({'surname': 'Zoé'}),
        '/api/v1/me/children' => await children(request),
        '/api/v1/members' => http.Response('{}', 403),
        '/oauth/revoke' => http.Response('', 200),
        _ => http.Response('{}', 400),
      },
    ),
  );
  addTearDown(session.dispose);
  await session.restore();
  await tester.pumpWidget(await galetteApp(session));
  await tester.pumpAndSettle();
}

Future<void> refresh(WidgetTester tester) async {
  await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
  await tester.pumpAndSettle();
}

void main() {
  test('asks for a page of children', () async {
    late Uri asked;
    final api = GaletteApi(
      MockClient((request) async {
        asked = request.url;
        return page([someone(7)], total: 60);
      }),
      credentials,
    );
    final answer = await api.getChildren(page: 2);
    expect(answer.total, 60);
    expect(answer.members.single.sortedName, 'Name7 Ann');
    expect(asked.path, '/api/v1/me/children');
    expect(asked.queryParameters, {'per_page': '50', 'page': '2'});
  });

  testWidgets('shows the family, then the card of a child', (tester) async {
    await start(tester, (_) async => page([someone(1), someone(2)]));
    expect(find.text('My family'), findsOneWidget);
    expect(find.text('Active member · Membership expired'), findsNWidgets(2));

    await tester.ensureVisible(find.text('Name2 Ann'));
    await tester.tap(find.text('Name2 Ann'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Child 2 of 2'), findsOneWidget);
    expect(find.text('Ann Name2'), findsOneWidget);
    expect(find.text('My contributions'), findsNothing);

    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Ann Name1'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Zoé'), findsOneWidget);
  });

  for (final (name, answer) in [
    ('without children', () => page([])),
    // older instances do not know the endpoint
    ('on an older instance', () => http.Response('{}', 404)),
    ('when the family is not received', () => http.Response('{}', 500)),
  ]) {
    testWidgets('leaves the family out $name', (tester) async {
      await start(tester, (_) async => answer());
      expect(find.text('Zoé'), findsOneWidget);
      expect(find.text('My family'), findsNothing);
    });
  }

  testWidgets('follows the family along with the card', (tester) async {
    var children = [someone(1)];
    var fails = false;
    await start(
      tester,
      (_) async => fails ? http.Response('{}', 500) : page(children),
    );
    expect(find.text('Name1 Ann'), findsOneWidget);

    children = [someone(1), someone(2)];
    await refresh(tester);
    expect(find.text('Name2 Ann'), findsOneWidget);

    // a failure keeps what was received
    fails = true;
    await refresh(tester);
    expect(find.text('Name2 Ann'), findsOneWidget);

    fails = false;
    children = [];
    await refresh(tester);
    expect(find.text('My family'), findsNothing);
  });
}
