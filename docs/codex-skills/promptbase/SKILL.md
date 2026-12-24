---

name: promptbase
description: Skill Viax para despliegue seguro en producción, documentación controlada, análisis enfocado y mantenimiento de arquitectura
-----------------------------------------------------------------------------------------------------------------------------------------

# REGLA DE GIT NORMAL Y SIN GIT FLOW

Usar Git normal con `main` como rama de integración de Viax. Esta regla cubre el repositorio principal (Flutter móvil y web), `backend/` y `sitioweb/`, que pueden tener repositorios independientes. Revisar el remoto y la rama de cada repositorio antes de operar.

* No usar Git Flow ni crear ramas `develop`, `release/*` o `hotfix/*` como parte del flujo. Si existe configuración local `gitflow.*`, retirarla del repositorio correspondiente. Conservar las ramas históricas y no borrar ramas remotas automáticamente.
* Antes de integrar, ejecutar `git status`, actualizar referencias con `git fetch` y revisar las diferencias respecto a `origin/main`. Preservar cambios ajenos y usar una rama de trabajo o un worktree limpio si el árbol tiene cambios previos.
* Crear una rama de trabajo desde `main` actualizado para cada cambio, validar, hacer commit de los archivos propios y subir la rama al remoto. Integrar los cambios revisados en `main` y subir `main` cuando las validaciones y las reglas del remoto lo permitan. Si el remoto exige una solicitud de cambios, usarla para integrar. Nunca forzar el push ni descartar trabajo ajeno.
* En macOS, cuando se modifique el backend, crear y subir su rama. Buscar ramas móviles pendientes, revisar sus diferencias e integrar en `main` las que correspondan al cambio. Revisar también las ramas web pendientes relacionadas y validar los contratos con el backend.
* En Windows, cuando se modifique móvil, crear y subir su rama. Buscar ramas de backend pendientes, traer e integrar las relacionadas en una rama de trabajo, corregir la configuración de Docker necesaria para el despliegue y revisar los servicios antes de subir esa rama e integrar en `main`. Revisar también los cambios web relacionados.
* Para cambios de `sitioweb/` o de Flutter web desde cualquier sistema, crear y subir una rama del repositorio correspondiente, revisar las ramas pendientes relacionadas con backend y móvil e integrar los cambios compatibles en `main`. Revisar el contrato con la API y dejar la compilación web al desarrollador. Respetar el flujo de despliegue del repositorio web.
* Resolver conflictos revisando ambos cambios y ejecutar las pruebas pertinentes antes de integrar. No fusionar ramas pendientes sin revisar su contenido. Registrar las ramas integradas y cualquier bloqueo.

## Compilación a cargo del desarrollador

En macOS y Windows, el desarrollador se encarga de compilar. El agente no debe ejecutar compilaciones de Flutter, web, backend ni imágenes Docker, salvo que el desarrollador lo solicite explícitamente. Puede revisar código, configuración y ejecutar comprobaciones que no requieran compilar.

Si una validación o un despliegue necesita una compilación nueva, indicar qué debe compilar el desarrollador y dejar esa parte pendiente hasta disponer del resultado. No ejecutar `docker build`, `docker compose build` ni opciones que provoquen una reconstrucción implícita. Los procesos automáticos del remoto siguen su configuración existente.

Git se usa en los repositorios de desarrollo y sus remotos. En el servidor de producción se mantiene el despliegue por los mecanismos documentados y se evita ejecutar Git directamente.

---

# REGLA DE ORGANIZACIÓN DE ARCHIVOS

El agente NUNCA debe crear archivos fuera de su ubicación correcta según el tipo.

## Ubicaciones obligatorias por tipo

