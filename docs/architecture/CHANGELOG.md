# CHANGELOG - RefactorizaciÃ³n Clean Architecture

## [2026-06-02] - Normalizacion de vehiculo_tipo en conductores

### Backend PHP

- `backend/conductor/update_vehicle.php` y `backend/conductor/update_profile.php` ahora normalizan aliases y valores genericos como `vehiculo`, `carro`, `motocarro` o `automovil` antes de guardar `detalles_conductor.vehiculo_tipo`.
- `backend/admin/user_management.php` ya no genera conductores fake con tipo legacy `carro` y tampoco conserva valores dañados como `vehiculo` al completar datos de prueba.
- La migracion `backend/migrations/071_normalize_detalles_conductor_vehicle_type.sql` sanea los registros historicos de `detalles_conductor`, infiere `moto` en casos compatibles y refuerza el constraint para aceptar solo `moto`, `mototaxi`, `taxi` o `auto`.

## [2026-06-02] - Normalizacion de tipo de vehiculo en solicitud de viaje

### Backend PHP

- ackend/user/create_trip_request.php ahora normaliza aliases legacy de vehiculo como carro, utomovil, moto_taxi y motocarro antes de pricing, cache, matching e insercion en solicitudes_servicio.
- La creacion de solicitudes desde la app ya no depende de que la base tenga el constraint viejo o el nuevo para 	ipo_vehiculo, evitando errores check_tipo_vehiculo_solicitud cuando el cliente aun envia carro.
## [2026-06-02] - Cambio forzado a conductor con datos de prueba

### Sitio web admin

- El modal de Usuarios ahora muestra una advertencia obligatoria cuando un admin cambia a un usuario desde otro rol hacia conductor.
- El cambio forzado exige confirmar que se completara informacion fake de prueba antes de guardar.
- Las respuestas del formulario ahora reutilizan el sistema compartido de snackbar para avisos de validacion, exito y error.

### Backend PHP

- backend/admin/user_management.php ahora bloquea el cambio a conductor si el admin no confirma la generacion de datos de prueba.
- Cuando el cambio forzado se confirma, el backend crea o completa detalles_conductor con licencia, vehiculo y documentos fake compatibles con el perfil de conductor para evitar fallos en la app.
- Los conductores creados por este flujo quedan listos para pruebas con estado de verificacion aprobado y empresa vinculada.

## [2026-05-31] - Centro admin de anuncios y campaÃ±as push

### Sitio web admin

- Se agregÃ³ la nueva vista `/admin/broadcasts` en `sitioweb/` para administrar desde web los anuncios remotos de la app y las campaÃ±as push programadas.
- El panel permite crear, editar y eliminar anuncios de app con soporte para modo bloqueante, prioridad, audiencia por rol, token de versiÃ³n y enfriamiento.
- El mismo panel ahora gestiona campaÃ±as push programadas con segmentaciÃ³n por rol o empresa sobre la tabla `notificaciones_push`.

### Flutter App

- `AppAnnouncementGate` ya no depende solo del registro local: ahora carga anuncios remotos desde configuraciÃ³n pÃºblica y los mezcla con los avisos locales ordenados por prioridad.
- El fallback crÃ­tico en cÃ³digo se mantiene para que mantenimientos bloqueantes sigan funcionando aun si el backend no responde.

### Backend PHP

- Se agregÃ³ `backend/admin/push_campaigns.php` para CRUD administrativo de campaÃ±as push, con validaciÃ³n, auditorÃ­a y lectura de Ãºltimas ejecuciones.
- `configuraciones_app` pasa a ser la fuente de verdad pÃºblica para anuncios remotos mediante la clave `app_remote_announcements`, reutilizando `backend/admin/app_config.php`.

## [2026-05-18] - SesiÃ³n robusta y arranque seguro

### Flutter App

