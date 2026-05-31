#!/usr/bin/env bash
# Migra infraestructura Viax del VPS actual al VPS nuevo sin borrar el servidor origen.
# Uso seguro:
#   SOURCE_HOST=root@VPS_LEGADO bash scripts/migrate_viax_to_new_vps.sh --dry-run
#   SOURCE_HOST=root@VPS_LEGADO bash scripts/migrate_viax_to_new_vps.sh --apply
#
# Este script esta pensado para ejecutarse desde una terminal tipo bash con ssh/scp disponibles.
# SOURCE_HOST debe indicarse de forma explicita porque la migracion desde el VPS legado
# es un proceso historico y no debe depender de una IP antigua hardcodeada.

set -euo pipefail

SOURCE_HOST="${SOURCE_HOST:-}"
TARGET_HOST="${TARGET_HOST:-root@168.231.71.225}"
DOMAIN="${DOMAIN:-viaxcol.online}"
LETSENCRYPT_EMAIL="${LETSENCRYPT_EMAIL:-admin@$DOMAIN}"
SOURCE_APP_DIR="${SOURCE_APP_DIR:-/var/www/viax}"
TARGET_APP_DIR="${TARGET_APP_DIR:-/var/www/viax}"
SOURCE_APP_PARENT="${SOURCE_APP_DIR%/*}"
SOURCE_APP_BASENAME="${SOURCE_APP_DIR##*/}"
TARGET_APP_PARENT="${TARGET_APP_DIR%/*}"
TARGET_APP_BASENAME="${TARGET_APP_DIR##*/}"
REMOTE_TMP_DIR="${REMOTE_TMP_DIR:-/root/viax_migration_tmp}"
LOCAL_TMP_DIR="${LOCAL_TMP_DIR:-/tmp/viax_migration}"
MODE="${1:---dry-run}"
SSH_OPTS=(-o StrictHostKeyChecking=accept-new)
SCP_OPTS=(-o StrictHostKeyChecking=accept-new)

if [[ "$MODE" != "--dry-run" && "$MODE" != "--apply" ]]; then
  echo "Uso: $0 --dry-run | --apply"
  exit 2
fi

if [[ -z "$SOURCE_HOST" ]]; then
  echo "Debes definir SOURCE_HOST con el VPS legado de origen para usar este script historico."
  exit 2
fi

APPLY=0
if [[ "$MODE" == "--apply" ]]; then
  APPLY=1
fi

log() {
  printf '\n[%s] %s\n' "$(clock_now)" "$*"
}

clock_now() {
  if [[ -x /usr/bin/date ]]; then
    /usr/bin/date +%H:%M:%S
  else
    printf 'hora-local'
  fi
}

stamp_now() {
  if [[ -x /usr/bin/date ]]; then
    /usr/bin/date +%Y%m%d_%H%M%S
  else
    printf 'manual_timestamp'
  fi
}

run_local() {
  if [[ "$APPLY" -eq 1 ]]; then
    "$@"
  else
    printf 'DRY-RUN local:'
    printf ' %q' "$@"
    printf '\n'
  fi
}

run_remote() {
  local host="$1"
  shift
  if [[ "$APPLY" -eq 1 ]]; then
    ssh "${SSH_OPTS[@]}" "$host" "$@"
  else
    printf 'DRY-RUN remote %s: %s\n' "$host" "$*"
  fi
}

require_tool() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Falta herramienta local requerida: $1"
    exit 1
  }
}

assert_remote_connection() {
  local host="$1"
  log "Verificando SSH con $host"
  run_remote "$host" "echo connected"
}

install_target_packages() {
  log "Preparando paquetes base en $TARGET_HOST"
  run_remote "$TARGET_HOST" "export DEBIAN_FRONTEND=noninteractive; apt-get update && apt-get install -y sudo nginx supervisor redis-server postgresql postgresql-client php php-cli php-fpm php-pgsql php-curl php-mbstring php-xml php-zip php-gd php-redis unzip curl ca-certificates gnupg lsb-release rsync nodejs npm composer certbot python3-certbot-nginx"
  run_remote "$TARGET_HOST" "if ! command -v docker >/dev/null 2>&1; then export DEBIAN_FRONTEND=noninteractive; apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; fi"
  run_remote "$TARGET_HOST" "systemctl enable --now nginx supervisor redis-server postgresql; if command -v docker >/dev/null 2>&1; then systemctl enable --now docker; fi"
}

