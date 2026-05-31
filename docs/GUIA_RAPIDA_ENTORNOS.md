# Guía Rápida: Entornos Viax

## Local
- Base URL: `http://localhost/viax/backend`
- Emulador Android: `http://10.0.2.2/viax/backend`
- Ruta backend: `C:\laragon\www\viax\backend`

## Producción
- Base URL: `http://168.231.71.225`
- SSH: `ssh root@168.231.71.225`
- Ruta backend: `/var/www/viax/backend`

## Cambio rápido
1. `app_config.dart`: development/production.
2. `API_BASE_URL`:
   - Local: `http://localhost/viax/backend`
   - VPS: `http://168.231.71.225`

## Verificación
- Local: `http://localhost/viax/backend/health.php`
- Producción: `http://168.231.71.225/health.php`

## Comandos clave producción
- `ssh root@168.231.71.225`
- `cd /var/www/viax/backend`
- `composer install --no-dev --optimize-autoloader`
- `php scripts/check_pending_migrations.php`
- `php scripts/run_migrations.php` solo si hay migraciones pendientes
- `curl http://168.231.71.225/health.php`