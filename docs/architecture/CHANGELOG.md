# CHANGELOG - Refactorización Clean Architecture

## [2026-05-31] - Centro admin de anuncios y campañas push

### Sitio web admin

- Se agregó la nueva vista `/admin/broadcasts` en `sitioweb/` para administrar desde web los anuncios remotos de la app y las campañas push programadas.
- El panel permite crear, editar y eliminar anuncios de app con soporte para modo bloqueante, prioridad, audiencia por rol, token de versión y enfriamiento.
- El mismo panel ahora gestiona campañas push programadas con segmentación por rol o empresa sobre la tabla `notificaciones_push`.

### Flutter App

- `AppAnnouncementGate` ya no depende solo del registro local: ahora carga anuncios remotos desde configuración pública y los mezcla con los avisos locales ordenados por prioridad.
- El fallback crítico en código se mantiene para que mantenimientos bloqueantes sigan funcionando aun si el backend no responde.

### Backend PHP

- Se agregó `backend/admin/push_campaigns.php` para CRUD administrativo de campañas push, con validación, auditoría y lectura de últimas ejecuciones.
- `configuraciones_app` pasa a ser la fuente de verdad pública para anuncios remotos mediante la clave `app_remote_announcements`, reutilizando `backend/admin/app_config.php`.

## [2026-05-18] - Sesión robusta y arranque seguro

### Flutter App

- Los formularios de teléfono de Google, registro de cliente y registro de empresa ahora comparten un selector de país con carga desde API y fallback local, y normalizan el valor enviado a formato internacional (`+57...` por defecto para Colombia).
- El selector compartido de teléfono ahora abre un sheet con buscador por nombre/ISO/prefijo y, cuando ya existe permiso de ubicación, sugiere automáticamente el código del país actual; si no hay permiso, usa el país del locale del dispositivo como fallback.
- La detección automática del prefijo en Android ahora consulta primero el país de la red móvil y luego el de la SIM antes de caer al locale, reduciendo falsos `+1` en equipos físicamente en Colombia pero configurados con región distinta.
- El catálogo de países dejó de construir prefijos inválidos como `+1201` para numeración compartida: los países bajo `+1` y `+7` ahora muestran su código internacional canónico.
- El sheet de aceptación legal ahora se ancla al borde inferior en rutas transparentes y difiere su validación hasta después del primer frame, evitando que aparezca arriba de los formularios y que `LegalProvider` notifique durante el build inicial.
- El sheet de aceptación legal recuperó un título grande `Términos y condiciones` con color derivado del tema y aumentó sus alturas iniciales/minimas para que los checkboxes y el botón no queden compactados en formularios y roles.
- Los enlaces legales compartidos ahora generan la ruta canónica `https://viaxcol.online/legal?role=...&doc=...` sin slash final en `/legal/`, corrigiendo aperturas externas de privacidad/términos y el fallback remoto del visor legal en bienvenida, ajustes, perfiles y aceptación por rol.
- El arranque ya no trata cualquier rastro local como sesión iniciada: `UserService` ahora distingue entre sesión `active` y sesión `pending`, y solo permite autoentrada por rol cuando hay identidad completa y estado autenticado válido.
- Los flujos de login, Google Sign-In, reactivación de cuenta, registro y recuperación de teléfono ahora persisten el estado de sesión con intención explícita, evitando que registros parciales o correos aislados disparen navegación directa a home.
- `SplashScreen`, `WelcomeScreen`, `AuthWrapper`, la sincronización de push, la apertura por notificaciones y el WebSocket dejaron de arrancar servicios o navegar por rol con sesiones provisionales o restauradas de forma incompleta.
- La app Android deshabilitó `allowBackup` y `fullBackupContent` en el manifest principal para impedir que `SharedPreferences` restaure sesiones antiguas tras desinstalar e instalar desde Play Store.
- La aceptación legal dejó de depender solo del caché local: el backend ahora informa si el usuario ya aceptó la versión vigente por rol, evitando que una reinstalación vuelva a exigir términos ya aceptados.
- La pantalla de aceptación legal pasó a un sheet drag más limpio, con checkboxes mínimos y enlaces externos a `Términos` y `Privacidad` según el rol, sin resumir documentos dentro del modal.
- El gate de aceptación legal ya no se monta como una ruta opaca sobre fondo negro: ahora conserva visible la pantalla actual, permite cerrar por tap exterior o al bajar el sheet cuando el flujo es opcional, y se mantiene obligatorio en rutas bloqueantes como `admin` y `soporte`.
- El sheet legal rebajó su altura inicial, ocultó el handle visual superior y amplió ligeramente los checkboxes; además, en flujos opcionales como bienvenida ya no dibuja el encabezado de `Términos y condiciones` arriba del bloque de aceptación para que el modal se vea más compacto y pegado a la acción.
- El login con Google dejó de persistir la sesión activa antes de aceptar los documentos legales, evitando saltos prematuros a `agregar teléfono` o a homes cuando el usuario todavía no ha aceptado.
- Si un alta nueva con Google rechaza términos o privacidad, `WelcomeScreen` revierte ese registro efímero antes de cerrar la sesión para que la cuenta no quede creada a medias.
- La pantalla compartida de `Apariencia` vuelve a mantener `Claro` y `Oscuro` siempre en una sola fila; para evitar el desborde en móviles compactos se redujo el tamaño interno de las previews en vez de pasar el selector a columna.
- La fila de `Apariencia` dejó de estirarse en altura dentro del scroll y ahora usa constraints verticales mínimos, corrigiendo el render en blanco que podía dejar vacía la pantalla al abrir esa sección.