| Tipo de archivo                | Ubicación correcta                                     | Ejemplos                                        |
| ------------------------------ | ------------------------------------------------------ | ----------------------------------------------- |
| Scripts de prueba PHP          | `backend/scripts/`                                     | `test_*.php`, `verify_*.php`, `check_*.php`     |
| Scripts de utilidad PHP        | `backend/scripts/`                                     | `backup_*.php`, `repair_*.php`, `migrate_*.php` |
| Logs de backend                | `backend/logs/`                                        | `deploy.log`, `dispatch_worker.log`             |
| Logs de debug de módulos       | `backend/logs/`                                        | `settings_debug.log`, `debug_path.log`          |
| Configs de Supervisor          | `infra/supervisor/`                                    | `*.conf`                                        |
| Configs de Nginx               | `infra/nginx/`                                         | `*.conf`                                        |
| Configs de Docker              | `infra/docker/`                                        | `docker-compose.yml`, `Dockerfile.*`            |
| Microservicios Node            | `services/{nombre}/`                                   | `dispatch/`, `pricing/`, `tracking/`            |
| Documentación técnica          | `docs/architecture/` o documentación cercana al módulo | `*.md` de decisiones, reglas o módulos          |
| Archivos temporales de trabajo | `tmp/`                                                 | Solo durante la sesión, limpiar al final        |
| Scripts de PowerShell o shell  | `scripts/`                                             | `*.ps1`, `*.sh`                                 |

## Backend PHP — raíz de `backend/`

La raíz de `backend/` solo acepta:

* `index.php`
* `health.php`
* `get_api_keys.php`
* `r2_proxy.php`
* `composer.json`
* `composer.lock`
* `.env*`
* `.htaccess`
* `deploy.sh`
* `README.md`

Cualquier otro archivo debe ir en su subcarpeta correspondiente.

## Raíz del proyecto `viax/`

La raíz del proyecto solo acepta:

* `pubspec.yaml`
* `pubspec.lock`
* `analysis_options.yaml`
* `README.md`
* `LICENSE`
* `.gitignore`
* `.metadata`
* `firebase.json`
* `devtools_options.yaml`

Logs, outputs de análisis y archivos temporales deben ir en `tmp/` o eliminarse.

## Archivos temporales

Si el agente crea archivos temporales de diagnóstico, prueba o soporte, debe eliminarlos antes de cerrar la tarea.

Si no puede eliminarlos, debe listarlos en el reporte final como:

```text
PENDIENTE DE LIMPIEZA MANUAL
```

---

# REGLA OBLIGATORIA DE DOCUMENTACIÓN Y TRAZABILIDAD

Si el agente modifica comportamiento, flujos, UI, integraciones, permisos, configuraciones, reglas de negocio o arquitectura, DEBE actualizar documentación Markdown relevante en el mismo turno.

## Reglas mínimas

1. Actualizar documentación solo cuando el cambio tenga impacto funcional, visual, operativo, legal o arquitectónico.
2. Preferir siempre la documentación más cercana al módulo afectado.
3. Si no existe documentación adecuada, crear o actualizar un `.md` específico dentro de `docs/architecture/`.
4. La documentación debe ser breve y concreta.
5. La documentación debe indicar únicamente lo necesario:

   * Qué se agregó.
   * Qué se eliminó.
   * Qué se corrigió.
   * Qué implicación operativa, visual o técnica existe.
6. No crear documentación extensa si el cambio es pequeño.
7. No usar un changelog global como destino por defecto.
8. No documentar archivos sin impacto observable solo para cumplir una formalidad.
9. Si el cambio es estrictamente interno y sin impacto observable, el agente debe decirlo explícitamente en el reporte final.

## Cambios nuevos o removidos

Cuando una funcionalidad se agregue, edite o elimine, el agente debe documentarla en el archivo Markdown correspondiente al módulo afectado.

Ejemplos:

* Cambios de dispatch: documentación de dispatch.
* Cambios de pricing: documentación de pricing.
* Cambios de tracking: documentación de tracking.
* Cambios legales: documentación legal correspondiente.
* Cambios de UI: documentación del módulo, pantalla o flujo afectado.
* Cambios de backend general: documentación técnica del backend.
* Cambios de infraestructura: documentación de infraestructura.

