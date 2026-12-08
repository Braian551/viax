# Operación de VIAX en producción

El dominio canónico es [viaxcol.online](https://viaxcol.online). El VPS es
`168.231.71.225`. HTTP y el subdominio `www` redirigen al dominio canónico.
La API de Flutter y Web vive bajo `https://viaxcol.online/api`. El gateway
recibe conexiones en `wss://viaxcol.online/ws`.

## Recursos y versiones

| Recurso | Ubicación o unidad |
| --- | --- |
| React | `/srv/viax/web/current` apunta a `releases/2911cc1` |
| PHP | `/srv/viax/backend/current` apunta a `releases/ff903de-trip-d382bec0` |
| Nginx | `/etc/nginx/sites-available/viaxcol.online.conf` |
| PHP-FPM | `viax-php.service` y `/run/viax-php/backend.sock` |
| PostgreSQL | Base `viax`, rol de ejecución `viax_app`, clúster local PostgreSQL 16 |
| Redis | `viax-redis.service`, puerto `127.0.0.1:16379`, persistencia en `/srv/viax/shared/redis` |
| WebSocket | `viax-realtime.service`, puerto interno `127.0.0.1:19100` |
| Workers | `viax-worker@dispatch`, `@surge_pricing`, `@tracking_stream`, `@zone_cache` y `@driver_reposition` |
| Certificados | `viax-cert-renew.timer`, webroot `/srv/viax/shared/acme` |
| Configuración, datos y logs | `/srv/viax/shared/{config,storage,uploads,logs}` |

Dispatch, cotización y tracking usan PHP. Node ejecuta el gateway WebSocket.
Los Compose experimentales de `services/` no forman parte de producción.
El worker de eliminación de cuentas permanece deshabilitado mientras se
revisa una solicitud histórica vencida.

`/srv/viax/deployment/public-endpoints.txt` enumera los scripts publicados.
Nginx resuelve solo las rutas de `public-api.map` en el release activo.
Los 404 de `/api/` devuelven JSON. El dashboard, la consulta de usuarios
y la auditoría requieren una cuenta administrativa activa. Las
notificaciones y sus ajustes quedan limitados a la cuenta de la sesión.
Las escrituras administrativas de usuarios, empresas y finanzas exigen
sesion y permisos del rol correspondiente. Las rutas activas para solicitar,
consultar, cancelar y seguir viajes, y para aceptar o actualizar viajes como
conductor, requieren un token de VIAX y verifican identidad, rol y relacion
con el viaje. El chat de viajes y la ubicacion compartida conservan su
autorizacion propia. El proxy R2 anonimo sirve fotos de perfil, fotos de vehiculos y logos de empresa.
Los archivos privados requieren un flujo de descarga autenticado.

## Sesión Web

`POST /api/auth/web_login.php` valida las credenciales y establece
`__Host-viax-session`, una cookie HttpOnly, Secure y SameSite=Lax.
`GET /api/auth/web_session.php` restaura el perfil autenticado.
`POST` en la misma ruta renueva una sesión activa hasta el límite máximo
de 14 días y `DELETE` la revoca. El plazo por inactividad es de una hora.
Los cambios autenticados por cookie comprueban el origen del navegador.
El código Web no almacena tokens ni usa el perfil guardado anteriormente
en localStorage para restaurar la identidad.

El clon `viax_p0_session_validation` se usó con cuentas sintéticas y un
Redis propio de prueba. Se probaron 200, 401, 403 y 404, además de la
renovación y revocación. En producción se verificaron los 401 sin sesión
y el formato JSON de los 404. La prueba positiva con una cuenta
administrativa de producción queda pendiente.

El respaldo del corte P0 se encuentra en la ruta de
`/srv/viax/deployment/p0-session-backup.txt`. Contiene el dump, su SHA-256,
el mapa, los enlaces anteriores y el vhost previo. Los resultados del clon
y los hashes de los artefactos están en `/srv/viax/deployment/p0-*.txt`.

## Google Sign-In Web

Las páginas de login y registro cargan el botón de Google Identity Services.
`POST /api/auth/google/web_challenge.php` prepara un nonce ligado al
navegador y válido durante diez minutos. `POST /api/auth/google/web_callback.php`
consume ese nonce y valida la firma RS256, la audiencia web, el emisor,
la expiración y el sujeto de Google antes de crear la sesión de VIAX.
`POST /api/auth/google/web_phone.php` permite completar el teléfono de la
cuenta autenticada si todavía está vacío.

Los vínculos históricos se resuelven por `google_id` y requieren que
el correo de Google siga coincidiendo. Un correo que ya existe sin ese
vínculo requiere entrar por su método original. Las altas nuevas con
Gmail o Google Workspace se crean con rol cliente. La ruta
`auth/google/callback.php` usa un controlador exclusivo para Flutter.

Nginx aplica `same-origin-allow-popups` en VIAX y una CSP específica en
`/login` y `/register`. El mapa habilita únicamente las tres rutas Web
indicadas arriba. El respaldo, la evidencia del clon y los digests
se encuentran en `/srv/viax/deployment/p0-google-*.txt`.

Para revertir este corte, tomar `web.prev`, `backend.prev` y
`nginx.conf` del respaldo señalado en `p0-google-backup.txt`.
Restaurar los enlaces previos y el vhost de VIAX, recargar `viax-php`,
validar con `nginx -t` y recargar Nginx.

## Finanzas y soporte

El panel administrativo de Finanzas y Pagos de Empresas permite consultar
movimientos, saldos, reportes y facturas. La ruta pública de comprobantes
apunta a una consulta de solo lectura. Las aprobaciones, confirmaciones
y registros manuales de pagos quedan restringidos. La descarga de
documentos financieros administrativos usa el identificador de un
registro autorizado y verifica el tipo del archivo devuelto por R2.

Soporte deriva la identidad de la sesión. Administración y Soporte
Técnico pueden gestionar la bandeja y reportes. Las demás cuentas
acceden a sus propios tickets. Marcar mensajes como leídos requiere
`POST` con origen válido cuando se usa una cookie de Web.

El respaldo de este corte se identifica en `p0-panels-backup.txt`.
Contiene los enlaces previos, el mapa, el vhost y un dump verificado.
Las pruebas de permisos y documentos del clon quedaron en
`/srv/viax/deployment/p0-panels-validation.txt`.

## Empresas y anuncios administrativos

El mapa dirige `admin/empresas.php?action=list` y `admin/app_config.php`
a controladores de consulta con sesión administrativa. La consulta de
configuración devuelve exclusivamente los anuncios remotos.
`admin/push_campaigns.php` lista campañas y su última ejecución.
Las tres rutas son de solo lectura. El respaldo del corte se identifica
en `/srv/viax/deployment/p0-admin-backup.txt` y conserva los enlaces y el
mapa anteriores. El registro del clon está en `p0-admin-validation.txt`.

## Inicio de sesión con Google en Flutter

El callback móvil `POST /api/auth/google/callback.php` valida un ID token
firmado para el cliente web que Flutter usa como serverClientId. Si
Google informa la parte autorizada, se admite el cliente web o uno de
los clientes OAuth Android registrados para las firmas de `com.viax.app`.
La lista está en `config/google_oauth.php` y corresponde a ese paquete
en `android/app/google-services.json`. Solo inicia sesión en cuentas existentes
vinculadas al sujeto de Google. Devuelve tokens de acceso y renovación
de VIAX; los access tokens de Google no sirven para autenticarse.
Las altas nuevas se realizan en la Web.

El cliente actualizado usa `/api/health.php`. La ruta usada por versiones
antiguas, `/api/scripts/verify_system_json.php`, apunta exclusivamente al
comprobador de salud y conserva el formato esperado. La ruta
`/api/auth/update_phone.php` requiere un token de sesión móvil y solo
permite completar el teléfono de esa cuenta si aún está vacío.

El respaldo de este corte se identifica en `p0-mobile-backup.txt`.
Las pruebas de identidad, teléfono, renovación y cierre de sesión
se registraron en `p0-mobile-validation.txt`.

El respaldo del ajuste de clientes Android está en
`p0-google-android-backup.txt` y las pruebas de firma, audiencia y
parte autorizada están en `p0-google-android-validation.txt`.

## Seguridad de PHP-FPM

El servicio `viax-php` usa el paquete de Ubuntu 24.04
`php8.3-fpm 8.3.6-0ubuntu0.24.04.14`. El paquete era el candidato más
reciente del repositorio de seguridad el 22 de noviembre de 2026 e
incluye la corrección de CVE-2026-129289. Para CVE-2026-129291 se
deshabilitó `catch_workers_output` en el pool de VIAX mientras
Canonical evalúa la corrección. PHP conserva su registro de errores
en `/srv/viax/shared/logs/php-error.log`.

## Términos y condiciones

`GET /api/legal/current_version.php` publica la versión vigente por rol.
Cuando existe un documento activo en PostgreSQL, se usa su versión y
hash. En los demás casos, el backend calcula una versión a partir del
catálogo de términos y privacidad publicado en la web. El estado de
aceptación de una cuenta requiere su propia sesión. `POST /api/legal/accept.php`
exige el mismo usuario y rol, registra la versión vigente en el historial
inmutable y responde con 409 si la publicación cambió. Repetir el envío
de la misma versión no agrega otro registro.

La app envía su sesión para consultar y registrar la aceptación. Una vez
instalada una versión con esa compatibilidad, las nuevas publicaciones
se obtienen desde el servidor sin actualizar el APK. El middleware de
viajes conserva el requisito de que la publicación esté activa en
PostgreSQL para bloquear una operación por términos pendientes.

## Consultas del panel Empresa

Los endpoints de lectura de perfil, configuración, dashboard,
conductores, balance, comisiones, deuda, reportes y tarifas reciben
la identidad de la sesión y restringen la consulta a su empresa.
Se conservan las rutas con y sin `.php`. Las pruebas de integración
cubrieron cookies de sesión web, PDF y rechazo entre empresas.
Los respaldos se identifican en `p0-legal-backup.txt` y
`p0-company-backup.txt`.

El perfil y la configuración de Empresa admiten cambios autenticados.
Los municipios operativos se guardan en `empresa_municipios_operacion`
con la migración 070. Las demás rutas de consulta del panel conservan su
método de lectura. El respaldo de este ajuste se identifica en
`p0-company-save-backup.txt`.

## Google Places y revisión de Android

El entorno compartido del VPS contiene `GOOGLE_PLACES_API_KEY`.
`GET /api/get_api_keys.php` anuncia `google_places_available` y conserva
vacío el campo de clave anterior. La app consulta
`POST /api/geo/google.php` con su sesión de VIAX. El backend construye
las consultas a Google con operaciones y campos permitidos y limita
las solicitudes por cuenta y globalmente.

`PLAY_REVIEW_USER_ID` señala una cuenta de prueba de pasajero activa.
Su flujo por correo abre la pantalla de contraseña desde un dispositivo
nuevo. Solo el inicio de sesión con contraseña válida emite un token.
Si la versión legal vigente está pendiente, la cuenta sigue el flujo
de consentimiento del backend. Los datos de revisión se mantienen
fuera del repositorio.

## Publicar por SSH

1. Confirmar el commit que se va a publicar y guardar su SHA y digest.
   Para Web, compilar con Node 22, `npm ci` y `npm run build`. Definir
   `VITE_API_URL=/api` y cargar solo configuración pública de Firebase.
   GitHub Actions compila. La publicación al VPS se hace por SCP.
2. Subir el contenido de `dist` a un archivo en `/srv/viax/deployment` y
   extraerlo en `/srv/viax/web/releases/<sha>`. Probar que incluya
   `index.html`, activos, sitemap y robots. Conservar el destino actual.
3. Exportar el Backend desde Git y excluir `vendor` y configuración local.
   Descomprimirlo en `/srv/viax/backend/releases/<sha>`. Ejecutar
   `composer install --no-dev --prefer-dist --no-interaction --no-scripts --no-plugins --optimize-autoloader`,
   `composer check-platform-reqs --no-dev` y `composer audit --locked --no-dev`.
   Para el gateway, reutilizar su lockfile verificado o generar y auditar
   uno en staging cuando cambien sus dependencias. Instalar con
   `npm ci --omit=optional --ignore-scripts`.
4. Enlazar `config/.env`, `storage`, `uploads` y `logs` con sus recursos bajo
   `/srv/viax/shared`. Enlazar `workers/dispatch_worker.log` con el archivo
   persistente correspondiente. Preparar `public-api.map` desde la lista
   revisada. Comparar que cada destino sea un PHP existente y que ningún
   script de diagnóstico o directorio interno quede expuesto.
5. Validar PHP y probar migraciones antes de activar el release. Cambiar
   cada enlace `current` creando un enlace temporal en el mismo directorio
   y reemplazándolo con `mv -T`. Reiniciar las unidades exclusivas de PHP,
   realtime y los workers si cambió su código. Ejecutar `nginx -t` y
   recargar Nginx si cambió el vhost o el mapa de rutas.

No usar scripts históricos de limpieza ni copiar el directorio local
`.git`, archivos `.env`, cachés o builds anteriores. Los permisos de
`backend.env` son `0640` con propietario `root` y grupo `viax`.

## PostgreSQL y respaldo

Los respaldos iniciales y `SHA256SUMS` están en `/srv/viax/backups`.
El dump se restauró en `viax_restore_validation`, con acceso público
revocado, y se compararon el esquema, los conteos y el historial.
El respaldo de archivos conserva `/var/www/viax` y la instalación histórica
continúa en su ruta original.

Para un nuevo cambio, generar otro `pg_dump -Fc` de `viax`, verificar su
digest y restaurarlo en una base aislada antes de aplicar SQL. Comparar el
historial y los datos que afecte la migración. Ejecutar el runner con
`DB_NAME` explícito, desde la versión auditada, manteniendo
`VIAX_ALLOW_DATA_MIGRATIONS=0` como valor de producción. El runner usa el
bloqueo de PostgreSQL y admite los checksums de los dos formatos de fin de
línea históricos.

En el corte inicial se aplicó `047_create_trip_tracking_points_phase2.sql`.
`053_account_deletion_system.sql` y `055_legal_acceptance_system.sql`
quedaron selladas por la política de mutaciones. Los checksums, respaldos
y resultados se registran en `/srv/viax/deployment/migrations-*.txt`.

## Salud, logs y aislamiento

```sh
curl -fsS https://viaxcol.online/api/health.php
curl -fsS http://127.0.0.1:19100/health
systemctl is-active viax-php viax-redis viax-realtime
journalctl -u viax-worker@dispatch -n 30 --no-pager
nginx -t
curl -fsS -o /dev/null https://tracon.online/actuator/health/readiness
curl -fsS -o /dev/null https://tracongames.com/
```

Nginx registra en `/var/log/nginx/viax-*.log`. PHP y sus workers escriben
en `/srv/viax/shared/logs` y el journal. El inventario inicial y final
queda en `/srv/viax/deployment/{preflight,postflight}.txt`. Verificar
los hashes de vhosts ajenos y comparar las identidades, las fechas de
inicio y los montajes de contenedores, además de imágenes, redes y volúmenes.
TRACON conserva su propio PostgreSQL, Redis y workers en Docker.

## Verificación de integraciones

La API de salud comprueba PostgreSQL y Redis. Se probó la emisión de un
token PHP y su aceptación por el gateway WebSocket con una cuenta sintética,
PostgreSQL clonado y Redis de prueba. En producción se verificó el rechazo
de una conexión WebSocket anónima. Se comprobaron la cotización, las
imágenes públicas de R2 y la autenticación SMTP por TLS. El proyecto
Firebase autoriza ambos dominios. Quedan por verificar Google Sign-In,
el envío de correo, FCM y los flujos privados con cuentas de prueba.

## Reversión

Para revertir el corte de sesión Web, tomar los enlaces previos de
`web.prev` y `backend.prev` en el respaldo P0. Retornar de forma atómica
a Web `dd8554e` y Backend `156a6eb`, restaurar el vhost del respaldo,
recargar solo `viax-php`, ejecutar `nginx -t` y recargar Nginx. La versión
histórica de emergencia de Web sigue en `releases/legacy-static-backup`.
Las recuperaciones PostgreSQL se prueban en una base aparte
y requieren reconciliar las escrituras recibidas desde el respaldo antes
de sustituir datos de producción.
