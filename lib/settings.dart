import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Version shown to users, the same as in pubspec.yaml.
const appVersion = '1.0.0';

/// Where the choices of the user are kept between two launches.
abstract interface class SettingsStore {
  Future<String?> readTheme();
  Future<void> writeTheme(String name);
}

/// Nothing secret here, but it saves a second storage.
class SecureSettingsStore implements SettingsStore {
  const SecureSettingsStore();

  static const _themeKey = 'theme';
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> readTheme() => _storage.read(key: _themeKey);

  @override
  Future<void> writeTheme(String name) =>
      _storage.write(key: _themeKey, value: name);
}

/// Choices of the user about the application, kept when signing out.
class Settings extends ChangeNotifier {
  Settings({required this._store});

  final SettingsStore _store;
  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  Future<void> restore() async {
    try {
      _themeMode =
          ThemeMode.values.asNameMap()[await _store.readTheme()] ??
          ThemeMode.system;
    } catch (_) {
      // unreadable: as if nothing had been chosen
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
}