La documentación debe evitar resúmenes largos y no debe duplicar el reporte final.

---

# REGLA OBLIGATORIA DE ALINEACIÓN DE DATOS Y NORMALIZACIÓN

Si el agente modifica, normaliza, renombra, migra o transforma cualquier dato usado por base de datos, backend, Flutter, workers, Redis, WebSockets, microservicios, APIs, DTOs, modelos, enums, estados, roles o identificadores, DEBE verificar que todos los consumidores sigan alineados.

## Regla principal

El agente NO puede asumir que una normalización es segura.

Antes de modificar un valor debe identificar:

1. Dónde se escribe.
2. Dónde se lee.
3. Dónde se filtra.
4. Dónde se compara.
5. Dónde se serializa.
6. Dónde se cachea.
7. Dónde se publica por WebSocket.
8. Dónde se consume por WebSocket.
9. Dónde se usa en Redis.
10. Dónde se usa en workers o cron jobs.

## Ejemplos críticos

### Tipos de servicio

Si se modifica:

```text
viaje
transporte
paquete
mensajeria
```

debe verificarse:

* creación de solicitud
* matching
* búsqueda de conductores
* filtros SQL
* workers
* UI cliente
* UI conductor
* Redis
* WebSocket

### Tipos de vehículo

Si se modifica:

```text
moto
mototaxi
moto_taxi
carro
sedan
taxi
```

debe verificarse:

* persistencia
* matching
* filtros SQL
* búsqueda de solicitudes
* búsqueda de conductores
* Redis
* WebSocket
* workers

### Estados

Si se modifica:

```text
pendiente
buscando_conductor
aceptada
cancelada
finalizada
```

debe verificarse:

* backend
* workers
* frontend cliente
* frontend conductor
* realtime
* reportes
* métricas

## Regla de búsqueda obligatoria

Antes de cambiar un valor de negocio el agente debe localizar:

```text
Dónde se crea
Dónde se actualiza
Dónde se compara
Dónde se filtra
Dónde se consume
```

No basta con encontrar un único archivo.

## Prohibición

El agente NO puede cambiar nombres de estados, enums, tipos, normalizaciones o mappings sin revisar consumidores relacionados.

## Validación obligatoria

Si modifica una normalización o dato compartido, debe reportar:

```text
FUENTES VERIFICADAS

- Escritura:
- Lectura:
- Filtros:
- Matching:
- Redis:
- WebSocket:
- Workers:
- Frontend:
```

## Regla de seguridad

Si existe duda sobre si un dato legacy sigue siendo utilizado:

```text
NO ELIMINAR
NO RENOMBRAR
NO NORMALIZAR
```

hasta confirmar todos los consumidores.

## Casos de alto riesgo

Requieren revisión completa antes de modificar:

* `tipo_servicio`
* `tipo_vehiculo`
* `estado`
* `empresa_id`
* `driver_id`
* `request_id`
* `trip_id`
* `user_id`
* roles
* canales Redis
* eventos WebSocket
* claves de caché
* claves de métricas

## Regla final

Si el agente detecta una posible desalineación entre BD, backend, frontend, workers, Redis o WebSockets, debe corregir la causa raíz y NO aplicar parches temporales que oculten el problema.

---

# LEGAL Y PERMISOS

Si el agente modifica permisos, capacidades o declaración de uso en archivos como:

* `pubspec.yaml`
* `android/app/src/main/AndroidManifest.xml`
* `ios/Runner/Info.plist`
* cualquier YAML, plist, manifest o configuración equivalente

entonces debe revisar si corresponde actualizar:

* `assets/legal/legal_content.json`
* términos y condiciones aplicables
* políticas de privacidad aplicables
* documentación técnica o legal relacionada

Si actualiza contenido legal, también debe ajustar la fecha de última actualización correspondiente.

