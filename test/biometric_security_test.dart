import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/auth/presentation/screens/biometric_security_screen.dart';
import 'package:viax/src/global/services/app_lock_controller.dart';
import 'package:viax/src/global/services/biometric_auth_service.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';
import 'package:viax/src/global/services/sensitive_action_guard.dart';
import 'package:viax/src/global/services/trip_persistence_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const auth = MethodChannel('plugins.flutter.io/local_auth');
  const enrollment = MethodChannel('com.viax.app/biometric_enrollment');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  bool authenticated = true;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({
      'viax_user_id': 7,
      'viax_user_email': 'test@example.invalid',
      'viax_user_type': 'cliente',
      'viax_session_state': 'active',
    });
    FlutterSecureStorage.setMockInitialValues({});
    authenticated = true;
    messenger.setMockMethodCallHandler(auth, (call) async {
      return switch (call.method) {
        'isDeviceSupported' => true,
        'getAvailableBiometrics' => <String>['fingerprint'],
        'authenticate' => authenticated,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(
      enrollment,
      (_) async => 'enrollment-test',
    );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(auth, null);
    messenger.setMockMethodCallHandler(enrollment, null);
  });

  test(
    'protege cada acción y permite desactivar solo la confirmación de pagos',
    () {
      const enabled = BiometricPreferences(
        enabled: true,
        confirmPayments: false,
      );
      for (final action in SensitiveAction.values) {
        expect(
          SensitiveActionGuard.requiresAuthentication(enabled, action),
          action != SensitiveAction.manualPayment,
        );
        expect(
          SensitiveActionGuard.requiresAuthentication(
            const BiometricPreferences(),
            action,
          ),
          false,
        );
      }
    },
  );

  test('el bloqueo respeta el tiempo configurado', () {
    final now = DateTime(2026, 1, 1, 12);
    expect(
      AppLockController.isDue(
        coldStart: true,
        backgroundAt: null,
        now: now,
        idleMinutes: 5,
      ),
      true,
    );
    expect(
      AppLockController.isDue(
        coldStart: false,
        backgroundAt: now.subtract(const Duration(minutes: 4)),
        now: now,
        idleMinutes: 5,
      ),
      false,
    );
    expect(
      AppLockController.isDue(
        coldStart: false,
        backgroundAt: now.subtract(const Duration(minutes: 5)),
        now: now,
        idleMinutes: 5,
      ),
      true,
    );
  });

  test('las preferencias se separan por cuenta', () async {
    final first = await BiometricPreferencesService.currentAccountKey();
    await BiometricPreferencesService.save(
      const BiometricPreferences(enabled: true, enrollment: 'enrollment-test'),
      accountKey: first,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('viax_user_id', 8);
    expect((await BiometricPreferencesService.load()).enabled, false);
    await prefs.setInt('viax_user_id', 7);
    expect((await BiometricPreferencesService.load()).enabled, true);
  });

  test('el bloqueo se aplaza mientras se recupera un viaje activo', () async {
    final account = await BiometricPreferencesService.currentAccountKey();
    await BiometricPreferencesService.save(
      const BiometricPreferences(
        enabled: true,
        appLock: true,
        enrollment: 'enrollment-test',
      ),
      accountKey: account,
    );
    final controller = AppLockController();
    expect(await controller.shouldLock(coldStart: true), true);
    await TripPersistenceService().saveActiveTrip(
      tripId: 12,
      role: 'conductor',
      startTime: DateTime(2026, 1, 1),
    );
    try {
      expect(await controller.shouldLock(coldStart: true), false);
    } finally {
      await TripPersistenceService().clearActiveTrip();
    }
    expect(await controller.shouldLock(coldStart: true), true);
  });

  testWidgets('cancelar no activa la protección y confirmar la guarda', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BiometricSecurityScreen()));
    await tester.pumpAndSettle();
    authenticated = false;
    await tester.tap(find.text('Autenticación biométrica'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar y activar'));
    await tester.pumpAndSettle();
    expect((await BiometricPreferencesService.load()).enabled, false);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    authenticated = true;
    await tester.tap(find.text('Autenticación biométrica'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar y activar'));
    await tester.pumpAndSettle();
    final preferences = await BiometricPreferencesService.load();
    expect(preferences.enabled, true);
    expect(preferences.appLock, false);
    expect(preferences.confirmPayments, true);
    expect(preferences.enrollment, 'enrollment-test');
    authenticated = false;
    await tester.tap(find.text('Autenticación biométrica'));
    await tester.pumpAndSettle();
    expect((await BiometricPreferencesService.load()).enabled, true);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    authenticated = true;
    await tester.tap(find.text('Autenticación biométrica'));
    await tester.pumpAndSettle();
    expect((await BiometricPreferencesService.load()).enabled, false);
  });

  test(
    'informa cuando el dispositivo no admite biometría o no tiene registros',
    () async {
      messenger.setMockMethodCallHandler(auth, (call) async => false);
      expect(
        await BiometricAuthService.authenticate(reason: 'Prueba'),
        BiometricAuthResult.unavailable,
      );
      messenger.setMockMethodCallHandler(auth, (call) async {
        if (call.method == 'isDeviceSupported') return true;
        if (call.method == 'getAvailableBiometrics') {
          return <String>['undefined'];
        }
        throw PlatformException(code: 'NotAvailable');
      });
      final result = await BiometricAuthService.authenticate(reason: 'Prueba');
      expect(result, isNot(BiometricAuthResult.authenticated));
    },
  );

  testWidgets('una acción cancelada nunca obtiene autorización', (
    tester,
  ) async {
    final account = await BiometricPreferencesService.currentAccountKey();
    await BiometricPreferencesService.save(
      const BiometricPreferences(enabled: true, enrollment: 'enrollment-test'),
      accountKey: account,
    );
    authenticated = false;
    bool? allowed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                allowed = await SensitiveActionGuard.authorize(
                  context,
                  SensitiveAction.deleteAccount,
                );
              },
              child: const Text('Eliminar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(allowed, false);
  });

  testWidgets('un cambio de biometría impide autorizar acciones', (
    tester,
  ) async {
    final account = await BiometricPreferencesService.currentAccountKey();
    await BiometricPreferencesService.save(
      const BiometricPreferences(enabled: true, enrollment: 'anterior'),
      accountKey: account,
    );
    bool? allowed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                allowed = await SensitiveActionGuard.authorize(
                  context,
                  SensitiveAction.documents,
                );
              },
              child: const Text('Documentos'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Documentos'));
    await tester.pumpAndSettle();
    expect(allowed, false);
  });
}
