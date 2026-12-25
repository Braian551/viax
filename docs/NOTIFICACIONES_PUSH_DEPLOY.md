# Despliegue y validación de notificaciones push (Viax)

## 1. Requisitos previos

- Backend desplegado con la migración `backend/migrations/027_create_notifications_system.sql` aplicada.
- Backend desplegado con la migración `backend/migrations/069_create_scheduled_push_campaigns.sql` aplicada.
- App Flutter compilando con `firebase_messaging` y `firebase_core`.
- Proyecto Firebase configurado para Android/iOS (archivos de configuración ya presentes en el proyecto).
- Clave de servidor FCM disponible en entorno backend.

## 2. Sistema programado para promociones y engagement

- Las campañas programadas viven en `notificaciones_push`.
- La ejecución diaria por franja queda registrada en `notificaciones_push_ejecuciones` para evitar dobles envíos del mismo minuto.
- La segmentación usa `usuarios.tipo_usuario`, `usuarios.empresa_id` y `usuarios.es_activo`.
- Los horarios `hora_envio` se evalúan en `America/Bogota`, aunque el backend siga trabajando internamente en UTC.
- Las campañas persistidas se guardan también en `notificaciones_usuario` con `referencia_tipo = 'notificacion_push'` y `referencia_id = <campaña>`.
- El contador `enviadas` suma entregas push exitosas por usuario; `abiertas` se sincroniza cuando el usuario marca la notificación como leída.

Tabla principal:

```sql
SELECT id, titulo, rol, tipo, hora_envio, activo, enviadas, abiertas
FROM notificaciones_push
ORDER BY id;
```

### Operación desde panel web admin

- El sitio web admin ahora expone la sección `/admin/broadcasts` para gestionar anuncios de app y campañas push programadas.
- Las campañas push CRUD del panel usan `backend/admin/push_campaigns.php` sobre la tabla `notificaciones_push`.
- Los anuncios remotos de app se guardan en `configuraciones_app` con la clave pública `app_remote_announcements`.
- El payload público esperado es JSON y se publica vía `backend/admin/app_config.php` con esta forma lógica:

```json
{
  "version": 1,
  "updated_at": "2026-05-31T12:00:00Z",
  "announcements": [
    {
      "id": "panel-mantenimiento-critico",
      "enabled": true,
      "priority": 180,
      "type": "maintenance",
      "presentation": "blockingSplash",
      "dismissible": false,
      "audienceRoles": ["all"],
      "versionToken": "mant-2026-05-31",
      "title": "Mantenimiento urgente",
      "message": "La app permanecerá bloqueada mientras termina el cambio de infraestructura."
    }
  ]
}
```

## 3. Configurar variables en VPS

Servidor objetivo:

- `ssh root@168.231.71.225`

Definir una de estas variables (preferir `FCM_SERVER_KEY`):

- `FCM_SERVER_KEY`
- `FIREBASE_SERVER_KEY` (fallback)

Ejemplo (ajustar según tu runtime/proceso):

- `export FCM_SERVER_KEY="TU_SERVER_KEY_FCM"`

Luego reinicia el servicio PHP/web correspondiente para que tome variables de entorno.

## 4. Endpoints disponibles

- `POST /notifications/register_push_token.php`
- `POST /notifications/unregister_push_token.php`

Payload registro:

```json
{
  "usuario_id": 123,
  "token": "fcm_token",
  "plataforma": "android",
  "device_id": "opcional",
  "device_name": "Flutter App"
}
```

Payload desregistro:

```json
{
  "usuario_id": 123,
  "token": "fcm_token"
}
```

## 5. Worker bajo Supervisor

Archivo local:

- `infra/supervisor/notification_push_worker.conf`

Ruta esperada en producción:

- `/etc/supervisor/conf.d/notification_push_worker.conf`

Proceso esperado:

- `viax_notification_push_worker`

Comandos operativos:

