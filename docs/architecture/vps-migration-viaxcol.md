# Migracion de infraestructura Viax al VPS actual

Fecha: 2026-05-30

## Contexto

El VPS actual de produccion de Viax es el Ubuntu LTS 24:

```text
root@168.231.71.225
```

El dominio `viaxcol.online` apunta a este mismo servidor.

El VPS anterior queda solo como referencia historica del origen de migracion:

```text
root@VPS_ANTERIOR
```

Este documento queda como runbook historico de la migracion que llevo la operacion a `168.231.71.225` sin borrar ni apagar el servidor anterior durante el corte.

La app movil queda apuntando por defecto a:

```text
API_BASE_URL=https://viaxcol.online/api
```

`https://viaxcol.online/` sirve el sitio web publico.
El backend expuesto para la app y clientes HTTP queda bajo `https://viaxcol.online/api/`.

## Script operativo historico

El script principal esta en:

```bash
bash scripts/migrate_viax_to_new_vps.sh --dry-run
bash scripts/migrate_viax_to_new_vps.sh --apply
```

Variables admitidas en el proceso historico de migracion:

```bash
SOURCE_HOST=root@VPS_ANTERIOR
TARGET_HOST=root@168.231.71.225
DOMAIN=viaxcol.online
LETSENCRYPT_EMAIL=admin@viaxcol.online
SOURCE_APP_DIR=/var/www/viax
TARGET_APP_DIR=/var/www/viax
```

## Reglas de seguridad

- No ejecutar Git en ningun servidor.
- No borrar ni apagar el servidor origen mientras se valide el nuevo VPS.
- Ejecutar primero `--dry-run` y revisar cada accion.
- Antes de copiar archivos, crear respaldo del destino si ya existe `/var/www/viax`.
- La base de datos destino debe estar vacia; si ya tiene tablas, el script se detiene.
- Redis se migra con snapshot `dump.rdb`; si el destino ya tiene snapshot, se guarda una copia preventiva.
- Las configuraciones de Nginx y Supervisor se copian con `cp -n` para no pisar archivos existentes por defecto.
- La validacion final debe confirmar Redis, Supervisor, Nginx y `health.php`.
- El certificado SSL se solicita con Certbot standalone si aun no existe en `/etc/letsencrypt/live/viaxcol.online/`.

## Alcance

Incluido:

- Paquetes base de Ubuntu 24.04 para Nginx, PHP, PostgreSQL, Redis, Supervisor, Docker, Node y Certbot.
- Certificado Let's Encrypt para `viaxcol.online` y `www.viaxcol.online` cuando no exista.
- Copia de `/var/www/viax`.
- Instalacion optimizada de dependencias PHP del backend cuando exista `composer.json`.
- Copia de configs de `/etc/supervisor/conf.d` y sitios de Nginx.
- Dump y restore de PostgreSQL usando variables del backend.
- Snapshot Redis.
- Instalacion de dependencias Node en `services/*`.
- Rebuild de servicios Docker cuando exista `docker-compose.yml` o `compose.yaml`.
- Arranque de servicios Docker con `docker compose up -d` despues del rebuild.
- Validaciones locales en el nuevo servidor.

No incluido automaticamente:

- Apagar el servidor anterior.
- Borrar datos del servidor anterior.
- Forzar restauracion sobre una base destino con tablas.
- Resolver bloqueos externos de Certbot, limites de Let's Encrypt o problemas de DNS/puerto 80.
- Cambios de DNS posteriores, porque `viaxcol.online` ya quedo apuntando al VPS actual segun el contexto operativo.

## Checklist historico de corte

1. Ejecutar `bash scripts/migrate_viax_to_new_vps.sh --dry-run`.
2. Revisar paquetes, rutas, dominio y servicios detectados.
3. Ejecutar `bash scripts/migrate_viax_to_new_vps.sh --apply`.
4. Validar `redis-cli ping` en el nuevo VPS.
5. Validar `supervisorctl status` en el nuevo VPS.
6. Validar `nginx -t` y HTTPS de `viaxcol.online`.
7. Validar `curl http://127.0.0.1/health.php` en el nuevo VPS.
8. Validar `curl https://viaxcol.online/api/health.php` desde fuera del servidor.
9. Validar endpoints criticos bajo `/api/` con errores de validacion, no errores 5xx.
10. Ejecutar `flutter analyze` despues del cambio de `AppConfig`.
11. Mantener el servidor anterior intacto hasta confirmar estabilidad.

## Estado vigente

- Produccion actual: `root@168.231.71.225`
- Dominio operativo: `viaxcol.online`
- VPS anterior/historico: `root@VPS_ANTERIOR`