### Backend PHP

- Se agregó normalización central de teléfonos en registro de cliente, actualización de teléfono de Google y registro de empresa; además, la migración `068_normalize_colombia_phone_numbers.sql` actualiza teléfonos históricos sin prefijo agregando `+57` de forma idempotente.
- La migración `068_normalize_colombia_phone_numbers.sql` ahora omite choques contra `usuarios.telefono` cuando varios registros históricos colapsan al mismo número internacional, permitiendo completar la limpieza sin violar la unicidad existente.
- `legal/current_version.php` ahora puede responder el último estado de aceptación del usuario por rol junto con la versión vigente, para que Flutter decida el gate legal usando la fuente de verdad remota.
- Se agregó `auth/google/cancel_new_user.php` para revertir altas nuevas de Google todavía sin aceptación legal, validando dispositivo reciente y ausencia de logs de aceptación antes de borrar la cuenta creada en ese intento.
- `auth/google/cancel_new_user.php` ahora limpia artefactos efímeros del alta rechazada y re-sincroniza `usuarios_id_seq` con `MAX(id) + 1`, evitando que los rechazos del gate legal disparen el autoincrement de `usuarios`; además, la migración `061_sync_usuarios_sequence_after_google_cancel.sql` corrige el valor actual de la secuencia en entornos ya afectados.

## [2026-05-17] - Favoritos y eliminación segura

### Flutter App

- La eliminación de cuenta dejó el segundo `AlertDialog` embebido y ahora navega a un flujo compartido de verificación por correo, reutilizable entre cliente, conductor y empresa desde `AccountDeletionFlow`.
- Se extrajo una vista reutilizable para pantallas introductorias de verificación, usada por cambio de contraseña y por la nueva entrada del flujo de eliminación de cuenta.
- El guardado local de direcciones favoritas ahora actualiza el estado de la UI antes de la recarga remota, evitando dejar la vista stale si la sincronización posterior falla.
- El chip de `Favoritos` en la búsqueda rápida dejó de estirar el contador en altura completa y ahora muestra un badge circular fijo, consistente en tamaños angostos.
- El preview del viaje ahora espera a que el mapa termine de estar listo antes de ajustar la cámara a la ruta y usa padding dinámico, evitando el lienzo en blanco inicial y el zoom excesivamente alejado en trayectos como Terminal del Norte.
- Los mapas raster del flujo de cliente ahora reutilizan un `TileProvider` compartido con caché integrado de `flutter_map`, para reaprovechar tiles entre el mapa inicial y los previews en vez de reconstruir un cliente nuevo en cada ruta.
- El preview del viaje ahora difiere unos milisegundos el montaje del mapa completo y lo activa de inmediato cuando el usuario destapa más mapa, priorizando que la ruta y la cotización aparezcan antes.
- El preview del viaje dejó de mostrar el aviso visual `Preparando mapa...`; durante la carga diferida ahora conserva un fondo neutro para no introducir ruido innecesario al cliente.

### Backend PHP

- Los endpoints de direcciones guardadas (`get`, `save`, `delete`) ahora validan y autocorrigen las columnas `tipo_guardado` y `nombre_guardado` en `ubicaciones_usuario` antes de operar, para que favoritos siga funcionando incluso si la migración llegó incompleta a un entorno.
- El guardado de lugares favoritos ahora deriva `ciudad`, `departamento` y `pais` desde la dirección cuando el buscador no envía esos campos explícitamente, evitando fallos por restricciones `NOT NULL` en producción.

