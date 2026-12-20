import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/galette_api.dart';
import '../api/member.dart';
import '../api/oauth.dart';

/// What Galette last sent about the member, and when.
typedef StoredMember = ({Member member, DateTime date});

/// Where credentials and the membership card are kept between two launches.
abstract interface class CredentialsStore {
  Future<Credentials?> read();
  Future<void> write(Credentials credentials);

  Future<StoredMember?> readMember();
  Future<void> writeMember(StoredMember stored);
  Future<void> clearMember();

  /// The sign-in waiting for the browser, if any.
  Future<AuthorizationAttempt?> readAttempt();
  Future<void> writeAttempt(AuthorizationAttempt attempt);
  Future<void> clearAttempt();

  /// Forget the tokens and the member, but not the address.
  Future<void> clear();

  /// Address of the last instance used.
  Future<Uri?> readAddress();
}

/// Keeps everything encrypted by the system (Android Keystore, iOS Keychain).
class SecureCredentialsStore implements CredentialsStore {
  const SecureCredentialsStore();

  static const _key = 'credentials';
  static const _memberKey = 'member';
  static const _attemptKey = 'attempt';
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
  Future<StoredMember?> readMember() async {
    final value = await _storage.read(key: _memberKey);
    if (value == null) {
      return null;
    }
    if (jsonDecode(value) case {
      'date': final String date,
      'member': final Map<String, dynamic> member,
    }) {
      return (member: Member.fromJson(member), date: DateTime.parse(date));
    }
    return null;
  }

  @override
  Future<void> writeMember(StoredMember stored) => _storage.write(
    key: _memberKey,
    value: jsonEncode({
      'date': stored.date.toUtc().toIso8601String(),
      'member': stored.member.toJson(),
    }),
  );

  @override
  Future<void> clearMember() => _storage.delete(key: _memberKey);

  @override
  Future<AuthorizationAttempt?> readAttempt() async {
    final value = await _storage.read(key: _attemptKey);
    return value == null
        ? null
        : AuthorizationAttempt.fromJson(
            jsonDecode(value) as Map<String, dynamic>,
          );
  }

  @override
  Future<void> writeAttempt(AuthorizationAttempt attempt) =>
      _storage.write(key: _attemptKey, value: jsonEncode(attempt.toJson()));

  @override
  Future<void> clearAttempt() => _storage.delete(key: _attemptKey);

  @override
  Future<void> clear() async {
    await clearMember();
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
