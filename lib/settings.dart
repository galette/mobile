import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Version shown to users, the same as in pubspec.yaml.
const appVersion = '1.0.0-alpha.1';

/// What is shown once signed in.
enum StartScreen { profile, members }

/// Where the choices of the user are kept between two launches.
abstract interface class SettingsStore {
  Future<String?> readTheme();
  Future<void> writeTheme(String name);
  Future<String?> readStart();
  Future<void> writeStart(String name);
  Future<bool> readLock();
  Future<void> writeLock(bool enabled);
}

/// Nothing secret here, but it saves a second storage.
class SecureSettingsStore implements SettingsStore {
  const SecureSettingsStore();

  static const _themeKey = 'theme';
  static const _lockKey = 'lock';
  static const _startKey = 'start';
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> readTheme() => _storage.read(key: _themeKey);

  @override
  Future<void> writeTheme(String name) =>
      _storage.write(key: _themeKey, value: name);

  @override
  Future<String?> readStart() => _storage.read(key: _startKey);

  @override
  Future<void> writeStart(String name) =>
      _storage.write(key: _startKey, value: name);

  // not read: the plugin erases an entry it cannot decrypt, and the lock with it
  @override
  Future<bool> readLock() => _storage.containsKey(key: _lockKey);

  @override
  Future<void> writeLock(bool enabled) => enabled
      ? _storage.write(key: _lockKey, value: 'on')
      : _storage.delete(key: _lockKey);
}

/// Choices of the user about the application, kept when signing out.
class Settings extends ChangeNotifier {
  Settings({required this._store});

  final SettingsStore _store;
  ThemeMode _themeMode = ThemeMode.system;
  StartScreen _start = StartScreen.profile;

  bool _lock = false;

  ThemeMode get themeMode => _themeMode;

  /// What is shown once signed in, if the member is allowed to.
  StartScreen get start => _start;

  /// Whether the application asks who is there, see AppLock.
  bool get lock => _lock;

  Future<void> restore() async {
    try {
      _themeMode =
          ThemeMode.values.asNameMap()[await _store.readTheme()] ??
          ThemeMode.system;
    } catch (_) {
      // unreadable: as if nothing had been chosen
    }
    try {
      _start =
          StartScreen.values.asNameMap()[await _store.readStart()] ??
          StartScreen.profile;
    } catch (_) {
      // unreadable: as if nothing had been chosen
    }
    try {
      _lock = await _store.readLock();
    } catch (_) {
      // unreadable: rather ask once too often than show the member to anyone
      _lock = true;
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    try {
      await _store.writeTheme(mode.name);
    } catch (_) {
      // only lost at next launch
    }
  }

  Future<void> setStart(StartScreen start) async {
    _start = start;
    notifyListeners();
    try {
      await _store.writeStart(start.name);
    } catch (_) {
      // only lost at next launch
    }
  }

  /// Throws when it cannot be kept: nobody should rely on a lock about to
  /// vanish.
  Future<void> setLock(bool enabled) async {
    await _store.writeLock(enabled);
    _lock = enabled;
    notifyListeners();
  }
}