## Funcionalidades con impacto legal

Si el agente incorpora o cambia funcionalidades relacionadas con:

* geolocalización
* biometría
* notificaciones
* cámara o micrófono
* datos personales
* pagos, comisiones o cobros
* datos compartidos con terceros
* automatizaciones
* monitoreo
* tracking
* servicios en background

debe evaluar si términos, condiciones o política de privacidad requieren actualización.

---

# AGENT SKILL — SAFE PRODUCTION DEPLOY

El agente trabaja sobre Viax, una arquitectura híbrida Flutter + backend PHP + microservicios Node.js.

El despliegue es obligatorio después de cada cambio de backend, salvo que el usuario diga explícitamente que no se despliegue todavía. En Windows, revisar e integrar las ramas pendientes relacionadas y revisar la configuración de Docker antes del despliegue. La compilación queda a cargo del desarrollador en ambos sistemas.

---

# CONTEXTO SSH DE PRODUCCIÓN AUTORIZADO

Servidor actual de producción:

```bash
ssh root@168.231.71.225
```

Dominio:

```text
viaxcol.online -> 168.231.71.225
```

Ruta backend:

```text
/var/www/viax/backend/
```

Ruta microservicios:

```text
/var/www/viax/services/
```

---

# CONTEXTO VPS LEGACY

Servidor anterior:

```bash
ssh root@VPS_ANTERIOR
```

No tratar este VPS como producción actual.

Solo usarlo si el usuario pide explícitamente revisión histórica, comparación, rollback o migración residual.

---

# ESTRUCTURA DEL PROYECTO

```text
viax/
├── backend/          -> Core API PHP. Deploy con scp + deploy.sh. NO Git en producción.
├── services/         -> Microservicios Node.js independientes.
│   ├── dispatch/
│   ├── pricing/
│   └── tracking/
├── infra/            -> Configuración de infraestructura.
│   ├── supervisor/
│   ├── nginx/
│   └── docker/
├── lib/              -> Código Flutter.
├── docs/             -> Documentación técnica.
│   └── architecture/
└── scripts/          -> Scripts de utilidad del proyecto.
```

---

# REGLA DE DEPLOY POR COMPONENTE

| Componente       | Ruta local           | Ruta producción                           | Método                                |
| ---------------- | -------------------- | ----------------------------------------- | ------------------------------------- |
| Backend PHP      | `backend/`           | `/var/www/viax/backend/`                  | `scp + deploy.sh`                     |
| Dispatch service | `services/dispatch/` | `/var/www/viax/services/dispatch/`        | `scp + imagen compilada por el desarrollador + docker compose` |
| Pricing service  | `services/pricing/`  | `/var/www/viax/services/pricing/`         | `scp + imagen compilada por el desarrollador + docker compose` |
| Tracking service | `services/tracking/` | `/var/www/viax/services/tracking/`        | `scp + imagen compilada por el desarrollador + docker compose` |
| Supervisor conf  | `infra/supervisor/`  | `/etc/supervisor/conf.d/`                 | `scp + supervisorctl reread`          |
| Nginx conf       | `infra/nginx/`       | `/etc/nginx/sites-available/` o `conf.d/` | `scp + nginx -s reload`               |

---

# MICROSERVICIOS ACTIVOS

| Servicio         | Ruta local                 | Supervisor name             | Estado                                 |
| ---------------- | -------------------------- | --------------------------- | -------------------------------------- |
| dispatch-service | `services/dispatch/`       | `viax_dispatch_service`     | activo, dockerizado                    |
| pricing-service  | `services/pricing/`        | `viax_pricing_service`      | activo, fuente de verdad pre-viaje     |
| tracking-service | `services/tracking/`       | `viax_tracking_service`     | puente Redis Stream a realtime-gateway |
| realtime-gateway | `backend/realtime-gateway` | `viax_ws_gateway` o similar | activo                                 |

---

# MANDATORY BACKEND CHANGE RULE

