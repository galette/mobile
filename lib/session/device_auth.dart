import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

enum AuthOutcome {
  success,

  /// The user, or the system, closed the question.
  cancelled,

  /// The device has no screen lock: nothing to ask for.
  unavailable,
  failed,
}

/// The lock of the device itself: fingerprint, face or code.
abstract interface class DeviceAuth {
  /// Ask the user to prove who they are.
  Future<AuthOutcome> authenticate({
    required String title,
    required String reason,
    required String cancel,
  });

  /// Whether the list of recent applications hides the content of this one.
  Future<void> hideInRecents(bool hide);
}

class SystemDeviceAuth implements DeviceAuth {
  const SystemDeviceAuth();

  static const _channel = MethodChannel('eu.galette/lock');

  @override
  Future<AuthOutcome> authenticate({
    required String title,
    required String reason,
    required String cancel,
  }) async {
    try {
      final success = await LocalAuthentication().authenticate(
        localizedReason: reason,
        authMessages: [
          AndroidAuthMessages(
            signInTitle: title,
            signInHint: '',
            cancelButton: cancel,
          ),
        ],
        // no button to press once the face is recognized
        sensitiveTransaction: false,
      );
      return success ? AuthOutcome.success : AuthOutcome.failed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.authInProgress => AuthOutcome.cancelled,
        LocalAuthExceptionCode.noCredentialsSet => AuthOutcome.unavailable,
        _ => AuthOutcome.failed,
      };
    } on PlatformException {
      return AuthOutcome.failed;
    }
  }

  @override
  Future<void> hideInRecents(bool hide) async {
    try {
      await _channel.invokeMethod<void>('hideInRecents', hide);
    } on MissingPluginException {
      // only on Android, see AppLock.covered for iOS
    }
  }
}