ensure_ssl_certificate() {
  log "Preparando certificado SSL para $DOMAIN si aun no existe"
  run_remote "$TARGET_HOST" "if [ ! -f '/etc/letsencrypt/live/$DOMAIN/fullchain.pem' ]; then systemctl stop nginx || true; certbot certonly --standalone --non-interactive --agree-tos -m '$LETSENCRYPT_EMAIL' -d '$DOMAIN' -d 'www.$DOMAIN'; systemctl start nginx || true; else echo 'Certificado existente para $DOMAIN'; fi"
}

extract_source_db_env() {
  log "Leyendo variables de base de datos desde el origen"
  run_remote "$SOURCE_HOST" "cd '$SOURCE_APP_DIR/backend' && php -r 'require \"config/bootstrap.php\"; echo \"DB_HOST=\" . env_value(\"DB_HOST\", \"localhost\") . \"\n\" . \"DB_PORT=\" . env_value(\"DB_PORT\", \"5432\") . \"\n\" . \"DB_NAME=\" . env_value(\"DB_NAME\", \"viax\") . \"\n\" . \"DB_USER=\" . env_value(\"DB_USER\", \"postgres\") . \"\n\" . \"DB_PASS_SET=\" . (env_value(\"DB_PASS\", \"\") !== \"\" ? \"yes\" : \"no\") . \"\n\";'"
}

backup_target_before_changes() {
  log "Creando respaldo preventivo del destino antes de copiar archivos"
  run_remote "$TARGET_HOST" "mkdir -p '$REMOTE_TMP_DIR/backups'; if [ -d '$TARGET_APP_DIR' ]; then TMP_FILE=\$(mktemp); tar -czf \"\$TMP_FILE\" -C '$TARGET_APP_PARENT' '$TARGET_APP_BASENAME'; gzip -t \"\$TMP_FILE\"; file \"\$TMP_FILE\"; du -h \"\$TMP_FILE\"; mv \"\$TMP_FILE\" '$REMOTE_TMP_DIR/backups/viax_target_before_migration.tar.gz'; fi"
}

copy_application_tree() {
  log "Copiando /var/www/viax del origen al destino sin borrar el origen"
  run_remote "$TARGET_HOST" "mkdir -p '$TARGET_APP_PARENT'"
  if [[ "$APPLY" -eq 1 ]]; then
    ssh "${SSH_OPTS[@]}" "$SOURCE_HOST" "tar -C '$SOURCE_APP_PARENT' -czf - '$SOURCE_APP_BASENAME'" | ssh "${SSH_OPTS[@]}" "$TARGET_HOST" "tar -C '$TARGET_APP_PARENT' -xzf -"
  else
    echo "DRY-RUN stream: ssh $SOURCE_HOST tar ... | ssh $TARGET_HOST tar ..."
  fi
  run_remote "$TARGET_HOST" "chown -R www-data:www-data '$TARGET_APP_DIR/backend' 2>/dev/null || true; find '$TARGET_APP_DIR' -type d -name logs -exec chmod 775 {} + 2>/dev/null || true"
  run_remote "$TARGET_HOST" "if [ -f '$TARGET_APP_DIR/backend/composer.json' ]; then cd '$TARGET_APP_DIR/backend' && composer install --no-dev --optimize-autoloader; fi"
}