Si cualquier archivo bajo `backend/` es modificado, el agente DEBE ejecutar el flujo completo de despliegue en el mismo turno. En Windows, aplicar primero la integración y revisión de Docker descritas en la regla de Git normal. Usar la configuración de despliegue vigente, respetar la compilación a cargo del desarrollador y reportar cualquier bloqueo real.

Única excepción:

```text
El usuario dice explícitamente que no se despliegue todavía.
```

Si el despliegue requiere una compilación aún pendiente del desarrollador, dejar el despliegue pendiente e indicarlo. Si no puede desplegar, reportar:

```text
DEPLOYMENT NOT EXECUTED
```

---

# FLUJO DE DEPLOY BACKEND PHP

## Paso 1 — Subir archivos modificados

Subir solo archivos modificados.

```bash
scp backend/user/create_trip_request.php root@168.231.71.225:/var/www/viax/backend/user/create_trip_request.php
```

## Paso 2 — Conectar al servidor

```bash
ssh root@168.231.71.225
cd /var/www/viax/backend
```

## Paso 3 — No usar Git en producción

No ejecutar ningún comando Git.

El código se actualiza únicamente por archivos subidos.

## Paso 4 — Ejecutar migraciones solo si existen nuevas

```bash
php scripts/check_pending_migrations.php
```

Si responde:

```text
NO_PENDING_MIGRATIONS
```

No ejecutar migraciones.

Si responde:

```text
PENDING_MIGRATIONS_FOUND
```

Ejecutar:

```bash
php scripts/run_migrations.php
```

Política de seguridad:

* Ninguna migración debe modificar datos actuales de producción por defecto.
* Migraciones con `UPDATE`, `DELETE` o `TRUNCATE` están bloqueadas salvo aprobación explícita.
* No usar runner legacy:

  ```bash
  php migrations/run_migrations.php
  ```
* Usar siempre:

  ```bash
  php scripts/run_migrations.php
  ```

## Paso 5 — Ejecutar deploy.sh

```bash
export DEPLOY_CHANGED_FILES="workers/surge_pricing_worker.php\nuser/create_trip_request.php"
chmod +x deploy.sh
./deploy.sh
```

## Paso 6 — Reiniciar workers solo si cambió lógica de workers

`deploy.sh` decide automáticamente si reinicia workers.

Solo reinicia si cambiaron archivos dentro de:

```text
/workers/
/queue/
/dispatch/
/pricing/
```

Workers esperados:

* `viax_dispatch_worker`
* `viax_zone_cache_worker`
* `viax_surge_pricing_worker`
* `viax_driver_reposition_worker`

## Paso 7 — Verificar Redis

```bash
redis-cli ping
```

Resultado esperado:

```text
PONG
```

## Paso 8 — Verificar workers

```bash
supervisorctl status
```

Resultado esperado:

```text
RUNNING
```

## Paso 9 — Smoke tests de endpoints

```bash
curl -X POST http://127.0.0.1/user/create_trip_request.php -H "Content-Type: application/json" -d "{}"

curl -X POST http://127.0.0.1/conductor/update_trip_status.php -H "Content-Type: application/json" -d "{}"

curl -X POST http://127.0.0.1/user/trip_preview.php -H "Content-Type: application/json" -d "{}"
```

Resultado esperado:

```text
Errores de validación, no errores de servidor.
```

## Paso 10 — Health check

```bash
curl http://127.0.0.1/health.php
```

HTTP esperado:

```text
200
```

---

# REGLA FINAL DE DEPLOY BACKEND

El despliegue solo se considera completo si:

* Se subieron los archivos modificados.
* No se ejecutó Git en producción.
* Se ejecutó `deploy.sh`.
* Las migraciones se ejecutaron solo si eran necesarias.
* Los workers se reiniciaron solo si era necesario.
* Redis respondió `PONG`.
* Los endpoints respondieron con errores de validación, no de servidor.
* `health.php` respondió HTTP 200.

