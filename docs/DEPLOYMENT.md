# 🚀 Despliegue Viax - Producción VPS

## Producción oficial
- Host: `168.231.71.225`
- Acceso: `ssh root@168.231.71.225`
- Ruta backend: `/var/www/viax/backend`
- URL backend: `http://168.231.71.225`

## Flujo recomendado de despliegue (backend)
1. Subir cambios por SCP/SSH desde local (sin git en servidor):
   - `./backend/scripts/update_server.sh root@168.231.71.225`
2. Conectarse al servidor para verificación:
   - `ssh root@168.231.71.225`
3. Confirmar que no exista metadata git en backend remoto:
   - `test ! -d /var/www/viax/.git && test ! -d /var/www/viax/backend/.git && echo "OK sin git"`
4. Dependencias y migraciones (si aplica un release manual):
   - `cd /var/www/viax/backend`
   - `composer install --no-dev --optimize-autoloader`
   - `php scripts/check_pending_migrations.php`
   - `php scripts/run_migrations.php` solo si hay `PENDING_MIGRATIONS_FOUND`
5. Permisos:
   - `mkdir -p logs uploads`
   - `chmod 755 logs uploads`

## Verificación post-despliegue
- Health:
   - `curl http://168.231.71.225/health.php`
- Sistema:
   - `curl http://168.231.71.225/verify_system_json.php`

## Configuración Flutter para producción
Ejecutar con:
- `flutter run --dart-define=API_BASE_URL=http://168.231.71.225`

## Notas
- Producción oficial y única: servidor VPS `168.231.71.225`.
- El VPS anterior queda solo como referencia histórica de migración.
- Mantener toda referencia de despliegue y verificación apuntando a este servidor.