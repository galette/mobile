import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/member.dart';
import 'package:galette/api/oauth.dart';
import 'package:galette/session/credentials_store.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const store = SecureCredentialsStore();

  test('keeps credentials, then only the address once cleared', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expect(await store.read(), isNull);
    expect(await store.readAddress(), isNull);

    await store.write(credentials);
    final kept = await store.read();
    expect(kept!.baseUrl, credentials.baseUrl);
    expect(kept.token, 'gal_test');
    expect(kept.refreshToken, 'refresh_test');

    await store.clear();
    expect(await store.read(), isNull);
    expect(await store.readAddress(), credentials.baseUrl);
    final entries = await const FlutterSecureStorage().readAll();
    expect(entries.values.single, '{"url":"https://galette.example.org"}');
  });

  test('ignores an access that cannot be renewed', () async {
    FlutterSecureStorage.setMockInitialValues({
      'credentials': '{"url":"https://example.org","token":"gal_test"}',
    });
    expect(await store.read(), isNull);
    expect((await store.readAddress()).toString(), 'https://example.org');
  });

  test('keeps the member until cleared', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expect(await store.readMember(), isNull);

    final date = DateTime.utc(2026, 12, 20, 9, 30);
    await store.writeMember((
      member: Member.fromJson({'id': 1, 'surname': 'Zoé'}),
      date: date,
    ));
    final kept = await store.readMember();
    expect(kept!.member.displayName, 'Zoé');
    expect(kept.date, date);

    await store.clear();
    expect(await store.readMember(), isNull);
  });

  test('keeps the sign-in waiting for the browser', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expect(await store.readAttempt(), isNull);

    final attempt = AuthorizationAttempt(credentials.baseUrl);
    await store.writeAttempt(attempt);
    final kept = await store.readAttempt();
    expect(kept!.toJson(), attempt.toJson());
    expect(kept.url, attempt.url);
    expect(kept.isExpired, isFalse);

    await store.clearAttempt();
    expect(await store.readAttempt(), isNull);
  });

  test('clears an unreadable entry', () async {
    FlutterSecureStorage.setMockInitialValues({'credentials': 'corrupted'});
    await store.clear();
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });
}
