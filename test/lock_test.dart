import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galette/screens/settings_screen.dart';
import 'package:galette/session/device_auth.dart';
import 'package:galette/session/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late FakeDeviceAuth auth;
  late MemorySettingsStore settings;
  late MemoryStore store;
  late DateTime now;

  setUp(() {
    auth = FakeDeviceAuth();
    settings = MemorySettingsStore(lock: true);
    store = MemoryStore(credentials);
    now = DateTime(2026, 12, 20, 12);
  });

  Future<void> start(WidgetTester tester) async {
    final session = Session(
      store: store,
      client: MockClient(
        (request) async => switch (request.url.path) {
          '/oauth/token' =>
            request.bodyFields['code'] == null
                ? http.Response('{}', 400)
                : tokenResponse('new'),
          '/oauth/revoke' => http.Response('', 200),
          _ => meResponse({'surname': 'Zoé', 'name': 'Durand'}),
        },
      ),
      browser: agree,
    );
    addTearDown(session.dispose);
    await session.restore();
    await tester.pumpWidget(
      await galetteApp(
        session,
        settingsStore: settings,
        auth: auth,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> leave(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  Future<void> comeBack(WidgetTester tester, Duration away) async {
    now = now.add(away);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  final lockScreen = find.text('Galette is locked');
  final member = find.text('Zoé Durand');

  testWidgets('asks nothing unless chosen', (tester) async {
    settings.lock = false;
    await start(tester);
    expect(member, findsOneWidget);
    await leave(tester);
    await comeBack(tester, const Duration(hours: 1));
    expect(member, findsOneWidget);
    expect(auth.asked, 0);
    expect(auth.hidden, false);
  });

  testWidgets('hides the member until unlocked', (tester) async {
    auth.open = Completer();
    await start(tester);
    expect(lockScreen, findsOneWidget);
    expect(member, findsNothing);
    expect(auth.hidden, true);

    auth.open!.complete();
    await tester.pumpAndSettle();
    expect(lockScreen, findsNothing);
    expect(member, findsOneWidget);
    expect(auth.asked, 1);
  });

  testWidgets('asks again only when told to, once closed', (tester) async {
    auth.outcome = AuthOutcome.cancelled;
    await start(tester);
    // what closing the question of the system does
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(lockScreen, findsOneWidget);
    expect(auth.asked, 1);

    auth.outcome = AuthOutcome.success;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(member, findsOneWidget);
  });

  testWidgets('asks again when coming back to a locked application', (
    tester,
  ) async {
    auth.outcome = AuthOutcome.cancelled;
    await start(tester);
    await leave(tester);
    auth.outcome = AuthOutcome.success;
    await comeBack(tester, const Duration(seconds: 5));
    expect(auth.asked, 2);
    expect(member, findsOneWidget);
  });

  testWidgets('does not ask twice when the question hides the application', (
    tester,
  ) async {
    auth
      ..outcome = AuthOutcome.cancelled
      ..open = Completer();
    await start(tester);
    await leave(tester);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    // the answer comes first, then the application is resumed
    auth.open!.complete();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(auth.asked, 1);
    expect(lockScreen, findsOneWidget);
  });

  for (final (name, away, locked) in [
    ('stays open after a moment', const Duration(seconds: 119), false),
    ('locks after two minutes', const Duration(minutes: 2), true),
    ('locks when the clock went back', const Duration(hours: -1), true),
  ]) {
    testWidgets(name, (tester) async {
      await start(tester);
      await openSettings(tester);
      auth.outcome = AuthOutcome.cancelled;
      await leave(tester);
      await comeBack(tester, away);
      expect(lockScreen, locked ? findsOneWidget : findsNothing);
      expect(find.text('Appearance'), locked ? findsNothing : findsOneWidget);

      if (locked) {
        auth.outcome = AuthOutcome.success;
        await tester.tap(find.text('Unlock'));
        await tester.pumpAndSettle();
        expect(find.text('Appearance'), findsOneWidget, reason: 'as left');
      }
    });
  }

  testWidgets('does not lock someone signing in', (tester) async {
    store = MemoryStore();
    await start(tester);
    expect(lockScreen, findsNothing);
    await tester.enterText(find.byKey(const Key('url')), 'example.org');
    await leave(tester);
    await comeBack(tester, const Duration(minutes: 10));
    await scrollAndTap(tester, find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(member, findsOneWidget);
    expect(auth.asked, 0);
  });

  testWidgets('only lets sign out of a device without a lock', (tester) async {
    auth.outcome = AuthOutcome.failed;
    await start(tester);
    expect(
      find.text('Unable to confirm who you are. Try again later.'),
      findsOneWidget,
    );
    expect(find.text('Sign out'), findsNothing);

    auth.outcome = AuthOutcome.unavailable;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(member, findsNothing);
    await scrollAndTap(tester, find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Galette'), findsOneWidget);
    expect(store.value, isNull);
  });

  for (final failing in [false, true]) {
    testWidgets('hides the member while signing out'
        '${failing ? ', even if it fails' : ''}', (tester) async {
      auth.outcome = AuthOutcome.unavailable;
      await start(tester);
      store.clearing = Completer();
      await scrollAndTap(tester, find.text('Sign out'));

      Future<void> rebuild() async {
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
      }

      await rebuild();
      expect(member, findsNothing);
      expect(lockScreen, findsOneWidget);

      store.failing = failing;
      store.clearing!.complete();
      await rebuild();
      expect(member, findsNothing);
      expect(lockScreen, failing ? findsOneWidget : findsNothing);
      expect(
        find.text('Connect to Galette'),
        failing ? findsNothing : findsOneWidget,
      );
    });
  }

  group('under the lock screen', () {
    Future<void> lockSettings(WidgetTester tester) async {
      await start(tester);
      await openSettings(tester);
      auth.outcome = AuthOutcome.cancelled;
      await leave(tester);
      await comeBack(tester, const Duration(minutes: 5));
      expect(lockScreen, findsOneWidget);
    }

    Future<void> unlock(WidgetTester tester) async {
      auth.outcome = AuthOutcome.success;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
    }

    testWidgets('the back button closes nothing', (tester) async {
      await lockSettings(tester);
      expect(await tester.binding.handlePopRoute(), true);
      await tester.pumpAndSettle();
      await unlock(tester);
      expect(find.text('Appearance'), findsOneWidget, reason: 'as left');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(member, findsOneWidget);
    });

    testWidgets('the back gesture closes nothing', (tester) async {
      Future<void> send(String method, [Object? arguments]) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            SystemChannels.backGesture.name,
            SystemChannels.backGesture.codec.encodeMethodCall(
              MethodCall(method, arguments),
            ),
            (_) {},
          );
      Future<void> swipe() async {
        await send('startBackGesture', {
          'touchOffset': [5.0, 300.0],
          'progress': 0.0,
          'swipeEdge': 0,
        });
        await tester.pump();
        await send('commitBackGesture');
        await tester.pumpAndSettle();
      }

      await lockSettings(tester);
      await swipe();
      await unlock(tester);
      expect(find.text('Appearance'), findsOneWidget, reason: 'as left');

      await swipe();
      expect(member, findsOneWidget);
    });

    testWidgets('nothing takes the focus', (tester) async {
      await lockSettings(tester);
      for (var i = 0; i < 10; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        expect(
          focused?.findAncestorWidgetOfExactType<SettingsScreen>(),
          isNull,
          reason: 'after ${i + 1} tabs',
        );
      }
    });
  });

  testWidgets('locks when the choice is unreadable', (tester) async {
    settings.failing = true;
    auth.outcome = AuthOutcome.cancelled;
    await start(tester);
    expect(lockScreen, findsOneWidget);
  });

  testWidgets('covers the member when leaving, on iOS', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await start(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(member, findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(member, findsOneWidget);
    expect(auth.asked, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  group('the setting', () {
    Finder toggle() => find.byType(Switch);
    bool enabled(WidgetTester tester) => tester.widget<Switch>(toggle()).value;

    Future<void> tapToggle(WidgetTester tester) async {
      await scrollAndTap(tester, toggle());
      await tester.pumpAndSettle();
    }

    testWidgets('asks before changing', (tester) async {
      settings.lock = false;
      await start(tester);
      await openSettings(tester);

      auth.outcome = AuthOutcome.cancelled;
      await tapToggle(tester);
      expect(enabled(tester), false);

      auth.outcome = AuthOutcome.success;
      await tapToggle(tester);
      expect(enabled(tester), true);
      expect(auth.title, 'Lock the application');
      expect(settings.lock, true);
      expect(auth.hidden, true);
      expect(lockScreen, findsNothing);

      auth.outcome = AuthOutcome.cancelled;
      await tapToggle(tester);
      expect(settings.lock, true);

      auth.outcome = AuthOutcome.success;
      await tapToggle(tester);
      expect(auth.title, 'Stop locking the application');
      expect(settings.lock, false);
      expect(auth.hidden, false);
    });

    testWidgets('needs a lock on the device', (tester) async {
      settings.lock = false;
      auth.outcome = AuthOutcome.unavailable;
      await start(tester);
      await openSettings(tester);
      await tapToggle(tester);
      expect(enabled(tester), false);
      expect(
        find.text('Set up a screen lock on this device first.'),
        findsOneWidget,
      );
    });

    testWidgets('is not enabled when it cannot be kept', (tester) async {
      settings.lock = false;
      await start(tester);
      await openSettings(tester);
      settings.failing = true;
      await tapToggle(tester);
      expect(enabled(tester), false);
      expect(
        find.text('Unable to access the secure storage of this device.'),
        findsOneWidget,
      );
    });
  });
}