- Los formularios de telÃ©fono de Google, registro de cliente y registro de empresa ahora comparten un selector de paÃ­s con carga desde API y fallback local, y normalizan el valor enviado a formato internacional (`+57...` por defecto para Colombia).
- El selector compartido de telÃ©fono ahora abre un sheet con buscador por nombre/ISO/prefijo y, cuando ya existe permiso de ubicaciÃ³n, sugiere automÃ¡ticamente el cÃ³digo del paÃ­s actual; si no hay permiso, usa el paÃ­s del locale del dispositivo como fallback.
- La detecciÃ³n automÃ¡tica del prefijo en Android ahora consulta primero el paÃ­s de la red mÃ³vil y luego el de la SIM antes de caer al locale, reduciendo falsos `+1` en equipos fÃ­sicamente en Colombia pero configurados con regiÃ³n distinta.
- El catÃ¡logo de paÃ­ses dejÃ³ de construir prefijos invÃ¡lidos como `+1201` para numeraciÃ³n compartida: los paÃ­ses bajo `+1` y `+7` ahora muestran su cÃ³digo internacional canÃ³nico.
- El sheet de aceptaciÃ³n legal ahora se ancla al borde inferior en rutas transparentes y difiere su validaciÃ³n hasta despuÃ©s del primer frame, evitando que aparezca arriba de los formularios y que `LegalProvider` notifique durante el build inicial.
- El sheet de aceptaciÃ³n legal recuperÃ³ un tÃ­tulo grande `TÃ©rminos y condiciones` con color derivado del tema y aumentÃ³ sus alturas iniciales/minimas para que los checkboxes y el botÃ³n no queden compactados en formularios y roles.
- Los enlaces legales compartidos ahora generan la ruta canÃ³nica `https://viaxcol.online/legal?role=...&doc=...` sin slash final en `/legal/`, corrigiendo aperturas externas de privacidad/tÃ©rminos y el fallback remoto del visor legal en bienvenida, ajustes, perfiles y aceptaciÃ³n por rol.
- El arranque ya no trata cualquier rastro local como sesiÃ³n iniciada: `UserService` ahora distingue entre sesiÃ³n `active` y sesiÃ³n `pending`, y solo permite autoentrada por rol cuando hay identidad completa y estado autenticado vÃ¡lido.
- Los flujos de login, Google Sign-In, reactivaciÃ³n de cuenta, registro y recuperaciÃ³n de telÃ©fono ahora persisten el estado de sesiÃ³n con intenciÃ³n explÃ­cita, evitando que registros parciales o correos aislados disparen navegaciÃ³n directa a home.
- `SplashScreen`, `WelcomeScreen`, `AuthWrapper`, la sincronizaciÃ³n de push, la apertura por notificaciones y el WebSocket dejaron de arrancar servicios o navegar por rol con sesiones provisionales o restauradas de forma incompleta.
- La app Android deshabilitÃ³ `allowBackup` y `fullBackupContent` en el manifest principal para impedir que `SharedPreferences` restaure sesiones antiguas tras desinstalar e instalar desde Play Store.
- La aceptaciÃ³n legal dejÃ³ de depender solo del cachÃ© local: el backend ahora informa si el usuario ya aceptÃ³ la versiÃ³n vigente por rol, evitando que una reinstalaciÃ³n vuelva a exigir tÃ©rminos ya aceptados.
- La pantalla de aceptaciÃ³n legal pasÃ³ a un sheet drag mÃ¡s limpio, con checkboxes mÃ­nimos y enlaces externos a `TÃ©rminos` y `Privacidad` segÃºn el rol, sin resumir documentos dentro del modal.
- El gate de aceptaciÃ³n legal ya no se monta como una ruta opaca sobre fondo negro: ahora conserva visible la pantalla actual, permite cerrar por tap exterior o al bajar el sheet cuando el flujo es opcional, y se mantiene obligatorio en rutas bloqueantes como `admin` y `soporte`.
- El sheet legal rebajÃ³ su altura inicial, ocultÃ³ el handle visual superior y ampliÃ³ ligeramente los checkboxes; ademÃ¡s, en flujos opcionales como bienvenida ya no dibuja el encabezado de `TÃ©rminos y condiciones` arriba del bloque de aceptaciÃ³n para que el modal se vea mÃ¡s compacto y pegado a la acciÃ³n.
- El login con Google dejÃ³ de persistir la sesiÃ³n activa antes de aceptar los documentos legales, evitando saltos prematuros a `agregar telÃ©fono` o a homes cuando el usuario todavÃ­a no ha aceptado.
- Si un alta nueva con Google rechaza tÃ©rminos o privacidad, `WelcomeScreen` revierte ese registro efÃ­mero antes de cerrar la sesiÃ³n para que la cuenta no quede creada a medias.
- La pantalla compartida de `Apariencia` vuelve a mantener `Claro` y `Oscuro` siempre en una sola fila; para evitar el desborde en mÃ³viles compactos se redujo el tamaÃ±o interno de las previews en vez de pasar el selector a columna.
- La fila de `Apariencia` dejÃ³ de estirarse en altura dentro del scroll y ahora usa constraints verticales mÃ­nimos, corrigiendo el render en blanco que podÃ­a dejar vacÃ­a la pantalla al abrir esa secciÃ³n.

