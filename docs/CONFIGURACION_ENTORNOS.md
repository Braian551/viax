# Configuración de Entornos - Viax

## Entornos soportados
- Local (Laragon): `http://localhost/viax/backend`
- Producción (VPS): `http://168.231.71.225`

## Local (Laragon)
- Ruta backend recomendada: `C:\laragon\www\viax\backend`
- Base de datos local: `viax`
- App Flutter local:
  - Navegador: `http://localhost/viax/backend`
  - Emulador Android: `http://10.0.2.2/viax/backend`
  - Dispositivo físico: `http://<IP_LOCAL>/viax/backend`

## Producción (VPS)
- Host: `168.231.71.225`
- Acceso: `ssh root@168.231.71.225`
- Ruta backend: `/var/www/viax/backend`
- URL backend: `http://168.231.71.225`

## Cambio Local ↔ Producción
1. Backend DB config (`backend/config/database.php`): credenciales local/remota.
2. Flutter env (`lib/src/core/config/app_config.dart`): `Environment.development` o `Environment.production`.
3. Base URL (`API_BASE_URL`):
   - Local: `http://localhost/viax/backend`
  - VPS: `http://168.231.71.225`

## Verificación rápida
- Local:
  - `http://localhost/viax/backend/health.php`
  - `http://localhost/viax/backend/verify_system_json.php`
- Producción:
  - `http://168.231.71.225/health.php`
  - `http://168.231.71.225/verify_system_json.php`

## Checklist de despliegue producción
- [ ] Conexión SSH al VPS
- [ ] Código backend actualizado en `/var/www/viax/backend`
- [ ] `composer install --no-dev --optimize-autoloader`
- [ ] `php scripts/check_pending_migrations.php`
- [ ] `php scripts/run_migrations.php` solo si hay migraciones pendientes
- [ ] `health.php` responde `status: ok`
- [ ] Flujos críticos validados

## Nota histórica
- El VPS anterior ya no es la referencia de producción actual.

## iPhone y perfiles de arranque

Consulta [Configuración de iOS](IOS_PRODUCTION_SETUP.md).
