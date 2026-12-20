import 'package:flutter_test/flutter_test.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'members_test.dart' show page, someone;

/// Opens the application; [members] answers for the list of members.
Future<void> start(
  WidgetTester tester,
  MemorySettingsStore settings,
  http.Response Function() members,
) async {
  final session = Session(
    store: MemoryStore(credentials),
    client: MockClient(
      (request) async => switch (request.url.path) {
        '/api/v1/me' => meResponse({'surname': 'Zoé'}),
        '/api/v1/members' => members(),
        _ => http.Response('{}', 400),
      },
    ),
  );
  addTearDown(session.dispose);
  await session.restore();
  await tester.pumpWidget(await galetteApp(session, settingsStore: settings));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens the members when chosen', (tester) async {
    await start(
      tester,
      MemorySettingsStore(start: 'members'),
      () => page([someone(1)]),
    );
    expect(find.text('Name1 Ann'), findsOneWidget);

    // the card is still there, and the members are not shown again
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Zoé'), findsOneWidget);
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Name1 Ann'), findsNothing);
  });

  for (final (name, answer) in [
    ('to simple members', () => http.Response('{}', 403)),
    // the card may be needed offline
    ('without an answer', () => http.Response('{}', 500)),
  ]) {
    testWidgets('shows the card $name', (tester) async {
      await start(tester, MemorySettingsStore(start: 'members'), answer);
      expect(find.text('Zoé'), findsOneWidget);
      expect(find.text('Name1 Ann'), findsNothing);
    });
  }

  testWidgets('is chosen in the settings', (tester) async {
    final settings = MemorySettingsStore();
    await start(tester, settings, () => page([someone(1)]));
    expect(find.text('Zoé'), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(settings.start, 'members');
  });

  testWidgets('is not offered to simple members', (tester) async {
    await start(tester, MemorySettingsStore(), () => http.Response('{}', 403));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Start screen'), findsNothing);
    expect(find.text('Appearance'), findsOneWidget);
  });
}
