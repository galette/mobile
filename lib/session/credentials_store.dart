import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/galette_api.dart';

/// Where credentials are kept between two launches.
abstract interface class CredentialsStore {
  Future<Credentials?> read();
  Future<void> write(Credentials credentials);

  /// Forget the tokens, but not the address.
  Future<void> clear();

  /// Address of the last instance used.
  Future<Uri?> readAddress();
}

/// Keeps credentials encrypted by the system (Android Keystore, iOS Keychain).
class SecureCredentialsStore implements CredentialsStore {
  const SecureCredentialsStore();

  static const _key = 'credentials';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<Credentials?> read() async {
    if (await _readEntry() case {
      'url': final String url,
      'token': final String token,
      'refresh_token': final String refreshToken,
    }) {
      return Credentials(
        baseUrl: Uri.parse(url),
        token: token,
        refreshToken: refreshToken,
      );
    }
    return null;
  }

  @override
  Future<Uri?> readAddress() async => switch (await _readEntry()) {
    {'url': final String url} => Uri.parse(url),
    _ => null,
  };

  Future<Object?> _readEntry() async {
    final value = await _storage.read(key: _key);
    return value == null ? null : jsonDecode(value);
  }

  // a single entry: an address never goes with the token of another one
  @override
  Future<void> write(Credentials credentials) => _storage.write(
    key: _key,
    value: jsonEncode({
      'url': credentials.baseUrl.toString(),
      'token': credentials.token,
      'refresh_token': credentials.refreshToken,
    }),
  );

  @override
  Future<void> clear() async {
    Uri? address;
    try {
      address = await readAddress();
    } catch (_) {
      // unreadable: nothing to keep
    }
    await (address == null
        ? _storage.delete(key: _key)
        : _storage.write(
            key: _key,
            value: jsonEncode({'url': address.toString()}),
          ));
  }
}