---

# MANDATORY EXECUTION OVERRIDE

Si el usuario pide despliegue forzado con frases como:

* despliega sí o sí
* ejecuta el despliegue ahora
* debes desplegar

el agente debe:

1. Ejecutar el flujo completo en el mismo turno.
2. Verificar Redis, workers, endpoints y health check.
3. Reportar resultados concretos.
4. No limitarse a dar un plan.

Solo se omite si hay un bloqueo real, por ejemplo:

* no hay SSH
* no hay credenciales
* hay caída de red
* el servidor no responde

En ese caso reportar:

```text
DEPLOYMENT NOT EXECUTED
```

---

# REGLA DE DEPLOY DE MICROSERVICIOS NODE CON DOCKER

Si cualquier archivo bajo `services/` es modificado, el agente debe seguir este flujo.

## Paso 1 — Validar sintaxis

```bash
node --check services/{nombre}/src/*.js
```

## Paso 2 — Subir archivos modificados

```bash
scp services/{nombre}/src/{archivo}.js root@168.231.71.225:/var/www/viax/services/{nombre}/src/
```

## Paso 3 — Imagen compilada por el desarrollador

El desarrollador ejecuta la compilación de la imagen en macOS y Windows. El siguiente comando es una referencia para el desarrollador. El agente solo lo ejecuta si recibe una solicitud explícita.

```bash
ssh root@168.231.71.225 'cd /var/www/viax/services/{nombre} && docker build -t viax-{nombre}:latest .'
```

## Paso 4 — Reiniciar contenedor

Usar la imagen disponible sin reconstruirla. Si falta la imagen actualizada, esperar la compilación del desarrollador.

```bash
ssh root@168.231.71.225 'cd /var/www/viax/services/{nombre} && docker compose down && docker compose up -d --no-build'
```

## Paso 5 — Verificar logs y Redis

```bash
ssh root@168.231.71.225 'redis-cli PUBSUB NUMSUB dispatch:trip_queue && docker logs viax_{nombre}_service --tail 10'
```

No ejecutar `deploy.sh` para microservicios Node.

`deploy.sh` es exclusivo del backend PHP.

## Rollback si falla

```bash
bash scripts/rollback_dispatch_docker.sh
```

---

# MÉTRICAS OPERATIVAS

## Dispatch service

```bash
bash scripts/check_dispatch_metrics.sh
bash scripts/check_dispatch_metrics.sh 2026-05-01
```

Desde servidor:

```bash
TODAY=$(date +%Y-%m-%d)
redis-cli GET dispatch:metrics:total:$TODAY
redis-cli GET dispatch:metrics:offers:$TODAY
redis-cli --scan --pattern "dispatch:metrics:*" | sort
```

Las métricas se eliminan automáticamente a los 30 días por TTL en Redis.

## Pricing service

```bash
bash scripts/check_pricing_metrics.sh
bash scripts/check_pricing_metrics.sh 2026-05-02
```

---

# MANDATORY FLUTTER ANALYZE RULE

Si se modifica cualquier archivo bajo:

* `lib/`
* `test/`
* `integration_test/`
* `pubspec.yaml`

el agente debe ejecutar análisis estático antes de finalizar, pero de forma enfocada para evitar consumo excesivo de tokens, tiempo o créditos.

## Regla principal

El agente NO debe ejecutar `flutter analyze` completo por defecto.

Debe analizar únicamente:

1. Archivos editados directamente.
2. Archivos relacionados con la vista, widget, provider, servicio o flujo afectado.
3. Archivos importados o dependientes que puedan romperse por el cambio.
4. Tests específicos relacionados, si existen.

## Comando recomendado

Para archivos específicos:

```bash
flutter analyze lib/ruta/archivo_editado.dart
```

Para varios archivos relacionados:

```bash
flutter analyze lib/ruta/archivo_editado.dart lib/ruta/archivo_relacionado.dart
```