## [2026-05-17] - Ajustes de apariencia y scroll

### Flutter App

- Se eliminó el `overscroll glow` azul de toda la app desde `MaterialApp`, para evitar el tinte azul al arrastrar en perfil, viajes y ajustes.
- Se agregó una pantalla compartida de `Apariencia` con selección explícita de `Claro`, `Oscuro` y `Seguir al dispositivo`.
- La preferencia por defecto permanece en `ThemeMode.system`, y al salir de ese modo se conserva el tema efectivo actual para evitar saltos visuales.
- Los ajustes de cliente y conductor ahora abren la misma sección de apariencia en vez de usar un switch aislado, dejando el comportamiento del tema consistente entre roles.
- La vista de `Apariencia` dejó el mock genérico y ahora usa previews inspiradas en el header, tarjetas y navegación de Viax, corrigiendo además el overflow en pantallas angostas.
- La pantalla de `Apariencia` mantiene siempre las opciones `Claro` y `Oscuro` en una sola fila, compactando paddings, proporciones y elementos internos de la maqueta para que siga viéndose estable en anchos móviles reducidos.
- Las dos tarjetas de tema ahora reservan la misma altura de contenido y la preview interna recuperó una proporción más vertical, con iconos, paddings y bloques más pequeños para evitar que la fila se vea apretada o desbalanceada entre `Claro` y `Oscuro`.
- La fila de selección de tema dejó de depender de mediciones intrínsecas incompatibles con `LayoutBuilder`, corrigiendo el render en blanco que podía tumbar toda la pantalla de `Apariencia` en runtime.
- El navbar mock de la preview de `Apariencia` compactó el tab activo y reorganizó sus iconos para eliminar el overflow visual en tarjetas angostas y volver a mostrar correctamente el icono de inicio.
- La preview de `Apariencia` ajustó sus bordes claros al estilo de tarjetas usadas en la app y redujo el ancho del selector del navbar mock para alinearlo con el componente real.
- En perfil y viajes embebidos se dejó de extender el body detrás del header compartido, eliminando el bloque oscuro al hacer scroll y manteniendo una separación limpia sin superposiciones artificiales.
- El header compartido dejó de usar el `AppBar` material por defecto y ahora se dibuja como una capa transparente propia, para evitar el bloque azul detrás del saludo en claro sin reintroducir interferencia con el contenido.
- La preview de `Apariencia` recolocó los iconos de viajes y perfil dentro del navbar mock y sustituyó contornos grises/negros por bordes azulados sutiles, en línea con pantallas como `Mis direcciones`.

## [1.0.0] - Octubre 2025

### 🎉 Refactorización Mayor: Implementación de Clean Architecture

#### ✨ Nuevas Características

##### Core Module (Módulo Compartido)
- **Sistema de Manejo de Errores**
  - `core/error/failures.dart`: Errores de dominio (ServerFailure, ConnectionFailure, ValidationFailure, etc.)
  - `core/error/exceptions.dart`: Excepciones técnicas (ServerException, NetworkException, etc.)
  - `core/error/result.dart`: Tipo Result<T> para programación funcional (Success/Error)

- **Configuración Centralizada**
  - `core/config/app_config.dart`: Configuración de URLs, timeouts, feature flags
  - Soporte para múltiples ambientes (development, staging, production)
  - Preparación para URLs de microservicios

- **Inyección de Dependencias**
  - `core/di/service_locator.dart`: Service Locator pattern para gestión de dependencias
  - Configuración centralizada de datasources, repositories y use cases
  - Método factory para crear providers configurados

##### Feature: Conductor (Refactorización Completa)

**Domain Layer (Lógica de Negocio Pura)**
- `domain/entities/conductor_profile.dart`:
  - Entidades inmutables: ConductorProfile, DriverLicense, Vehicle
  - Lógica de negocio: cálculo de completitud, validaciones
  - Sin dependencias de frameworks

- `domain/repositories/conductor_repository.dart`:
  - Contrato abstracto del repositorio
  - Define operaciones sin implementación
  - Usa Result<T> para manejo de errores

- `domain/usecases/`:
  - `get_conductor_profile.dart`: Obtener perfil
  - `update_conductor_profile.dart`: Actualizar perfil
  - `update_driver_license.dart`: Actualizar licencia con validación de vencimiento
  - `update_vehicle.dart`: Actualizar vehículo
  - `submit_profile_for_approval.dart`: Enviar para aprobación (valida completitud)