### Backend PHP

- Se agregÃ³ normalizaciÃ³n central de telÃ©fonos en registro de cliente, actualizaciÃ³n de telÃ©fono de Google y registro de empresa; ademÃ¡s, la migraciÃ³n `068_normalize_colombia_phone_numbers.sql` actualiza telÃ©fonos histÃ³ricos sin prefijo agregando `+57` de forma idempotente.
- La migraciÃ³n `068_normalize_colombia_phone_numbers.sql` ahora omite choques contra `usuarios.telefono` cuando varios registros histÃ³ricos colapsan al mismo nÃºmero internacional, permitiendo completar la limpieza sin violar la unicidad existente.
- `legal/current_version.php` ahora puede responder el Ãºltimo estado de aceptaciÃ³n del usuario por rol junto con la versiÃ³n vigente, para que Flutter decida el gate legal usando la fuente de verdad remota.
- Se agregÃ³ `auth/google/cancel_new_user.php` para revertir altas nuevas de Google todavÃ­a sin aceptaciÃ³n legal, validando dispositivo reciente y ausencia de logs de aceptaciÃ³n antes de borrar la cuenta creada en ese intento.
- `auth/google/cancel_new_user.php` ahora limpia artefactos efÃ­meros del alta rechazada y re-sincroniza `usuarios_id_seq` con `MAX(id) + 1`, evitando que los rechazos del gate legal disparen el autoincrement de `usuarios`; ademÃ¡s, la migraciÃ³n `061_sync_usuarios_sequence_after_google_cancel.sql` corrige el valor actual de la secuencia en entornos ya afectados.

## [2026-05-17] - Favoritos y eliminaciÃ³n segura

### Flutter App

- La eliminaciÃ³n de cuenta dejÃ³ el segundo `AlertDialog` embebido y ahora navega a un flujo compartido de verificaciÃ³n por correo, reutilizable entre cliente, conductor y empresa desde `AccountDeletionFlow`.
- Se extrajo una vista reutilizable para pantallas introductorias de verificaciÃ³n, usada por cambio de contraseÃ±a y por la nueva entrada del flujo de eliminaciÃ³n de cuenta.
- El guardado local de direcciones favoritas ahora actualiza el estado de la UI antes de la recarga remota, evitando dejar la vista stale si la sincronizaciÃ³n posterior falla.
- El chip de `Favoritos` en la bÃºsqueda rÃ¡pida dejÃ³ de estirar el contador en altura completa y ahora muestra un badge circular fijo, consistente en tamaÃ±os angostos.
- El preview del viaje ahora espera a que el mapa termine de estar listo antes de ajustar la cÃ¡mara a la ruta y usa padding dinÃ¡mico, evitando el lienzo en blanco inicial y el zoom excesivamente alejado en trayectos como Terminal del Norte.
- Los mapas raster del flujo de cliente ahora reutilizan un `TileProvider` compartido con cachÃ© integrado de `flutter_map`, para reaprovechar tiles entre el mapa inicial y los previews en vez de reconstruir un cliente nuevo en cada ruta.
- El preview del viaje ahora difiere unos milisegundos el montaje del mapa completo y lo activa de inmediato cuando el usuario destapa mÃ¡s mapa, priorizando que la ruta y la cotizaciÃ³n aparezcan antes.
- El preview del viaje dejÃ³ de mostrar el aviso visual `Preparando mapa...`; durante la carga diferida ahora conserva un fondo neutro para no introducir ruido innecesario al cliente.

### Backend PHP

- Los endpoints de direcciones guardadas (`get`, `save`, `delete`) ahora validan y autocorrigen las columnas `tipo_guardado` y `nombre_guardado` en `ubicaciones_usuario` antes de operar, para que favoritos siga funcionando incluso si la migraciÃ³n llegÃ³ incompleta a un entorno.
- El guardado de lugares favoritos ahora deriva `ciudad`, `departamento` y `pais` desde la direcciÃ³n cuando el buscador no envÃ­a esos campos explÃ­citamente, evitando fallos por restricciones `NOT NULL` en producciÃ³n.