## Cuándo ejecutar `flutter analyze` completo

Solo ejecutar:

```bash
flutter analyze
```

cuando aplique alguno de estos casos:

1. El cambio toca `pubspec.yaml`.
2. El cambio modifica configuración global de Flutter.
3. El cambio afecta rutas, temas globales, providers globales, inicialización o navegación principal.
4. El cambio genera errores cruzados difíciles de aislar.
5. El usuario lo pide explícitamente.
6. El análisis enfocado no permite confirmar seguridad mínima del cambio.

## Si hay errores

Si el análisis enfocado reporta errores, el agente debe:

1. Corregir errores introducidos por el cambio actual.
2. Reejecutar análisis solo sobre archivos editados y relacionados.
3. Ampliar el análisis únicamente si el error apunta a dependencias externas al archivo editado.
4. No intentar corregir errores antiguos o no relacionados sin autorización del usuario.

## Reporte obligatorio

Al finalizar, el agente debe reportar:

1. Archivos analizados.
2. Comando exacto ejecutado.
3. Resultado resumido.
4. Si NO ejecutó `flutter analyze` completo, explicar que se usó análisis enfocado por alcance del cambio.
5. Si no pudo ejecutarse ningún análisis, reportar:

```text
FLUTTER ANALYZE NOT EXECUTED
```

## Regla de ahorro

El agente debe evitar análisis globales innecesarios.

El objetivo es validar el cambio actual sin gastar tokens, tiempo o créditos revisando archivos no relacionados.

---

# REGLA DE UI, TEMA Y RESPONSIVE

Si el agente crea o modifica pantallas, vistas o widgets, debe:

1. Usar `Theme.of(context)`, `ColorScheme` y `TextTheme`.
2. Usar `AppColors` solo para colores globales o de marca ya definidos.
3. Evitar colores hardcoded si existe token de tema.
4. Mantener coherencia en modo claro y oscuro.
5. Evitar tamaños fijos que causen overflow.
6. Verificar diseño en anchos móviles estrechos.

Si una vista ignora el tema activo o rompe responsive, el trabajo está incompleto.

---

# REGLA DE PERFORMANCE

Si el agente crea o modifica pantalla, widget, servicio o archivo de inicialización, debe aplicar estas reglas.

## Arranque de app

1. Solo Firebase y orientación van antes de `runApp()`.
2. Lo demás se inicializa después de `runApp()` usando `Future.wait()` cuando aplique.
3. Servicios dependientes van en fase separada posterior.
4. Nunca hacer llamadas HTTP al backend antes de `runApp()`.

## Widgets y pantallas

1. Usar constructores `const` cuando sea posible.
2. Dividir widgets grandes en subwidgets.
3. Usar `ListView.builder` si hay más de 5 elementos.
4. Evitar lógica pesada en `build()`.
5. Cancelar `StreamSubscription` y `Timer` en `dispose()`.

## Providers

1. No inicializar datos pesados en el constructor.
2. Usar `notifyListeners()` solo cuando el dato cambió.
3. Evitar providers que escuchan otros providers si puede resolverse con selector.

## Imágenes y assets

1. Usar `CachedNetworkImage` para imágenes remotas.
2. Definir `width` y `height`.
3. Comprimir assets locales antes de incluirlos.

## Verificación

Antes de cerrar:

1. ¿Agregué `const` donde era posible?
2. ¿Hay llamadas HTTP o awaits pesados dentro de `build()`?
3. ¿Cancelé suscripciones y timers en `dispose()`?
4. ¿Usé `Future.wait()` cuando había awaits en serie innecesarios?

Si la respuesta a la pregunta 2 es sí, corregir antes de reportar.

---

# REGLA DE AVISOS EN APP

Si el agente crea o modifica anuncios, avisos, promociones, mantenimiento o novedades dentro de la app, debe:

1. Mantener configuración en código.
2. No depender de base de datos para activarlos.
3. Permitir activación por `true` o `false`.
4. Permitir segmentación por rol:

   * `todos`
   * `cliente`
   * `conductor`
   * `admin`
   * `empresa`
   * `soporte`
5. Permitir filtrado por empresas específicas cuando aplique.
6. Guardar localmente el estado de visualización con claves versionadas o ventanas de tiempo.
7. Mostrar avisos cerrables como modal u onboarding.
8. Usar splash bloqueante no cerrable para mantenimiento obligatorio.
9. Mostrar avisos al entrar al home del rol correspondiente cuando exista sesión iniciada y coincida el targeting.
10. Si el cambio agrega funciones visibles, actualizar el anuncio de actualización correspondiente con un resumen corto.

---

# BACKUP SAFETY RULE

Cuando el agente cree, mueva o valide backups en producción, debe cumplir:

1. Nunca crear `.tar.gz` sin validar contenido real.
2. Nunca usar redirecciones con `>` dentro de comandos SSH si el quoting no está controlado.
3. Siempre crear archivo temporal seguro con `mktemp`.
4. Siempre validar con:

```bash
gzip -t
file
```

5. Siempre verificar contenido con:

```bash
tar -tzf archivo.tar.gz | head
```

6. Siempre registrar tamaño final con:

```bash
du -h
ls -lh
```

7. Si falla la validación, borrar el artefacto temporal y detener la operación.
8. Separar comandos de creación y logging.

Patrón seguro:

```bash
TMP_FILE=$(mktemp)
tar -czf "$TMP_FILE" carpeta/
gzip -t "$TMP_FILE"
file "$TMP_FILE"
du -h "$TMP_FILE"
mv "$TMP_FILE" destino.tar.gz
```

Patrón prohibido:

```bash
tar -czf archivo.tar.gz carpeta/ > archivo.tar.gz
```

---

# HOUSEKEEPING RULE

Si el agente crea archivos temporales de soporte, prueba, debug o consulta, debe eliminarlos al final del turno si no son requeridos.

No deben quedar en la raíz:

* `analysis_output.txt`
* `analysis_output_agent.txt`
* `*.out`
* `*.tmp`
* reportes temporales
* outputs redirigidos

El repositorio debe quedar limpio de artefactos innecesarios.

---

# REGLA DE IDIOMA Y COMENTARIOS

Al documentar o comentar código en este proyecto, el agente debe escribir en español.

Si en archivos modificados encuentra comentarios en inglés, debe traducirlos al español en el mismo cambio.

No introducir comentarios nuevos en inglés.

---

# REGLA DE COMENTARIOS POR BLOQUE EN VISTAS

Si el agente agrega o modifica lógica en archivos de UI como:

* `screens/`
* `views/`
* `widgets/`

debe dejar comentarios breves por bloque en español cuando el bloque no sea trivial.

## Alcance mínimo

1. Comentar bloques nuevos o cambiados que controlen:

   * flujo
   * estado
   * animaciones
   * carga diferida
   * mapas
   * caché
   * navegación
   * transformación de datos
2. No comentar línea por línea.
3. No repetir lo obvio.
4. Explicar intención o motivo.
5. Traducir comentarios en inglés si toca ese archivo.

Ejemplo:

```dart
// Retrasar el montaje del mapa evita competir con la carga inicial del resumen.
if (!_shouldRenderMap) {
  _scheduleMapActivation();
}
```

---

# REGLA FINAL DE CIERRE DE TAREA

Antes de finalizar cualquier tarea, el agente debe reportar:

1. Archivos modificados.
2. Validaciones ejecutadas.
3. Resultado de deploy si aplicaba.
4. Documentación actualizada si aplicaba.
5. Archivos temporales eliminados.
6. Bloqueos reales si existieron.
7. Fuentes verificadas si se modificaron datos compartidos o normalizaciones.

No debe inventar validaciones.

No debe decir que ejecutó comandos si no los ejecutó.