copy_system_configs() {
  log "Copiando configuraciones de Nginx y Supervisor"
  run_remote "$TARGET_HOST" "mkdir -p '$REMOTE_TMP_DIR/configs' /etc/supervisor/conf.d /etc/nginx/sites-available /etc/nginx/sites-enabled /var/log/viax /var/log/supervisor"
  if [[ "$APPLY" -eq 1 ]]; then
    ssh "${SSH_OPTS[@]}" "$SOURCE_HOST" "tar -czf - /etc/supervisor/conf.d /etc/nginx/sites-available /etc/nginx/sites-enabled 2>/dev/null" | ssh "${SSH_OPTS[@]}" "$TARGET_HOST" "tar -C '$REMOTE_TMP_DIR/configs' -xzf -"
  else
    echo "DRY-RUN stream: copiar /etc/supervisor/conf.d y /etc/nginx/sites-* desde origen"
  fi
  run_remote "$TARGET_HOST" "if [ -d '$REMOTE_TMP_DIR/configs/etc/supervisor/conf.d' ]; then cp -n '$REMOTE_TMP_DIR/configs/etc/supervisor/conf.d/'*.conf /etc/supervisor/conf.d/ 2>/dev/null || true; fi"
  run_remote "$TARGET_HOST" "if [ -d '$REMOTE_TMP_DIR/configs/etc/nginx/sites-available' ]; then cp -n '$REMOTE_TMP_DIR/configs/etc/nginx/sites-available/'* /etc/nginx/sites-available/ 2>/dev/null || true; fi"
  run_remote "$TARGET_HOST" "if [ -d '$REMOTE_TMP_DIR/configs/etc/nginx/sites-enabled' ]; then cp -n '$REMOTE_TMP_DIR/configs/etc/nginx/sites-enabled/'* /etc/nginx/sites-enabled/ 2>/dev/null || true; fi"
  run_remote "$TARGET_HOST" "if [ -f /etc/nginx/sites-enabled/default ] && [ -f /etc/nginx/sites-enabled/viax ]; then rm -f /etc/nginx/sites-enabled/default; fi"
  run_remote "$TARGET_HOST" "chown -R www-data:www-data /var/log/viax 2>/dev/null || true"
}

dump_and_restore_postgres() {
  log "Migrando PostgreSQL con dump validado"
  local stamp
  stamp="$(stamp_now)"
  local dump_name="viax_postgres_${stamp}.sql"
  local local_dump="$LOCAL_TMP_DIR/$dump_name"
  local target_dump="/tmp/$dump_name"

  run_local mkdir -p "$LOCAL_TMP_DIR"
  run_remote "$SOURCE_HOST" "mkdir -p '$REMOTE_TMP_DIR'; cd '$SOURCE_APP_DIR/backend' && DB_HOST=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_HOST\", \"localhost\");') && DB_PORT=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_PORT\", \"5432\");') && DB_NAME=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_NAME\", \"viax\");') && DB_USER=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_USER\", \"postgres\");') && DB_PASS=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_PASS\", \"\");') && PGPASSWORD=\"\$DB_PASS\" pg_dump --format=plain --no-owner --no-privileges -h \"\$DB_HOST\" -p \"\$DB_PORT\" -U \"\$DB_USER\" -d \"\$DB_NAME\" -f '$REMOTE_TMP_DIR/$dump_name' && test -s '$REMOTE_TMP_DIR/$dump_name' && grep -q 'PostgreSQL database dump' '$REMOTE_TMP_DIR/$dump_name' && du -h '$REMOTE_TMP_DIR/$dump_name'"

  if [[ "$APPLY" -eq 1 ]]; then
    scp "${SCP_OPTS[@]}" "$SOURCE_HOST:$REMOTE_TMP_DIR/$dump_name" "$local_dump"
    scp "${SCP_OPTS[@]}" "$local_dump" "$TARGET_HOST:$target_dump"
  else
    echo "DRY-RUN scp: $SOURCE_HOST:$REMOTE_TMP_DIR/$dump_name -> $TARGET_HOST:$target_dump"
  fi

  run_remote "$TARGET_HOST" "cd '$TARGET_APP_DIR/backend' && DB_NAME=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_NAME\", \"viax\");') && DB_USER=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_USER\", \"postgres\");') && DB_PASS=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_PASS\", \"\");') && sudo -u postgres psql -tc \"SELECT 1 FROM pg_roles WHERE rolname='\$DB_USER'\" | grep -q 1 || sudo -u postgres psql -c \"CREATE ROLE \\\"\$DB_USER\\\" WITH LOGIN PASSWORD '\$DB_PASS';\" && sudo -u postgres psql -tc \"SELECT 1 FROM pg_database WHERE datname='\$DB_NAME'\" | grep -q 1 || sudo -u postgres createdb -O \"\$DB_USER\" \"\$DB_NAME\""
  run_remote "$TARGET_HOST" "cd '$TARGET_APP_DIR/backend' && DB_NAME=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_NAME\", \"viax\");') && TABLE_COUNT=\$(sudo -u postgres psql -d \"\$DB_NAME\" -tAc \"SELECT count(*) FROM information_schema.tables WHERE table_schema='public';\") && if [ \"\$TABLE_COUNT\" != \"0\" ]; then echo \"ABORTADO: la base destino ya tiene \$TABLE_COUNT tablas\"; exit 3; fi"
  run_remote "$TARGET_HOST" "sed -i '/transaction_timeout/d' '$target_dump' && cd '$TARGET_APP_DIR/backend' && DB_NAME=\$(php -r 'require \"config/bootstrap.php\"; echo env_value(\"DB_NAME\", \"viax\");') && sudo -u postgres psql -v ON_ERROR_STOP=1 -d \"\$DB_NAME\" -f '$target_dump'"
}

