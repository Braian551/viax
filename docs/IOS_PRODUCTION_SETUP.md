# Configuración de iOS de VIAX

El identificador de Runner es `com.viaxtechnology.viax` y el equipo de firma automática es `R7NYALYMKV`. RunnerTests usa el identificador con el sufijo `.RunnerTests`. Android conserva `com.viax.app`.

En App Store Connect, el nombre es **VIAX: Viajes y movilidad** y el SKU es
`com.viaxtechnology.viax`.

## Firebase y arranque

El archivo de iOS está en `ios/Runner/GoogleService-Info.plist` y se incluye en los recursos de Runner. Pertenece al proyecto Firebase de VIAX. Al sustituirlo, comprueba su `BUNDLE_ID` y sincroniza las opciones iOS de `lib/firebase_options.dart` y los identificadores de Google Sign-In de `ios/Flutter/Viax.xcconfig`. El plist contiene configuración pública de cliente. No guardes claves privadas de Apple en el repositorio.

Abre la carpeta del proyecto en VS Code y selecciona el dispositivo y el perfil iOS Debug, Profile o Release en Ejecutar y depurar. Los perfiles Android siguen disponibles. VS Code detecta Flutter desde el entorno. Si no lo encuentra, configura el SDK en los ajustes de usuario de cada equipo.

Los perfiles comparten `config/viax_runtime.json`. Para cambiar el servidor de desarrollo, ajusta allí `API_BASE_URL` y `WEBSITE_URL`. Los valores actuales apuntan al servicio de VIAX. `ios/Flutter/Viax.local.xcconfig` permite sobrescribir valores locales y está excluido de Git. No añadas secretos a los archivos versionados.

## Capacidades y pruebas

Runner incluye notificaciones push, modo de ubicación en segundo plano y la capacidad Sign in with Apple. Las solicitudes de cámara, fotos, Face ID y ubicación tienen descripciones de uso. Firebase Messaging conserva el intercambio automático de callbacks de iOS. La ubicación en segundo plano se usa durante el seguimiento y la ubicación compartida.

En Apple Developer, confirma que el App ID principal tiene habilitados Push Notifications y Sign in with Apple. Registra la URL de notificaciones de Apple `https://viaxcol.online/api/auth/apple/notifications` para el App ID principal. En Firebase, abre Configuración del proyecto, Cloud Messaging, la aplicación iOS de VIAX y carga una clave APNs válida para el equipo y el entorno correspondiente. No reutilices claves de otro proyecto sin confirmar su alcance.

Para verificar push, instala una compilación firmada en un iPhone, concede permisos y comprueba los tokens APNs y FCM, su renovación y la navegación al pulsar una notificación. Un build sin firma no demuestra que APNs funcione.

## Sign in with Apple

La capacidad nativa está configurada. El acceso de Apple sigue deshabilitado en la pantalla de bienvenida. El backend existente procesa notificaciones de Apple y revoca sesiones marcadas con `auth_provider=apple`, pero aún no ofrece un flujo de inicio de sesión nativo.

Antes de habilitarlo, se requiere implementar y probar el intercambio de códigos y la revocación con Apple, con una clave de Sign in with Apple emitida para el equipo correcto. Configura sus credenciales exclusivamente en el gestor de secretos del servidor. La implementación debe validar firma, emisor, audiencia y expiración del token, consumir un nonce de un solo uso emitido por el servidor y conservar de forma segura los datos necesarios para revocar el acceso al eliminar la cuenta. El nombre y correo pueden recibirse solo en el primer acceso. Vincula una identidad mediante una sesión autenticada y una autorización explícita, nunca por coincidencia de correo. Las notificaciones de revocación deben impedir nuevas sesiones y las renovaciones correspondientes.

El backend usa `APPLE_NOTIFICATION_AUDIENCE` cuando está definida. Debe coincidir con `com.viaxtechnology.viax` para este App ID. Revisa el valor del entorno desplegado antes de activar las notificaciones. La URL se conserva.

## TestFlight

1. En Apple Developer y App Store Connect, confirma el equipo, el App ID, las capacidades y el registro de la aplicación.
2. Abre `ios/Runner.xcworkspace` en Xcode, selecciona Runner y verifica la firma automática con el equipo indicado.
3. Ejecuta `flutter pub get` y `cd ios && pod install`. Desde la raíz, compila con los `dart-define` del entorno elegido.
4. En Xcode selecciona un destino iOS genérico y usa Product > Archive. En Organizer valida el archivo y distribúyelo a App Store Connect.
5. En TestFlight espera el procesamiento y prueba en un iPhone las notificaciones, la ubicación, el acceso y los enlaces profundos.
