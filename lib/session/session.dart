import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/galette_api.dart';
import '../api/member.dart';
import 'credentials_store.dart';

/// The token could not be stored on the device.
class StorageException implements Exception {
  const StorageException();
}

/// The instance the user is connected to, if any.
class Session extends ChangeNotifier {
  Session({required this._store, required this._client});

  final CredentialsStore _store;
  final http.Client _client;

  bool _restored = false;
  GaletteApi? _api;
  Member? _member;

  /// False until stored credentials have been looked for.
  bool get restored => _restored;

  /// Null when signed out.
  GaletteApi? get api => _api;

  /// Member got while signing in, null after a restoration.
  Member? get member => _member;

  Future<void> restore() async {
    try {
      final credentials = await _store.read();
      if (credentials != null) {
        _api = GaletteApi(_client, credentials);
      }
    } catch (_) {
      // unreadable credentials (lost key, corrupted entry): sign in again
      _api = null;
    }
    _restored = true;
    notifyListeners();
  }

  /// Check credentials against the instance, then keep them.
  Future<void> signIn(Credentials credentials) async {
    final api = GaletteApi(_client, credentials);
    final member = await api.getMe();
    try {
      await _store.write(credentials);
    } catch (_) {
      throw const StorageException();
    }
    _api = api;
    _member = member;
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await _store.clear();
    } catch (_) {
      throw const StorageException();
    }
    _api = null;
    _member = null;
    notifyListeners();
  }
}