copy_redis_snapshot() {
  log "Migrando snapshot Redis sin tocar Redis del origen"
  run_remote "$SOURCE_HOST" "redis-cli ping && redis-cli SAVE && ls -lh /var/lib/redis/dump.rdb"
  run_remote "$TARGET_HOST" "mkdir -p '$REMOTE_TMP_DIR/redis'; if [ -f /var/lib/redis/dump.rdb ]; then cp -n /var/lib/redis/dump.rdb '$REMOTE_TMP_DIR/redis/dump.target.before.rdb'; fi"
  if [[ "$APPLY" -eq 1 ]]; then
    scp "${SCP_OPTS[@]}" "$SOURCE_HOST:/var/lib/redis/dump.rdb" "$LOCAL_TMP_DIR/dump.rdb"
    scp "${SCP_OPTS[@]}" "$LOCAL_TMP_DIR/dump.rdb" "$TARGET_HOST:$REMOTE_TMP_DIR/redis/dump.rdb"
  else
    echo "DRY-RUN scp: Redis dump.rdb origen -> destino"
  fi
  run_remote "$TARGET_HOST" "systemctl stop redis-server && cp '$REMOTE_TMP_DIR/redis/dump.rdb' /var/lib/redis/dump.rdb && chown redis:redis /var/lib/redis/dump.rdb && systemctl start redis-server && redis-cli ping"
}

install_node_dependencies() {
  log "Instalando dependencias Node y reconstruyendo servicios Docker si aplica"
  run_remote "$TARGET_HOST" "for service_dir in '$TARGET_APP_DIR'/services/*; do [ -d \"\$service_dir\" ] || continue; if [ -f \"\$service_dir/package.json\" ]; then cd \"\$service_dir\" && npm ci --omit=dev || npm install --omit=dev; fi; if [ -f \"\$service_dir/docker-compose.yml\" ] || [ -f \"\$service_dir/compose.yaml\" ]; then cd \"\$service_dir\" && docker compose build && docker compose up -d; fi; done"
}

reload_services_and_verify() {
  log "Recargando servicios y validando salud"
  run_remote "$TARGET_HOST" "supervisorctl reread && supervisorctl update || true"
  run_remote "$TARGET_HOST" "systemctl restart php8.3-fpm || systemctl restart php-fpm || true"
  run_remote "$TARGET_HOST" "nginx -t && systemctl reload nginx"
  run_remote "$TARGET_HOST" "redis-cli ping"
  run_remote "$TARGET_HOST" "supervisorctl status || true"
  run_remote "$TARGET_HOST" "curl -sS -o /dev/null -w 'health_local=%{http_code}\n' http://127.0.0.1/health.php || true"
  run_remote "$TARGET_HOST" "curl -sS -I 'https://$DOMAIN' | head -n 20 || true"
}

main() {
  require_tool ssh
  require_tool scp

  log "Modo: $MODE"
  log "Origen: $SOURCE_HOST"
  log "Destino: $TARGET_HOST"
  log "Dominio: $DOMAIN"

  assert_remote_connection "$SOURCE_HOST"
  assert_remote_connection "$TARGET_HOST"
  extract_source_db_env
  install_target_packages
  ensure_ssl_certificate
  backup_target_before_changes
  copy_application_tree
  copy_system_configs
  dump_and_restore_postgres
  copy_redis_snapshot
  install_node_dependencies
  reload_services_and_verify

  log "Migracion preparada. Revisar salud, SSL, workers y endpoints antes de apagar o cambiar algo del servidor origen."
}

main "$@"