## [2026-05-17] - Ajustes de apariencia y scroll

### Flutter App

- Se eliminÃ³ el `overscroll glow` azul de toda la app desde `MaterialApp`, para evitar el tinte azul al arrastrar en perfil, viajes y ajustes.
- Se agregÃ³ una pantalla compartida de `Apariencia` con selecciÃ³n explÃ­cita de `Claro`, `Oscuro` y `Seguir al dispositivo`.
- La preferencia por defecto permanece en `ThemeMode.system`, y al salir de ese modo se conserva el tema efectivo actual para evitar saltos visuales.
- Los ajustes de cliente y conductor ahora abren la misma secciÃ³n de apariencia en vez de usar un switch aislado, dejando el comportamiento del tema consistente entre roles.
- La vista de `Apariencia` dejÃ³ el mock genÃ©rico y ahora usa previews inspiradas en el header, tarjetas y navegaciÃ³n de Viax, corrigiendo ademÃ¡s el overflow en pantallas angostas.
- La pantalla de `Apariencia` mantiene siempre las opciones `Claro` y `Oscuro` en una sola fila, compactando paddings, proporciones y elementos internos de la maqueta para que siga viÃ©ndose estable en anchos mÃ³viles reducidos.
- Las dos tarjetas de tema ahora reservan la misma altura de contenido y la preview interna recuperÃ³ una proporciÃ³n mÃ¡s vertical, con iconos, paddings y bloques mÃ¡s pequeÃ±os para evitar que la fila se vea apretada o desbalanceada entre `Claro` y `Oscuro`.
- La fila de selecciÃ³n de tema dejÃ³ de depender de mediciones intrÃ­nsecas incompatibles con `LayoutBuilder`, corrigiendo el render en blanco que podÃ­a tumbar toda la pantalla de `Apariencia` en runtime.
- El navbar mock de la preview de `Apariencia` compactÃ³ el tab activo y reorganizÃ³ sus iconos para eliminar el overflow visual en tarjetas angostas y volver a mostrar correctamente el icono de inicio.
- La preview de `Apariencia` ajustÃ³ sus bordes claros al estilo de tarjetas usadas en la app y redujo el ancho del selector del navbar mock para alinearlo con el componente real.
- En perfil y viajes embebidos se dejÃ³ de extender el body detrÃ¡s del header compartido, eliminando el bloque oscuro al hacer scroll y manteniendo una separaciÃ³n limpia sin superposiciones artificiales.
- El header compartido dejÃ³ de usar el `AppBar` material por defecto y ahora se dibuja como una capa transparente propia, para evitar el bloque azul detrÃ¡s del saludo en claro sin reintroducir interferencia con el contenido.
- La preview de `Apariencia` recolocÃ³ los iconos de viajes y perfil dentro del navbar mock y sustituyÃ³ contornos grises/negros por bordes azulados sutiles, en lÃ­nea con pantallas como `Mis direcciones`.

## [1.0.0] - Octubre 2025

### ðŸŽ‰ RefactorizaciÃ³n Mayor: ImplementaciÃ³n de Clean Architecture

#### âœ¨ Nuevas CaracterÃ­sticas

##### Core Module (MÃ³dulo Compartido)
- **Sistema de Manejo de Errores**
  - `core/error/failures.dart`: Errores de dominio (ServerFailure, ConnectionFailure, ValidationFailure, etc.)
  - `core/error/exceptions.dart`: Excepciones tÃ©cnicas (ServerException, NetworkException, etc.)
  - `core/error/result.dart`: Tipo Result<T> para programaciÃ³n funcional (Success/Error)

- **ConfiguraciÃ³n Centralizada**
  - `core/config/app_config.dart`: ConfiguraciÃ³n de URLs, timeouts, feature flags
  - Soporte para mÃºltiples ambientes (development, staging, production)
  - PreparaciÃ³n para URLs de microservicios

- **InyecciÃ³n de Dependencias**
  - `core/di/service_locator.dart`: Service Locator pattern para gestiÃ³n de dependencias
  - ConfiguraciÃ³n centralizada de datasources, repositories y use cases
  - MÃ©todo factory para crear providers configurados

##### Feature: Conductor (RefactorizaciÃ³n Completa)