```bash
sudo supervisorctl reread
sudo supervisorctl update
sudo supervisorctl restart viax_notification_push_worker
sudo supervisorctl status viax_notification_push_worker
```

## 6. Eventos backend conectados

Se crean notificaciones persistidas y se intenta push para:

- Aceptación de viaje (`accept_trip_request.php`).
- Cambios de estado de viaje (`update_trip_status.php`): llegó, en curso, completada, cancelada.
- Mensaje nuevo de chat (`chat/send_message.php`).
- Aprobación de conductor/documentación (`admin/aprobar_conductor.php`).
- Campañas programadas (`workers/notification_push_worker.php`).

## 7. Smoke test rápido backend (cURL)

Registrar token:

```bash
curl -X POST "https://TU_BACKEND/notifications/register_push_token.php" \
  -H "Content-Type: application/json" \
  -d '{"usuario_id":123,"token":"TOKEN_FCM","plataforma":"android","device_name":"Prueba"}'
```

Esperado:

- `{"success":true,...}`
- fila activa en `tokens_push_usuario`.

Ver campañas programadas para el minuto actual:

```sql
SELECT id, titulo, rol, tipo, hora_envio, activo
FROM notificaciones_push
WHERE activo = TRUE
ORDER BY hora_envio, id;
```

Ver últimas ejecuciones:

```sql
SELECT notificacion_push_id, slot_programado, usuarios_objetivo, notificaciones_creadas, pushes_entregados
FROM notificaciones_push_ejecuciones
ORDER BY slot_programado DESC
LIMIT 20;
```

## 8. Validación E2E en app

1. Iniciar sesión en app con usuario real.
2. Verificar que se registre token (llamado al endpoint de registro).
3. Esperar una franja programada o ajustar temporalmente `hora_envio` de una campaña para la prueba.
4. Confirmar:
   - llega push al dispositivo;
   - aparece registro en `notificaciones_usuario` con referencia a la campaña;
   - pantalla de notificaciones muestra el ítem (y filtros por categoría funcionan).
5. Marcar la notificación como leída y confirmar que `abiertas` sube en `notificaciones_push`.

## 9. Avisos críticos en código

- Las promociones, recordatorios y campañas de engagement deben activarse desde base de datos.
- El registro local en `lib/src/global/announcements/announcement_registry.dart` queda reservado para mantenimiento crítico o avisos bloqueantes de operación.
- La app ahora consulta además `app_remote_announcements` y mezcla esos avisos con el registro local.
- Si el backend/configuración pública falla, la app conserva el fallback crítico en código y sigue pudiendo mostrar avisos bloqueantes locales.

## 10. Troubleshooting rápido

- Si no llega push y sí se crea notificación:
  - revisar que `FCM_SERVER_KEY` esté presente en proceso PHP;
  - validar token activo en `tokens_push_usuario`;
  - verificar preferencias en `configuracion_notificaciones_usuario` (`push_enabled` y flags por tipo).
- Si la campaña no corre a la hora esperada:
  - validar que `hora_envio` esté cargada en hora Colombia;
  - revisar `notificaciones_push_ejecuciones` para descartar reintentos del mismo minuto;
  - confirmar que el proceso `viax_notification_push_worker` esté en `RUNNING`.
- Si no se crea notificación:
  - revisar logs del endpoint de negocio que dispara el evento;
  - validar IDs de usuario destino y estado de viaje.
  - revisar `/var/www/viax/backend/logs/notification_push_worker.log` para campañas programadas.


## Comportamiento móvil cuando APNs aún no entrega un token

En iOS y macOS la app espera el token APNs antes de solicitar el token FCM. Si el usuario desactiva notificaciones sin un token disponible, la app conserva la preferencia y reintenta la desactivación con intervalos crecientes mientras la sesión siga activa. Al volver a activar notificaciones se cancela ese reintento.

La recepción push en dispositivos Apple requiere la configuración de APNs y Firebase correspondiente. En simuladores o dispositivos sin token disponible, el registro puede permanecer pendiente.
