import 'package:flutter/services.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';

/// Compara el estado opaco del sistema cuando cambia la biometría registrada.
class BiometricEnrollmentService {
  static const _channel = MethodChannel('com.viax.app/biometric_enrollment');

  static Future<String> bind() async {
    final account = await BiometricPreferencesService.currentAccountKey();
    final state = await _channel.invokeMethod<String>('bind', {
      'account': account,
    });
    if (state == null || state.isEmpty) {
      throw StateError('Biometría no disponible.');
    }
    return state;
  }

  static Future<bool> matches(BiometricPreferences preferences) async {
    if (preferences.enrollment == null) return false;
    final account = await BiometricPreferencesService.currentAccountKey();
    final state = await _channel.invokeMethod<String>('state', {
      'account': account,
    });
    return state != null && state == preferences.enrollment;
  }
}
