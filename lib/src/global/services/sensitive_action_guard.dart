import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'package:flutter/material.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/biometric_auth_service.dart';
import 'package:viax/src/global/services/biometric_enrollment_service.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';

/// Solo incluye operaciones que el usuario inicia fuera de la conducción.
enum SensitiveAction {
  changePassword('cambiar la contraseña'),
  changeEmail('cambiar el correo'),
  changePhone('cambiar el teléfono'),
  paymentMethod('cambiar métodos de pago'),
  manualPayment('realizar el pago manual'),
  withdraw('retirar dinero'),
  bankAccount('cambiar la cuenta bancaria'),
  identity('modificar la identidad'),
  documents('modificar documentos'),
  deleteAccount('eliminar la cuenta'),
  closeAllSessions('cerrar todas las sesiones'),
  accessMethods('cambiar los métodos de acceso');

  const SensitiveAction(this.description);
  final String description;
}

class SensitiveActionGuard {
  static bool _busy = false;

  static bool requiresAuthentication(
    BiometricPreferences preferences,
    SensitiveAction action,
  ) =>
      preferences.enabled &&
      (action != SensitiveAction.manualPayment || preferences.confirmPayments);

  /// Cada llamada solicita su propia autorización y comprueba la cuenta al terminar.
  static Future<bool> authorize(
    BuildContext context,
    SensitiveAction action,
  ) async {
    if (_busy) return false;
    _busy = true;
    try {
      final generation = UserService.sessionGeneration;
      final account = await BiometricPreferencesService.currentAccountKey();
      final preferences = await BiometricPreferencesService.load();
      if (!requiresAuthentication(preferences, action)) {
        return generation == UserService.sessionGeneration &&
            account == await BiometricPreferencesService.currentAccountKey();
      }
      if (!await BiometricEnrollmentService.matches(preferences)) {
        if (context.mounted) {
          _message(
            context,
            'La biometría cambió. Verifica tu cuenta en Seguridad biométrica.',
          );
        }
        return false;
      }
      if (!context.mounted) return false;
      final result = await BiometricAuthService.authenticate(
        reason: 'Confirma tu identidad para ${action.description}',
      );
      if (result != BiometricAuthResult.authenticated) {
        if (context.mounted) _message(context, result.message);
        return false;
      }
      if (!context.mounted) return false;
      return generation == UserService.sessionGeneration &&
          account == await BiometricPreferencesService.currentAccountKey() &&
          await BiometricEnrollmentService.matches(preferences);
    } catch (_) {
      if (context.mounted) {
        _message(context, 'No se pudo comprobar la seguridad de tu cuenta.');
      }
      return false;
    } finally {
      _busy = false;
    }
  }

  static void _message(BuildContext context, String message) {
    GlobalOverlayMessage.showSnackBar(SnackBar(content: Text(message)));
  }
}