**Domain Layer (LÃ³gica de Negocio Pura)**
- `domain/entities/conductor_profile.dart`:
  - Entidades inmutables: ConductorProfile, DriverLicense, Vehicle
  - LÃ³gica de negocio: cÃ¡lculo de completitud, validaciones
  - Sin dependencias de frameworks

- `domain/repositories/conductor_repository.dart`:
  - Contrato abstracto del repositorio
  - Define operaciones sin implementaciÃ³n
  - Usa Result<T> para manejo de errores

- `domain/usecases/`:
  - `get_conductor_profile.dart`: Obtener perfil
  - `update_conductor_profile.dart`: Actualizar perfil
  - `update_driver_license.dart`: Actualizar licencia con validaciÃ³n de vencimiento
  - `update_vehicle.dart`: Actualizar vehÃ­culo
  - `submit_profile_for_approval.dart`: Enviar para aprobaciÃ³n (valida completitud)

**Data Layer (ImplementaciÃ³n de Persistencia)**
- `data/datasources/conductor_remote_datasource.dart`: Interface del datasource
- `data/datasources/conductor_remote_datasource_impl.dart`:
  - ImplementaciÃ³n HTTP con manejo de errores
  - Logging de requests/responses
  - ConversiÃ³n de respuestas a excepciones tipadas

- `data/models/conductor_profile_model.dart`:
  - DTOs que extienden entidades
  - SerializaciÃ³n JSON (toJson/fromJson)
  - ConversiÃ³n entre models y entities

- `data/repositories/conductor_repository_impl.dart`:
  - ImplementaciÃ³n del contrato del dominio
  - CoordinaciÃ³n de datasources
  - ConversiÃ³n de excepciones a failures
  - TransformaciÃ³n models â†’ entities

**Presentation Layer (UI Refactorizada)**
- `presentation/providers/conductor_profile_provider_refactored.dart`:
  - Provider usando use cases (sin lÃ³gica de negocio)
  - GestiÃ³n de estado (loading, error, success)
  - MÃ©todos para todas las operaciones CRUD

#### ðŸ“š DocumentaciÃ³n

**Nuevos Documentos**
- `docs/architecture/README.md`: Ãndice principal de arquitectura
- `docs/architecture/CLEAN_ARCHITECTURE.md`: GuÃ­a completa (4000+ palabras)
  - ExplicaciÃ³n de capas
  - Diagramas de flujo
  - Ejemplos de cÃ³digo
  - GuÃ­as de testing
  - Buenas prÃ¡cticas

- `docs/architecture/MIGRATION_TO_MICROSERVICES.md`: Plan de migraciÃ³n (5000+ palabras)
  - CuÃ¡ndo migrar
  - Servicios propuestos (7 servicios)
  - MigraciÃ³n paso a paso (6 fases)
  - ConfiguraciÃ³n tÃ©cnica (API Gateway, Message Queue, etc.)
  - Manejo de transacciones distribuidas (Saga Pattern)
  - Monitoreo y observabilidad

- `docs/architecture/ADR.md`: Registro de Decisiones ArquitectÃ³nicas
  - 7 ADRs documentando decisiones clave
  - Justificaciones y alternativas consideradas
  - Consecuencias de cada decisiÃ³n

- `docs/architecture/REFACTORING_SUMMARY.md`: Resumen de cambios
  - ComparaciÃ³n antes/despuÃ©s
  - Lista completa de archivos creados
  - MÃ©tricas de calidad mejoradas

**DocumentaciÃ³n Actualizada**
- `docs/general/README.md`: Actualizado con Ã­ndice completo y referencias a arquitectura

#### ðŸ”§ Cambios TÃ©cnicos

**Patrones Implementados**
- Clean Architecture (Uncle Bob)
- Repository Pattern
- Use Case Pattern (Single Responsibility)
- Result Type (Functional Error Handling)
- Service Locator (Dependency Injection)
- DTO Pattern (Data Transfer Objects)

**SeparaciÃ³n de Responsabilidades**
- Domain: LÃ³gica de negocio pura (0% dependencias externas)
- Data: ImplementaciÃ³n de persistencia (HTTP, BD, cache)
- Presentation: UI y gestiÃ³n de estado

**Mejoras en Testabilidad**
- Domain layer: 100% unit testeable sin mocks
- Data layer: Testeable con mocks de datasources
- Presentation: Testeable con mocks de use cases

