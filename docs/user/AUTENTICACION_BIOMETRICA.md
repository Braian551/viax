# Seguridad biométrica

En Configuración, pasajeros y conductores pueden abrir **Seguridad biométrica**.
La activación y la desactivación requieren el diálogo biométrico del dispositivo.
El bloqueo de la aplicación está desactivado inicialmente. Al activarlo se puede
elegir un intervalo de 1, 5, 15 o 30 minutos. La confirmación de pagos manuales
está activada por defecto. Las demás acciones sensibles se protegen siempre
mientras la función principal esté activa.

## Alcance

- Pasajeros y conductores reciben protección al cambiar contraseña o métodos de
  acceso y al eliminar la cuenta.
- En conductores se protegen también la edición de identidad, documentos y
  vehículo existentes, y el envío manual de comprobantes de comisión.
- La política central contempla correo, teléfono, métodos de pago, retiros,
  cuentas bancarias y cierre de todas las sesiones. No se añaden pantallas
  financieras ni operaciones que todavía no existen en la aplicación.
- Viajes, disponibilidad, mapas, direcciones y operaciones de conducción siguen
  funcionando sin solicitudes biométricas. El bloqueo se aplaza si hay un viaje
  activo o recuperado. La pantalla bloqueada ofrece acceso al teléfono de
  emergencias.

## Funcionamiento

`BiometricAuthService` utiliza `local_auth` y serializa las solicitudes.
`SensitiveActionGuard` solicita una autorización nueva por operación y comprueba
la identidad de la sesión al terminar. `BiometricPreferencesService` guarda
preferencias por cuenta y dispositivo mediante `flutter_secure_storage`.
`AppLockController` evalúa el ciclo de vida y la recuperación de viajes.

La app no recibe huellas ni plantillas faciales. En iOS se compara el estado
opaco de LocalAuthentication. En Android una clave del sistema se invalida
cuando cambia la biometría registrada. Android requiere biometría fuerte para
esta comprobación. Si cambia el registro, verifica la cuenta mediante uno de sus
métodos de acceso vinculados y registra de nuevo la biometría desde la pantalla
de seguridad. Si la aplicación está bloqueada, cierra sesión y vuelve a ingresar
para completar la recuperación. Se necesita conexión para la verificación de
cuenta.

La autenticación local protege la interfaz. El servidor valida la sesión y la
propiedad de los recursos, y mantiene sus verificaciones de contraseña y códigos.
Una aplicación modificada no queda protegida por el diálogo local. No se envía
una afirmación de biometría al servidor.

## Verificación

El desarrollador puede ejecutar `flutter analyze`,
`flutter test test/biometric_security_test.dart` y
`flutter test integration_test/biometric_security_integration_test.dart -d <dispositivo>`.
En dispositivos físicos, verifica activación, cancelación, desactivación, bloqueo
al abrir y tras inactividad, cambios de huellas o rostro, recuperación de cuenta,
modo claro y oscuro, y acceso durante un viaje activo. Revisa también dispositivos
sin biometría registrada, bloqueada o sin hardware compatible. Face ID requiere
el permiso descrito en `Info.plist` y Android utiliza `USE_BIOMETRIC`.

Los servicios de seguridad y sus consumidores se encuentran en
`lib/src/global/services/`, `lib/src/widgets/biometric_session_gate.dart`,
`lib/src/features/auth/`, `lib/src/features/profile/`,
`lib/src/features/conductor/` y `lib/src/features/user/`.
La integración nativa está en `ios/Runner/AppDelegate.swift` y
`android/app/src/main/kotlin/com/viax/app/MainActivity.kt`.
