# Entrega de seguridad biométrica

## Alcance

Se incorporaron preferencias seguras por cuenta, autenticación nativa, bloqueo
opcional y protección de acciones sensibles existentes. El bloqueo se aplaza
durante viajes activos. La recuperación verifica la cuenta mediante sus métodos
de acceso vinculados. El detalle funcional está en
[Seguridad biométrica](../user/AUTENTICACION_BIOMETRICA.md).

La API verifica sesión y propiedad de recursos. La revisión de documentos e
identidad del conductor se reinicia cuando cambian. El reporte de comisión
serializa los envíos del conductor para evitar duplicados pendientes. La
protección local no constituye una prueba biométrica ante el servidor.

## Skills consultadas

viax-mobile, viax-git, viax-backend, viax-legal, viax-design, viax-quality,
viax-documentation, apple-design-privacy-identity, apple-design-ios,
apple-design-accessibility, flutter-ui-ux y flutter-native-ui.

## Verificaciones

- `flutter analyze --no-pub` terminó con 0 errores, 61 advertencias y
  961 avisos informativos. Las advertencias están fuera de los archivos Dart
  modificados. Flutter devuelve código 1 por los diagnósticos existentes.
- El análisis de los archivos Dart modificados no encontró errores ni
  advertencias. Hay avisos informativos de estilo y de la versión del SDK.
- `php -l` valida la sintaxis de los archivos PHP modificados.
- Se añadieron pruebas unitarias, de widgets, de integración y un script de
  acceso para el backend. Quedan pendientes de ejecución en un entorno de
  pruebas autorizado. El script del backend requiere servidor local, cURL,
  `APP_ENV=test`, una base terminada en `_test` y las variables
  `VIAX_SECURITY_TEST_BASE_URL`, `VIAX_SECURITY_TEST_ACCESS_TOKEN` y
  `VIAX_SECURITY_TEST_OTHER_USER_ID`.
- Las reglas del proyecto reservan las compilaciones al desarrollador. No se
  ejecutaron pruebas que compilan ni se generaron capturas de la interfaz.
  Verificar en Android e iOS físicos y adjuntar capturas en los PR antes de
  integrar.

## Archivos del móvil

- `android/app/src/main/kotlin/com/viax/app/MainActivity.kt`
- `docs/architecture/SEGURIDAD_BIOMETRICA_ENTREGA.md`
- `docs/user/AUTENTICACION_BIOMETRICA.md`
- `integration_test/biometric_security_integration_test.dart`
- `ios/Runner/AppDelegate.swift`
- `lib/src/features/auth/presentation/screens/access_methods_screen.dart`
- `lib/src/features/auth/presentation/screens/biometric_security_screen.dart`
- `lib/src/features/auth/presentation/screens/password_change_verification_screen.dart`
- `lib/src/features/conductor/data/datasources/conductor_remote_datasource_impl.dart`
- `lib/src/features/conductor/presentation/screens/conductor_debt_payment_screen.dart`
- `lib/src/features/conductor/presentation/screens/conductor_settings_screen.dart`
- `lib/src/features/conductor/presentation/screens/documents_management_screen.dart`
- `lib/src/features/conductor/presentation/screens/vehicle_only_registration_screen.dart`
- `lib/src/features/conductor/services/conductor_profile_service.dart`
- `lib/src/features/conductor/services/debt_payment_service.dart`
- `lib/src/features/profile/presentation/screens/edit_profile_screen.dart`
- `lib/src/features/profile/presentation/utils/account_deletion_flow.dart`
- `lib/src/features/user/presentation/screens/settings_screen.dart`
- `lib/src/global/services/app_lock_controller.dart`
- `lib/src/global/services/auth/user_service.dart`
- `lib/src/global/services/biometric_auth_service.dart`
- `lib/src/global/services/biometric_enrollment_service.dart`
- `lib/src/global/services/biometric_preferences_service.dart`
- `lib/src/global/services/secure_account_service.dart`
- `lib/src/global/services/sensitive_action_guard.dart`
- `lib/src/widgets/biometric_session_gate.dart`
- `pubspec.lock`
- `pubspec.yaml`
- `test/biometric_security_test.dart`
