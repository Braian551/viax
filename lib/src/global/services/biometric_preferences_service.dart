import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:viax/src/global/services/app_user_settings_service.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/biometric_auth_service.dart';

/// Preferencias locales de seguridad de una cuenta.
class BiometricPreferences {
  final bool enabled;
  final bool appLock;
  final bool confirmPayments;
  final int idleMinutes;
  final String? enrollment;

  const BiometricPreferences({
    this.enabled = false,
    this.appLock = false,
    this.confirmPayments = true,
    this.idleMinutes = 5,
    this.enrollment,
  });

  BiometricPreferences copyWith({
    bool? enabled,
    bool? appLock,
    bool? confirmPayments,
    int? idleMinutes,
    String? enrollment,
  }) => BiometricPreferences(
    enabled: enabled ?? this.enabled,
    appLock: appLock ?? this.appLock,
    confirmPayments: confirmPayments ?? this.confirmPayments,
    idleMinutes: idleMinutes ?? this.idleMinutes,
    enrollment: enrollment ?? this.enrollment,
  );
}

class BiometricPreferencesService {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  static Future<String> currentAccountKey() async {
    final session = await UserService.getActiveSession();
    final id = int.tryParse(session?['id']?.toString() ?? '');
    final role = UserService.normalizeUserRole(session?['tipo_usuario']);
    if (id == null || id <= 0 || role == null) {
      throw StateError('No hay una sesión activa identificada.');
    }
    return 'viax_biometric_v1:$role:$id';
  }

  static Future<BiometricPreferences> load() async {
    if (!BiometricAuthService.isMobile) return const BiometricPreferences();
    final key = await currentAccountKey();
    final raw = await _storage.read(key: key);
    if (raw == null) {
      // Conserva la elección anterior al migrar desde ajustes generales.
      final session = await UserService.getActiveSession();
      final id = int.parse(session!['id'].toString());
      final role = UserService.normalizeUserRole(session['tipo_usuario'])!;
      final previous = await AppUserSettingsService.loadForUser(
        userId: id,
        role: role,
      );
      final migrated = BiometricPreferences(enabled: previous.biometricEnabled);
      await save(migrated, accountKey: key);
      return migrated;
    }
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final minutes = data['idleMinutes'] as int? ?? 5;
    if (![1, 5, 15, 30].contains(minutes) || data['enabled'] is! bool) {
      throw const FormatException('Preferencias de seguridad inválidas.');
    }
    return BiometricPreferences(
      enabled: data['enabled'] as bool,
      appLock: data['appLock'] as bool? ?? false,
      confirmPayments: data['confirmPayments'] as bool? ?? true,
      idleMinutes: minutes,
      enrollment: data['enrollment'] as String?,
    );
  }

  static Future<void> save(
    BiometricPreferences preferences, {
    required String accountKey,
  }) async {
    if (accountKey != await currentAccountKey()) {
      throw StateError('La sesión cambió.');
    }
    await _storage.write(
      key: accountKey,
      value: jsonEncode({
        'enabled': preferences.enabled,
        'appLock': preferences.appLock,
        'confirmPayments': preferences.confirmPayments,
        'idleMinutes': preferences.idleMinutes,
        'enrollment': preferences.enrollment,
      }),
    );
  }
}