#### ðŸš€ PreparaciÃ³n para Microservicios

**Abstracciones Implementadas**
- Datasources con interfaces intercambiables
- ConfiguraciÃ³n de URLs centralizada
- Repositorio puede coordinar mÃºltiples servicios
- DocumentaciÃ³n completa de migraciÃ³n

**Servicios Propuestos (Futuros)**
1. Auth Service (Puerto 8001)
2. Conductor Service (Puerto 8002)
3. Passenger Service (Puerto 8003)
4. Map Service (Puerto 8004)
5. Payment Service (Puerto 8005)
6. Notification Service (Puerto 8006)
7. Admin Service (Puerto 8007)

#### ðŸ“ Estructura de Archivos

**Archivos Creados (Total: 25+)**
```
lib/src/
â”œâ”€â”€ core/
â”‚   â”œâ”€â”€ config/app_config.dart
â”‚   â”œâ”€â”€ di/service_locator.dart
â”‚   â””â”€â”€ error/
â”‚       â”œâ”€â”€ failures.dart
â”‚       â”œâ”€â”€ exceptions.dart
â”‚       â””â”€â”€ result.dart
â””â”€â”€ features/conductor/
    â”œâ”€â”€ domain/
    â”‚   â”œâ”€â”€ entities/conductor_profile.dart
    â”‚   â”œâ”€â”€ repositories/conductor_repository.dart
    â”‚   â””â”€â”€ usecases/ (5 archivos)
    â”œâ”€â”€ data/
    â”‚   â”œâ”€â”€ datasources/ (2 archivos)
    â”‚   â”œâ”€â”€ models/conductor_profile_model.dart
    â”‚   â””â”€â”€ repositories/conductor_repository_impl.dart
    â””â”€â”€ presentation/
        â””â”€â”€ providers/conductor_profile_provider_refactored.dart

docs/architecture/
â”œâ”€â”€ README.md
â”œâ”€â”€ CLEAN_ARCHITECTURE.md
â”œâ”€â”€ MIGRATION_TO_MICROSERVICES.md
â”œâ”€â”€ ADR.md
â”œâ”€â”€ REFACTORING_SUMMARY.md
â””â”€â”€ CHANGELOG.md
```

#### ðŸŽ¯ MÃ©tricas de Calidad

**Antes**
- Acoplamiento: Alto
- CohesiÃ³n: Baja
- Testabilidad: DifÃ­cil
- LÃ­neas de cÃ³digo: ~500 (conductor module)

**DespuÃ©s**
- Acoplamiento: Bajo (dependencias invertidas)
- CohesiÃ³n: Alta (Single Responsibility)
- Testabilidad: Excelente (100% en domain)
- LÃ­neas de cÃ³digo: ~1200 (mejor organizado)
- DocumentaciÃ³n: +15,000 palabras

#### ðŸ› Correcciones

- Movimiento de imports para evitar errores de compilaciÃ³n
- CorrecciÃ³n de tipos en Result<T>
- ValidaciÃ³n de fechas de expiraciÃ³n en licencias

#### ðŸ”„ Cambios No Retrocompatibles

**Provider Refactorizado**
- El nuevo `ConductorProfileProvider` requiere inyecciÃ³n de use cases
- Se recomienda usar `ServiceLocator().createConductorProfileProvider()`
- El provider antiguo aÃºn existe en `providers/conductor_profile_provider.dart`

**Modelos Movidos**
- Modelos originales en `models/` siguen existiendo
- Nuevos modelos en `data/models/` extienden entidades del dominio
- MigraciÃ³n gradual recomendada

#### ðŸ“ Notas de MigraciÃ³n

**Para Desarrolladores**
1. Leer [Clean Architecture](./docs/architecture/CLEAN_ARCHITECTURE.md) (obligatorio)
2. Revisar [ADR](./docs/architecture/ADR.md) para entender decisiones
3. Usar ServiceLocator para DI
4. Seguir estructura domain/data/presentation para nuevas features

**Para Futuras Features**
- Copiar estructura de `features/conductor/`
- Implementar en orden: domain â†’ data â†’ presentation
- Escribir tests para cada capa
- Documentar decisiones en ADR si son significativas

#### ðŸš§ Trabajo Pendiente