**Data Layer (Implementación de Persistencia)**
- `data/datasources/conductor_remote_datasource.dart`: Interface del datasource
- `data/datasources/conductor_remote_datasource_impl.dart`:
  - Implementación HTTP con manejo de errores
  - Logging de requests/responses
  - Conversión de respuestas a excepciones tipadas

- `data/models/conductor_profile_model.dart`:
  - DTOs que extienden entidades
  - Serialización JSON (toJson/fromJson)
  - Conversión entre models y entities

- `data/repositories/conductor_repository_impl.dart`:
  - Implementación del contrato del dominio
  - Coordinación de datasources
  - Conversión de excepciones a failures
  - Transformación models → entities

**Presentation Layer (UI Refactorizada)**
- `presentation/providers/conductor_profile_provider_refactored.dart`:
  - Provider usando use cases (sin lógica de negocio)
  - Gestión de estado (loading, error, success)
  - Métodos para todas las operaciones CRUD

#### 📚 Documentación

**Nuevos Documentos**
- `docs/architecture/README.md`: Índice principal de arquitectura
- `docs/architecture/CLEAN_ARCHITECTURE.md`: Guía completa (4000+ palabras)
  - Explicación de capas
  - Diagramas de flujo
  - Ejemplos de código
  - Guías de testing
  - Buenas prácticas

- `docs/architecture/MIGRATION_TO_MICROSERVICES.md`: Plan de migración (5000+ palabras)
  - Cuándo migrar
  - Servicios propuestos (7 servicios)
  - Migración paso a paso (6 fases)
  - Configuración técnica (API Gateway, Message Queue, etc.)
  - Manejo de transacciones distribuidas (Saga Pattern)
  - Monitoreo y observabilidad

- `docs/architecture/ADR.md`: Registro de Decisiones Arquitectónicas
  - 7 ADRs documentando decisiones clave
  - Justificaciones y alternativas consideradas
  - Consecuencias de cada decisión

- `docs/architecture/REFACTORING_SUMMARY.md`: Resumen de cambios
  - Comparación antes/después
  - Lista completa de archivos creados
  - Métricas de calidad mejoradas

**Documentación Actualizada**
- `docs/general/README.md`: Actualizado con índice completo y referencias a arquitectura

#### 🔧 Cambios Técnicos

**Patrones Implementados**
- Clean Architecture (Uncle Bob)
- Repository Pattern
- Use Case Pattern (Single Responsibility)
- Result Type (Functional Error Handling)
- Service Locator (Dependency Injection)
- DTO Pattern (Data Transfer Objects)

**Separación de Responsabilidades**
- Domain: Lógica de negocio pura (0% dependencias externas)
- Data: Implementación de persistencia (HTTP, BD, cache)
- Presentation: UI y gestión de estado

**Mejoras en Testabilidad**
- Domain layer: 100% unit testeable sin mocks
- Data layer: Testeable con mocks de datasources
- Presentation: Testeable con mocks de use cases

#### 🚀 Preparación para Microservicios

**Abstracciones Implementadas**
- Datasources con interfaces intercambiables
- Configuración de URLs centralizada
- Repositorio puede coordinar múltiples servicios
- Documentación completa de migración

**Servicios Propuestos (Futuros)**
1. Auth Service (Puerto 8001)
2. Conductor Service (Puerto 8002)
3. Passenger Service (Puerto 8003)
4. Map Service (Puerto 8004)
5. Payment Service (Puerto 8005)
6. Notification Service (Puerto 8006)
7. Admin Service (Puerto 8007)

#### 📁 Estructura de Archivos

**Archivos Creados (Total: 25+)**
```
lib/src/
├── core/
│   ├── config/app_config.dart
│   ├── di/service_locator.dart
│   └── error/
│       ├── failures.dart
│       ├── exceptions.dart
│       └── result.dart
└── features/conductor/
    ├── domain/
    │   ├── entities/conductor_profile.dart
    │   ├── repositories/conductor_repository.dart
    │   └── usecases/ (5 archivos)
    ├── data/
    │   ├── datasources/ (2 archivos)
    │   ├── models/conductor_profile_model.dart
    │   └── repositories/conductor_repository_impl.dart
    └── presentation/
        └── providers/conductor_profile_provider_refactored.dart

docs/architecture/
├── README.md
├── CLEAN_ARCHITECTURE.md
├── MIGRATION_TO_MICROSERVICES.md
├── ADR.md
├── REFACTORING_SUMMARY.md
└── CHANGELOG.md
```

#### 🎯 Métricas de Calidad

