import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../settings.dart';
import 'device_auth.dart';
import 'session.dart';

/// Hides the member until the user proves who they are, if they chose so.
class AppLock extends ChangeNotifier {
  AppLock({
    required this._session,
    required this._settings,
    this._auth = const SystemDeviceAuth(),
    this._now = DateTime.now,
  }) {
    _locked = _settings.lock;
    _session.addListener(_onSession);
    _settings.addListener(_onSettings);
    _lifecycle = AppLifecycleListener(
      onHide: () => _hiddenAt = _now(),
      onShow: _onShow,
      onStateChange: _onStateChange,
    );
    _onSettings();
    // maybe restored already
    _onSession();
  }

  /// How long the application may be left without being locked.
  static const delay = Duration(minutes: 2);

  final Session _session;
  final Settings _settings;
  final DeviceAuth _auth;
  final DateTime Function() _now;

  late final AppLifecycleListener _lifecycle;
  late bool _locked;

  /// Only follows what the session announces: it forgets its access as soon as
  /// signing out starts, when the member may still be on screen.
  bool _signedIn = false;
  bool _hiddenInRecents = false;
  bool _active = true;
  DateTime? _hiddenAt;

  /// There is nothing to hide when signed out.
  bool get locked => _locked && _signedIn;

  /// iOS takes a picture of the application when leaving it. Android has its
  /// own way, see [DeviceAuth.hideInRecents].
  bool get covered =>
      !_active &&
      _settings.lock &&
      _signedIn &&
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void dispose() {
    _lifecycle.dispose();
    _session.removeListener(_onSession);
    _settings.removeListener(_onSettings);
    super.dispose();
  }

  void _onSession() {
    _signedIn = _session.api != null;
    // whoever signs in from now on has just proved who they are
    if (_session.restored && !_signedIn) {
      _locked = false;
    }
    notifyListeners();
  }

  void _onSettings() {
    if (_settings.lock != _hiddenInRecents) {
      _hiddenInRecents = _settings.lock;
      unawaited(_auth.hideInRecents(_hiddenInRecents));
    }
  }

  void _onShow() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt == null || !_settings.lock || !_signedIn) {
      return;
    }
    final away = _now().difference(hiddenAt);
    // negative: the clock was changed meanwhile
    if (away >= delay || away.isNegative) {
      _locked = true;
      notifyListeners();
    }
  }

  void _onStateChange(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    notifyListeners();
  }

  Future<AuthOutcome> unlock({
    required String title,
    required String reason,
    required String cancel,
  }) async {
    final outcome = await _auth.authenticate(
      title: title,
      reason: reason,
      cancel: cancel,
    );
    if (outcome == AuthOutcome.success) {
      _locked = false;
      notifyListeners();
    }
    return outcome;
  }

  /// Both ways ask first: the lock must work, and only its owner removes it.
  ///
  /// Throws [StorageException] when the choice could not be kept.
  Future<AuthOutcome> setEnabled(
    bool enabled, {
    required String title,
    required String reason,
    required String cancel,
  }) async {
    final outcome = await _auth.authenticate(
      title: title,
      reason: reason,
      cancel: cancel,
    );
    if (outcome == AuthOutcome.success) {
      try {
        await _settings.setLock(enabled);
      } catch (_) {
        throw const StorageException();
      }
    }
    return outcome;
  }
}
