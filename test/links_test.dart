import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/member.dart';
import 'package:galette/l10n/app_localizations.dart';
import 'package:galette/screens/links.dart';
import 'package:galette/screens/member_details.dart';
import 'package:galette/screens/section.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showMember(
  WidgetTester tester,
  Map<String, dynamic> json, {
  Locale locale = const Locale('en'),
}) async {
  final member = Member.fromJson({'id': 1, ...json});
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) =>
              ListView(children: memberSections(context, member)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder row(String value) =>
    find.ancestor(of: find.text(value), matching: find.byType(SectionValue));

void main() {
  final opened = <Uri>[];
  var answer = true;

  setUp(() {
    opened.clear();
    answer = true;
    openLink = (link) async {
      opened.add(link);
      return answer;
    };
  });

  test('dials the number as typed in Galette', () {
    expect(phoneLink('01 23 45 67 89').toString(), 'tel:0123456789');
    expect(phoneLink('01.23.45.67.89').toString(), 'tel:0123456789');
    expect(phoneLink(' +33 (0)6-12-34-56-78').toString(), 'tel:+330612345678');
    expect(phoneLink('+32 2 123 45 67').toString(), 'tel:+3221234567');
  });

  test('has nothing to dial without digits', () {
    expect(phoneLink(''), isNull);
    expect(phoneLink('on request'), isNull);
    expect(phoneLink('+'), isNull);
  });

  test('writes to an address', () {
    expect(mailLink('zoe@example.org').toString(), 'mailto:zoe@example.org');
    expect(mailLink(' zoe@example.org ').toString(), 'mailto:zoe@example.org');
  });

  test('has nothing to write to without an address', () {
    expect(mailLink(''), isNull);
    expect(mailLink('zoe'), isNull);
    expect(mailLink('zoe @example.org'), isNull);
    expect(mailLink('zoe@exa@mple.org'), isNull);
  });

  testWidgets('writes to the email address', (tester) async {
    await showMember(tester, {
      'email': 'zoe@example.org',
      'address': '1 rue des Lilas',
    });
    expect(find.byIcon(Icons.mail_outlined), findsOneWidget);

    await tester.tap(find.text('zoe@example.org'));
    // anything else is still plain text
    await tester.tap(find.text('1 rue des Lilas'));
    await tester.pumpAndSettle();

    expect(opened.map((link) => '$link'), ['mailto:zoe@example.org']);
  });

  testWidgets('says so when nothing can write', (tester) async {
    answer = false;
    await showMember(tester, {
      'email': 'zoe@example.org',
    }, locale: const Locale('fr'));

    await tester.tap(find.text('zoe@example.org'));
    await tester.pumpAndSettle();

    expect(
      find.text('Aucune application ne peut écrire à cette adresse.'),
      findsOneWidget,
    );
  });

  testWidgets('keeps an odd address as text', (tester) async {
    await showMember(tester, {'email': 'not an address'});

    expect(find.byIcon(Icons.mail_outlined), findsNothing);
    await tester.tap(find.text('not an address'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
  });

  testWidgets('calls the landline and the mobile phone', (tester) async {
    await showMember(tester, {
      'email': 'zoe@example.org',
      'phone': '01 23 45 67 89',
      'gsm': '+33 6 12 34 56 78',
    });
    expect(find.byIcon(Icons.call_outlined), findsNWidgets(2));

    await tester.tap(find.text('01 23 45 67 89'));
    await tester.tap(find.text('+33 6 12 34 56 78'));
    await tester.pumpAndSettle();

    expect(opened.map((link) => '$link'), [
      'tel:0123456789',
      'tel:+33612345678',
    ]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says so when nothing can call', (tester) async {
    answer = false;
    await showMember(tester, {'gsm': '06 12 34 56 78'});

    await tester.tap(find.text('Mobile phone'));
    await tester.pumpAndSettle();

    expect(opened, hasLength(1));
    expect(find.text('No application can call this number.'), findsOneWidget);
  });

  testWidgets('says so when the platform refuses', (tester) async {
    openLink = (_) async => throw Exception('no activity');
    await showMember(tester, {
      'phone': '01 23 45 67 89',
    }, locale: const Locale('fr'));

    await tester.tap(find.text('01 23 45 67 89'));
    await tester.pumpAndSettle();

    expect(
      find.text('Aucune application ne peut appeler ce numéro.'),
      findsOneWidget,
    );
  });

  testWidgets('keeps a number without digits as text', (tester) async {
    await showMember(tester, {'phone': 'on request'});

    expect(find.text('on request'), findsOneWidget);
    expect(find.byIcon(Icons.call_outlined), findsNothing);
    await tester.tap(find.text('on request'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
  });

  testWidgets('tells screen readers what the row does', (tester) async {
    final semantics = tester.ensureSemantics();
    await showMember(tester, {'phone': '01 23 45 67 89', 'email': 'a@b.org'});

    final phone = tester.getSemantics(row('01 23 45 67 89')).getSemanticsData();
    expect(phone.label, 'Phone\n01 23 45 67 89');
    expect(phone.flagsCollection.isButton, isTrue);
    expect(phone.hasAction(SemanticsAction.tap), isTrue);
    expect(
      tester.getSemantics(row('01 23 45 67 89')).hintOverrides?.onTapHint,
      'Call',
    );

    final email = tester.getSemantics(row('a@b.org')).getSemanticsData();
    expect(email.label, 'Email\na@b.org');
    expect(email.flagsCollection.isButton, isTrue);
    expect(
      tester.getSemantics(row('a@b.org')).hintOverrides?.onTapHint,
      'Write',
    );
    semantics.dispose();
  });
}