**Corto Plazo**
- [ ] Refactorizar feature `auth/` con Clean Architecture
- [ ] Refactorizar feature `map/` con Clean Architecture
- [ ] Refactorizar feature `admin/` con Clean Architecture
- [ ] Implementar tests unitarios para domain layer
- [ ] Implementar tests de integraciÃ³n para data layer

**Mediano Plazo**
- [ ] Migrar de Provider a Riverpod/BLoC (opcional)
- [ ] Implementar cache local (offline-first)
- [ ] Agregar logging estructurado
- [ ] Configurar CI/CD con tests automÃ¡ticos

**Largo Plazo**
- [ ] Evaluar migraciÃ³n a microservicios (si escala)
- [ ] Implementar API Gateway
- [ ] Separar bases de datos
- [ ] Configurar observabilidad (Prometheus, Grafana, Jaeger)

#### ðŸŽ“ Recursos

**DocumentaciÃ³n del Proyecto**
- [README Principal](./docs/architecture/README.md)
- [Clean Architecture](./docs/architecture/CLEAN_ARCHITECTURE.md)
- [MigraciÃ³n a Microservicios](./docs/architecture/MIGRATION_TO_MICROSERVICES.md)
- [ADR](./docs/architecture/ADR.md)

**Referencias Externas**
- Clean Architecture by Uncle Bob
- Flutter Clean Architecture Tutorial (ResoCoder)
- Microservices.io Patterns
- Domain-Driven Design by Martin Fowler

---

## Versiones Anteriores

### [0.x.x] - Pre-refactorizaciÃ³n
- ImplementaciÃ³n inicial de features
- Estructura bÃ¡sica de Flutter
- Backend PHP monolÃ­tico
- Sin arquitectura definida

---

**Fecha de refactorizaciÃ³n**: Octubre 2025  
**VersiÃ³n**: 1.0.0  
**Estado**: âœ… Completado - Feature Conductor refactorizada  
**PrÃ³ximo paso**: Refactorizar otros features con misma estructura
## 2026-05-30 - Preparacion migracion VPS viaxcol.online

- Se agrego `scripts/migrate_viax_to_new_vps.sh` para orquestar por shell la migracion historica del VPS anterior al VPS que hoy es produccion `168.231.71.225`.
- Se documento el runbook en `docs/architecture/vps-migration-viaxcol.md`, incluyendo alcance, reglas de seguridad y checklist de corte.
- Se actualizo la skill local de Viax con el contexto autorizado del nuevo VPS, dominio `viaxcol.online` y politicas obligatorias para migrar sin borrar ni detener el servidor actual.
- Se incluyo preparacion SSL con Certbot antes de activar configuraciones HTTPS copiadas al nuevo servidor.
- Se agrego instalacion de dependencias PHP y arranque de contenedores Docker en el script de migracion.
- Se ajusto `AppConfig` para que la app use por defecto `https://viaxcol.online/api` en produccion, manteniendo `https://viaxcol.online/` para el sitio web publico.
- Se corrigio el runbook para distinguir explicitamente el sitio web publico en raiz y el backend publicado bajo `/api/`.
# 2026-06-02 - Cobertura multi municipio para empresas

- Se agrego la tabla normalizada `empresa_municipios_operacion` para registrar multiples municipios de operacion por empresa, separada de la ubicacion principal.
- El registro de empresa y la pantalla de datos/configuracion permiten guardar ubicacion principal y lugares de operacion adicionales.
- El sitio web de empresa (`sitioweb`) agrega el mismo control en `/empresa/settings`, con chips para multiples municipios de operacion.
- La busqueda de empresas disponibles para previsualizacion de viaje ahora cruza el municipio detectado contra `empresa_municipios_operacion`, conservando compatibilidad con `empresas_contacto.municipio` y `empresas_configuracion.zona_operacion`.
- Implicacion operativa: al desplegar backend debe ejecutarse la migracion 070 con el runner seguro para poblar cobertura desde datos existentes.
- El admin web ahora obliga seleccionar empresa asociada cuando un usuario cambia a rol `conductor` o `empresa`, y el backend valida ese `empresa_id` antes de guardar para evitar roles incoherentes.
- La app movil reconcilia la sesion guardada con el perfil real del backend durante la carga de splash/AuthWrapper, de modo que si el rol cambio fuera del dispositivo redirige automaticamente a la vista correcta al terminar de cargar.