**Antes**
- Acoplamiento: Alto
- Cohesión: Baja
- Testabilidad: Difícil
- Líneas de código: ~500 (conductor module)

**Después**
- Acoplamiento: Bajo (dependencias invertidas)
- Cohesión: Alta (Single Responsibility)
- Testabilidad: Excelente (100% en domain)
- Líneas de código: ~1200 (mejor organizado)
- Documentación: +15,000 palabras

#### 🐛 Correcciones

- Movimiento de imports para evitar errores de compilación
- Corrección de tipos en Result<T>
- Validación de fechas de expiración en licencias

#### 🔄 Cambios No Retrocompatibles

**Provider Refactorizado**
- El nuevo `ConductorProfileProvider` requiere inyección de use cases
- Se recomienda usar `ServiceLocator().createConductorProfileProvider()`
- El provider antiguo aún existe en `providers/conductor_profile_provider.dart`

**Modelos Movidos**
- Modelos originales en `models/` siguen existiendo
- Nuevos modelos en `data/models/` extienden entidades del dominio
- Migración gradual recomendada

#### 📝 Notas de Migración

**Para Desarrolladores**
1. Leer [Clean Architecture](./docs/architecture/CLEAN_ARCHITECTURE.md) (obligatorio)
2. Revisar [ADR](./docs/architecture/ADR.md) para entender decisiones
3. Usar ServiceLocator para DI
4. Seguir estructura domain/data/presentation para nuevas features

**Para Futuras Features**
- Copiar estructura de `features/conductor/`
- Implementar en orden: domain → data → presentation
- Escribir tests para cada capa
- Documentar decisiones en ADR si son significativas

#### 🚧 Trabajo Pendiente

**Corto Plazo**
- [ ] Refactorizar feature `auth/` con Clean Architecture
- [ ] Refactorizar feature `map/` con Clean Architecture
- [ ] Refactorizar feature `admin/` con Clean Architecture
- [ ] Implementar tests unitarios para domain layer
- [ ] Implementar tests de integración para data layer

**Mediano Plazo**
- [ ] Migrar de Provider a Riverpod/BLoC (opcional)
- [ ] Implementar cache local (offline-first)
- [ ] Agregar logging estructurado
- [ ] Configurar CI/CD con tests automáticos

**Largo Plazo**
- [ ] Evaluar migración a microservicios (si escala)
- [ ] Implementar API Gateway
- [ ] Separar bases de datos
- [ ] Configurar observabilidad (Prometheus, Grafana, Jaeger)

#### 🎓 Recursos

**Documentación del Proyecto**
- [README Principal](./docs/architecture/README.md)
- [Clean Architecture](./docs/architecture/CLEAN_ARCHITECTURE.md)
- [Migración a Microservicios](./docs/architecture/MIGRATION_TO_MICROSERVICES.md)
- [ADR](./docs/architecture/ADR.md)

**Referencias Externas**
- Clean Architecture by Uncle Bob
- Flutter Clean Architecture Tutorial (ResoCoder)
- Microservices.io Patterns
- Domain-Driven Design by Martin Fowler

---

## Versiones Anteriores

### [0.x.x] - Pre-refactorización
- Implementación inicial de features
- Estructura básica de Flutter
- Backend PHP monolítico
- Sin arquitectura definida

---

**Fecha de refactorización**: Octubre 2025  
**Versión**: 1.0.0  
**Estado**: ✅ Completado - Feature Conductor refactorizada  
**Próximo paso**: Refactorizar otros features con misma estructura
## 2026-05-30 - Preparacion migracion VPS viaxcol.online

- Se agrego `scripts/migrate_viax_to_new_vps.sh` para orquestar por shell la migracion historica del VPS anterior al VPS que hoy es produccion `168.231.71.225`.
- Se documento el runbook en `docs/architecture/vps-migration-viaxcol.md`, incluyendo alcance, reglas de seguridad y checklist de corte.
- Se actualizo la skill local de Viax con el contexto autorizado del nuevo VPS, dominio `viaxcol.online` y politicas obligatorias para migrar sin borrar ni detener el servidor actual.
- Se incluyo preparacion SSL con Certbot antes de activar configuraciones HTTPS copiadas al nuevo servidor.
- Se agrego instalacion de dependencias PHP y arranque de contenedores Docker en el script de migracion.
- Se ajusto `AppConfig` para que la app use por defecto `https://viaxcol.online/api` en produccion, manteniendo `https://viaxcol.online/` para el sitio web publico.
- Se corrigio el runbook para distinguir explicitamente el sitio web publico en raiz y el backend publicado bajo `/api/`.
