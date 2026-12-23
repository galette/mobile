import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:galette/l10n/app_localizations.dart';
import 'package:galette/session/device_auth.dart';
import 'package:galette/session/session.dart';
import 'package:galette/theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'contributions_test.dart' show donation, fee;
import 'helpers.dart';
import 'members_test.dart' show page, someone;

final _me = {
  'surname': 'Marie-Antoinette',
  'name': 'de la Rochefoucauld-Montmorency',
  'status': {'id': 4, 'label': 'Active member'},
  'active': false,
  'number': '2026-0042',
  'email': 'marie-antoinette.de-la-rochefoucauld@example.org',
  'phone': '01 23 45 67 89',
  'due_date': '2020-01-31',
};

/// Reaches a screen of the application, from the first one.
typedef _Path = Future<void> Function(WidgetTester tester, _Device device);

class _Device {
  _Device(this.l10n);

  final AppLocalizations l10n;
  bool signedIn = true;
  bool locked = false;
  bool online = true;

  /// When set, Galette does not answer until completed.
  Completer<void>? answer;

  Future<void> start(WidgetTester tester) async {
    final session = Session(
      store: MemoryStore(signedIn ? credentials : null),
      client: MockClient((request) async {
        await answer?.future;
        return !online
            ? throw http.ClientException('offline')
            : switch (request.url.path) {
                '/api/v1/me' => meResponse(_me),
                '/api/v1/me/children' => page([someone(8), someone(9)]),
                '/api/v1/members' => page([
                  for (var i = 1; i < 13; i++) someone(i),
                ]),
                '/api/v1/contributions' => page([fee, donation]),
                _ => http.Response('{}', 400),
              };
      }),
      browser: agree,
    );
    addTearDown(session.dispose);
    await session.restore();
    await tester.pumpWidget(
      await galetteApp(
        session,
        settingsStore: MemorySettingsStore(lock: locked),
        auth: FakeDeviceAuth()..outcome = AuthOutcome.unavailable,
      ),
    );
    // what is loading never settles
    if (answer == null) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await scrollAndTap(tester, finder);
  await tester.pumpAndSettle();
}

final _screens = <String, _Path>{
  'sign-in': (tester, device) async {
    device.signedIn = false;
    await device.start(tester);
    await _tap(tester, find.text(device.l10n.signIn));
    expect(find.text(device.l10n.fieldRequired), findsOneWidget);
  },
  'failed sign-in': (tester, device) async {
    device
      ..signedIn = false
      ..online = false;
    await device.start(tester);
    await tester.enterText(find.byKey(const Key('url')), 'example.org');
    await _tap(tester, find.text(device.l10n.signIn));
    expect(find.text(device.l10n.loginTitle), findsOneWidget);
  },
  'lock': (tester, device) async {
    device.locked = true;
    await device.start(tester);
    expect(find.text(device.l10n.unlockUnavailable), findsOneWidget);
  },
  'profile': (tester, device) async {
    await device.start(tester);
    expect(find.text(device.l10n.myProfile), findsOneWidget);
  },
  'error': (tester, device) async {
    device.online = false;
    await device.start(tester);
    expect(find.text(device.l10n.retry), findsOneWidget);
  },
  'contributions': (tester, device) async {
    await device.start(tester);
    await tester.scrollUntilVisible(
      find.text(device.l10n.myContributions),
      100,
    );
    await _tap(tester, find.text(device.l10n.myContributions));
    expect(find.text(device.l10n.kindMembership), findsOneWidget);
  },
  'members': (tester, device) async {
    await device.start(tester);
    await _tap(tester, find.byTooltip(device.l10n.members));
    await tester.enterText(find.byType(TextField), 'Name');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Name1 Ann'), findsOneWidget);
  },
  'member': (tester, device) async {
    await device.start(tester);
    await _tap(tester, find.byTooltip(device.l10n.members));
    await tester.scrollUntilVisible(
      find.text('Name2 Ann'),
      50,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(tester, find.text('Name2 Ann'));
    expect(find.text('2 / 12'), findsOneWidget);
  },
  'settings': (tester, device) async {
    await device.start(tester);
    await _tap(tester, find.byTooltip(device.l10n.settings));
    expect(find.text(device.l10n.sectionAppearance), findsOneWidget);
  },
};

/// Runs [check] on the whole screen, one part after the other.
Future<void> _throughout(
  WidgetTester tester,
  Future<void> Function() check,
) async {
  await check();
  final scrollables = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );
  if (scrollables.evaluate().isEmpty) {
    return;
  }
  final position = tester
      .state<ScrollableState>(scrollables.hitTestable().last)
      .position;
  while (position.pixels < position.maxScrollExtent) {
    position.jumpTo(
      min(
        position.pixels + position.viewportDimension / 2,
        position.maxScrollExtent,
      ),
    );
    await tester.pumpAndSettle();
    await check();
  }
}

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  for (final MapEntry(key: name, value: open) in _screens.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('$name: meets the guidelines (${brightness.name})', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);

        await open(tester, _Device(lookupAppLocalizations(const Locale('en'))));
        await _throughout(tester, () async {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        });
        semantics.dispose();
      });
    }

    testWidgets('$name: fits a small screen with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..localesTestValue = [const Locale('fr')];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await open(tester, _Device(lookupAppLocalizations(const Locale('fr'))));
      await _throughout(
        tester,
        () async => expect(tester.takeException(), isNull),
      );
    });
  }

  Matcher announced(String label) =>
      isSemantics(label: label, isLiveRegion: true);

  testWidgets('announces the loading, then its failure', (tester) async {
    final semantics = tester.ensureSemantics();
    final device = _Device(lookupAppLocalizations(const Locale('en')))
      ..online = false
      ..answer = Completer();
    await device.start(tester);
    expect(
      tester.getSemantics(find.byType(CircularProgressIndicator)),
      announced('Loading'),
    );

    device.answer!.complete();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading'), findsNothing);
    final error = device.l10n.errorNetwork;
    expect(tester.getSemantics(find.text(error)), announced(error));
    expect(
      tester.getSemantics(find.text('Retry')),
      isSemantics(label: 'Retry', isButton: true, isLiveRegion: false),
    );
    semantics.dispose();
  });

  testWidgets('says that signing in is under way', (tester) async {
    final semantics = tester.ensureSemantics();
    final device = _Device(lookupAppLocalizations(const Locale('en')))
      ..signedIn = false;
    await device.start(tester);
    device.answer = Completer();
    await tester.enterText(find.byKey(const Key('url')), 'example.org');
    await scrollAndTap(tester, find.text('Sign in'));
    await tester.pump();
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);

    device.answer!.complete();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading'), findsNothing);
    semantics.dispose();
  });

  // the guideline leaves out the texts read together with others
  for (final brightness in Brightness.values) {
    test('has readable colors (${brightness.name})', () {
      final colors = galetteTheme(brightness).colorScheme;
      final card = galetteTheme(brightness).cardTheme.color!;
      for (final (what, text, background) in [
        ('text', colors.onSurface, colors.surface),
        ('text on a card', colors.onSurface, card),
        ('label', colors.onSurfaceVariant, colors.surface),
        ('label on a card', colors.onSurfaceVariant, card),
        ('link on a card', colors.primary, card),
        ('error', colors.error, colors.surface),
        ('error on a card', colors.error, card),
        ('error card', colors.onErrorContainer, colors.errorContainer),
      ]) {
        expect(
          _contrast(text, background),
          greaterThanOrEqualTo(4.5),
          reason: what,
        );
      }
    });
  }
}
