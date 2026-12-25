import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/error_codes.dart' as auth_errors;
import 'package:local_auth/local_auth.dart';

enum BiometricAuthResult {
  authenticated,
  cancelled,
  unavailable,
  notEnrolled,
  lockedOut,
  busy,
  error;

  String get message => switch (this) {
    BiometricAuthResult.authenticated => 'Identidad confirmada.',
    BiometricAuthResult.cancelled => 'Autenticación cancelada.',
    BiometricAuthResult.unavailable =>
      'La biometría no está disponible en este dispositivo.',
    BiometricAuthResult.notEnrolled =>
      'Configura la huella o Face ID en los ajustes del dispositivo.',
    BiometricAuthResult.lockedOut =>
      'La biometría está bloqueada. Revisa la seguridad del dispositivo.',
    BiometricAuthResult.busy => 'Ya hay una autenticación en curso.',
    BiometricAuthResult.error =>
      'No se pudo confirmar tu identidad. Inténtalo de nuevo.',
  };
}

class BiometricAuthService {
  static final LocalAuthentication _auth = LocalAuthentication();
  static Future<BiometricAuthResult>? _pending;

  static bool get isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<String> description() async {
    if (!isMobile) return 'Autenticación biométrica';
    try {
      final types = await _auth.getAvailableBiometrics();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        if (types.contains(BiometricType.face)) return 'Face ID';
        if (types.contains(BiometricType.fingerprint)) return 'Touch ID';
      }
      if (types.contains(BiometricType.fingerprint)) return 'Huella digital';
      if (types.contains(BiometricType.face)) return 'Reconocimiento facial';
    } catch (_) {}
    return 'Autenticación biométrica';
  }

  static Future<void> waitForIdle() async {
    final pending = _pending;
    if (pending != null) await pending;
  }

  static Future<BiometricAuthResult> authenticate({
    required String reason,
  }) async {
    if (!isMobile) return BiometricAuthResult.unavailable;
    if (_pending != null) return BiometricAuthResult.busy;

    final operation = _authenticate(reason);
    _pending = operation;
    try {
      return await operation;
    } finally {
      if (identical(_pending, operation)) _pending = null;
    }
  }

  static Future<BiometricAuthResult> _authenticate(String reason) async {
    try {
      if (!await _auth.isDeviceSupported() || !await _auth.canCheckBiometrics) {
        return BiometricAuthResult.unavailable;
      }
      final authenticated = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: false,
          useErrorDialogs: false,
        ),
      );
      return authenticated
          ? BiometricAuthResult.authenticated
          : BiometricAuthResult.cancelled;
    } on PlatformException catch (error) {
      return switch (error.code) {
        auth_errors.notEnrolled ||
        auth_errors.passcodeNotSet => BiometricAuthResult.notEnrolled,
        auth_errors.notAvailable ||
        auth_errors.otherOperatingSystem => BiometricAuthResult.unavailable,
        auth_errors.lockedOut ||
        auth_errors.permanentlyLockedOut => BiometricAuthResult.lockedOut,
        _ => BiometricAuthResult.error,
      };
    } catch (_) {
      return BiometricAuthResult.error;
    }
  }
}
