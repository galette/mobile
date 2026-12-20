import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galette/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an entry which cannot be decrypted still locks', () async {
    final entries = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final key = call.arguments['key'] as String;
            switch (call.method) {
              case 'containsKey':
                return entries.containsKey(key);
              case 'write':
                entries[key] = call.arguments['value'] as String;
              case 'delete' || 'read':
                // what the plugin does when it cannot decrypt an entry
                entries.remove(key);
            }
            return null;
          },
        );
    const store = SecureSettingsStore();
    expect(await store.readLock(), false);

    await store.writeLock(true);
    expect(await store.readLock(), true);
    expect(await store.readLock(), true);

    await store.writeLock(false);
    expect(await store.readLock(), false);
  });
}
