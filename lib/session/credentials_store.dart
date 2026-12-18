import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/galette_api.dart';

/// Where credentials are kept between two launches.
abstract interface class CredentialsStore {
  Future<Credentials?> read();
  Future<void> write(Credentials credentials);
  Future<void> clear();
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
    final value = await _storage.read(key: _key);
    if (value == null) {
      return null;
    }
    final json = jsonDecode(value) as Map<String, dynamic>;
    return Credentials(
      baseUrl: Uri.parse(json['url'] as String),
      token: json['token'] as String,
      refreshToken: json['refresh_token'] as String?,
    );
  }

  // a single entry: an address never goes with the token of another one
  @override
  Future<void> write(Credentials credentials) => _storage.write(
    key: _key,
    value: jsonEncode({
      'url': credentials.baseUrl.toString(),
      'token': credentials.token,
      'refresh_token': ?credentials.refreshToken,
    }),
  );

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
