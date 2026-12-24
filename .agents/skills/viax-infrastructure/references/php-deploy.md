# Despliegue autorizado de PHP

## Antes de operar

1. Confirma la autorización explícita para producción y los archivos incluidos. Verifica el destino SSH y la ruta vigentes en la configuración operativa autorizada. No copies credenciales a la documentación.
2. Comprueba la rama y los cambios del backend local. Separa archivos propios de cambios preexistentes y revisa la sintaxis con `php -l` cuando esté disponible.
3. Revisa las migraciones pendientes y el contenido de `backend/deploy.sh`. El script puede ejecutar migraciones automáticamente. Si hay cambios destructivos o de datos existentes, requieren autorización explícita específica. No ejecutes el script mientras ese alcance esté sin resolver.

## Secuencia

1. Sube únicamente los archivos autorizados y modificados a `/var/www/viax/backend/` mediante el mecanismo SSH/SCP vigente. No ejecutes Git en el servidor.
2. En el directorio del backend, comprueba `php scripts/check_pending_migrations.php`. Ante una respuesta inesperada, detén el despliegue e investiga.
3. Si hay migraciones pendientes autorizadas, usa `php scripts/run_migrations.php` según el procedimiento vigente. No uses el runner legacy en `migrations/`. Si no hay pendientes, omite el runner.
4. Revisa el comportamiento de `deploy.sh` antes de ejecutarlo. Comunica los archivos cambiados mediante `DEPLOY_CHANGED_FILES` con rutas separadas por saltos de línea. El script usa esas rutas para decidir si reinicia workers relacionados con `workers/`, `queue/`, `dispatch/` o `pricing/`.
5. Verifica `redis-cli ping` y `supervisorctl status`. Comprueba que los workers esperados estén activos y revisa el resultado del script. Según la configuración, pueden incluir dispatch, caché de zonas, surge pricing, reposicionamiento y notificaciones push.
6. Verifica el estado HTTP de `http://127.0.0.1/health.php` y los endpoints afectados con comprobaciones seguras autorizadas. Para los flujos afectados, las rutas históricas incluyen `user/create_trip_request.php`, `conductor/update_trip_status.php` y `user/trip_preview.php`. Las pruebas con entradas vacías deben producir validaciones, siempre que se haya confirmado que no crean datos ni disparan acciones reales.

## Cierre

Registra archivos transferidos, migraciones ejecutadas, reinicios y resultados. Si falla un paso, detén las acciones posteriores que dependan de él y comunica el bloqueo y cualquier cambio ya aplicado. No declares completo un despliegue sin sus verificaciones.
