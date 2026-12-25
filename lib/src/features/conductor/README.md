# Módulo Conductor - Viax

## Descripción
Módulo completo para la gestión de conductores en la aplicación Viax. Incluye pantallas, servicios, providers y backend completo.

## Estructura del Módulo

```
lib/src/features/conductor/
├── models/
│   └── conductor_model.dart          # Modelo de datos del conductor
├── providers/
│   └── conductor_provider.dart       # Provider para estado del conductor
├── services/
│   └── conductor_service.dart        # Servicios HTTP para conductor
└── presentation/
    ├── screens/
    │   └── conductor_home_screen.dart # Pantalla principal del conductor
    └── widgets/
        ├── conductor_stats_card.dart  # Widget de estadísticas
        └── viaje_activo_card.dart     # Widget de viaje activo
```

## Backend (PHP)

```
viax/backend/conductor/
├── get_info.php                    # Obtener información del conductor
├── get_viajes_activos.php          # Obtener viajes en curso
├── get_estadisticas.php            # Obtener estadísticas del día
├── get_historial.php               # Obtener historial de viajes
├── get_ganancias.php               # Obtener ganancias por período
├── actualizar_disponibilidad.php   # Cambiar estado disponible/no disponible
└── actualizar_ubicacion.php        # Actualizar ubicación en tiempo real
```

## Perfil del conductor

La tarjeta del vehículo muestra el icono y el nombre del tipo registrado, junto con la placa. La foto del vehículo se conserva como fondo de la tarjeta cuando está disponible.

## Características

### Pantalla Principal (ConductorHomeScreen)
- **Dashboard moderno** con diseño glassmorphism
- **Switch de disponibilidad** en el AppBar para activar/desactivar recepción de viajes
- **Estadísticas en tiempo real**:
  - Viajes del día
  - Ganancias del día
  - Calificación promedio
  - Horas trabajadas
- **Viajes activos** con información completa del cliente y destino
- **Navegación por pestañas**: Inicio, Viajes, Ganancias, Perfil

### Provider (ConductorProvider)
- Gestión de estado del conductor
- Carga de información del conductor
- Actualización de disponibilidad
- Actualización de ubicación en tiempo real
- Gestión de viajes activos

### Servicios Backend
Todos los endpoints están en `http://10.0.2.2/viax/backend/conductor/`

#### GET /get_info.php
**Parámetros**: `conductor_id`
**Respuesta**: Información completa del conductor (datos personales, vehículo, licencia, etc.)

#### GET /get_viajes_activos.php
**Parámetros**: `conductor_id`
**Respuesta**: Lista de viajes en estado activo (en_camino, en_progreso, por_iniciar)

#### GET /get_estadisticas.php
**Parámetros**: `conductor_id`
**Respuesta**: Estadísticas del día actual

#### GET /get_historial.php
**Parámetros**: `conductor_id`, `page`, `limit`
**Respuesta**: Historial paginado de viajes completados

#### GET /get_ganancias.php
**Parámetros**: `conductor_id`, `fecha_inicio`, `fecha_fin`
**Respuesta**: Ganancias por período con desglose diario

La pantalla **Mis Ganancias** ofrece Hoy, Semana, Mes e Histórico. Histórico
consulta los viajes completados desde el primer registro hasta hoy. El total
incluye todo el período y el desglose diario se puede recorrer por páginas,
incluida la primera fecha registrada. La consulta usa `periodo=todos` en
`get_ganancias.php` y conserva los filtros de fecha para los demás períodos.

La consulta requiere la sesión del conductor. La aplicación envía el token de acceso y, ante un 401, intenta renovar la sesión y repetir la consulta una vez. El servidor verifica que el conductor autenticado corresponda al identificador solicitado.

### Llegada al punto de recogida

El botón «Llegué al punto» envía el cambio mediante la cola de viajes con la sesión del conductor. Si el token vence, la aplicación intenta renovar la sesión antes de repetir la petición. Las pulsaciones repetidas reutilizan el comando pendiente. El servidor reconoce una llegada ya confirmada y evita repetir la notificación al pasajero.

Si el servidor rechaza la llegada por sesión, permisos o un cambio de estado, la aplicación retira ese comando de la cola e indica cómo continuar. Las fallas de conexión conservan el comando mientras queden reintentos.

#### POST /actualizar_disponibilidad.php
**Body**: `{ conductor_id, disponible, latitud?, longitud? }`
**Respuesta**: Confirmación de actualización

#### POST /actualizar_ubicacion.php
**Body**: `{ conductor_id, latitud, longitud }`
**Respuesta**: Confirmación de actualización

## Migraciones

### Migración 002: Campos adicionales para conductor
Ubicación: `viax/backend/migrations/002_conductor_fields.sql`

Agrega los siguientes campos a `detalles_conductor`:
- `disponible`: Estado de disponibilidad
- `latitud_actual`, `longitud_actual`: Ubicación en tiempo real
- `ultima_actualizacion`: Timestamp de última actualización
- `total_viajes`: Contador de viajes completados
- `estado_verificacion`: Estado de verificación de documentos
- Índices para optimizar búsquedas

### Ejecutar Migraciones
```bash
cd viax/backend
php migrations/run_migrations.php
```

## Flujo de Autenticación

1. Usuario conductor inicia sesión en `login_screen.dart`
2. Backend retorna `tipo_usuario = 'conductor'`
3. `AuthWrapper` detecta el tipo y redirige a `/conductor/home`
4. Se carga `ConductorHomeScreen` con los datos del usuario
5. `ConductorProvider` carga información adicional del conductor

## Rutas

Definidas en `route_names.dart`:
- `/conductor/home` - Pantalla principal
- `/conductor/trips` - Historial de viajes
- `/conductor/earnings` - Ganancias
- `/conductor/profile` - Perfil del conductor
- `/conductor/vehicle` - Información del vehículo

## Uso del Provider

```dart
// En main.dart, el provider ya está registrado
MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => ConductorProvider()),
  ],
)

// En cualquier widget
final conductorProvider = Provider.of<ConductorProvider>(context);

// Cargar información
await conductorProvider.loadConductorInfo(conductorId);

// Cambiar disponibilidad
await conductorProvider.toggleDisponibilidad(
  conductorId: conductorId,
  latitud: currentLat,
  longitud: currentLng,
);

// Acceder a datos
final conductor = conductorProvider.conductor;
final disponible = conductorProvider.disponible;
final estadisticas = conductorProvider.estadisticas;
```

## Panel del viaje activo

Al deslizar el panel se muestran las direcciones completas de recogida y
destino, la distancia y el tiempo estimados hasta el punto actual y la hora
estimada de llegada cuando está disponible. La tarifa estimada aparece si
el viaje incluye un valor válido. Durante la espera se indica que el conductor
está en la recogida. La acción principal permanece accesible al consultar el
resumen y el tirador también permite ampliarlo o contraerlo. En la vista compacta, la acción queda
justo debajo de los botones de navegación.

El modo de conducción se activa con el botón situado debajo del velocímetro.
Oculta los controles y conserva la acción principal del estado actual. El botón
de visibilidad recupera la vista completa. La transición respeta la preferencia
de movimiento reducido y ajusta el espacio reservado del mapa.

## Mapa del viaje activo

Los controles para seguir al conductor y cambiar la vista del mapa tienen
fondos opacos. El control activo usa azul VIAX y el inactivo conserva el icono
y el borde azules sobre una superficie sólida.

El selector ofrece 2D, 2.5D y Super 3D. La vista 2.5D es la predeterminada
y utiliza una inclinación de 55° sin edificios elevados.
Super 3D activa fachadas, árboles y puntos destacados de Mapbox Standard y
parte de 60°. La preferencia
se guarda localmente mediante SharedPreferences y se conserva entre viajes.

La cámara acerca la vía a baja velocidad y al aproximarse una maniobra de
Directions. A mayor velocidad amplía el campo visible. Al mover el mapa se suspende el seguimiento hasta
que el conductor pulsa recentrar. Durante la espera la cámara sigue la
ubicación del conductor y el punto de recogida permanece como marcador.
Sin ubicación disponible se conserva el encuadre actual. El sistema respeta
la preferencia de movimiento reducido del dispositivo.

El indicador del conductor se renderiza en Mapbox mediante `LocationPuck3D`.
Los tres modos comparten el modelo local `assets/models/driver_navigation_puck.glb`.
En 2D se observa desde arriba y en 2.5D y Super 3D se aprecia el bisel y la base.
La escala de pantalla mantiene su tamaño al variar el zoom. Mapbox utiliza
el rumbo de curso de su proveedor de ubicación y anima el indicador. La
rotación fija del modelo corrige el sentido de su punta respecto al rumbo
que aplica Mapbox. En 2D el norte queda arriba y en seguimiento la cámara
gira con el rumbo del conductor.

La geometría se puede editar en `scripts/generate_driver_navigation_puck.py`.
Ejecuta `python3 scripts/generate_driver_navigation_puck.py` para regenerarla
y añade `--check` para comprobar que el archivo coincide con la fuente.
La [comparación de perspectivas](../../../../docs/conductor/navigation-puck-preview.png)
se genera con `python3 scripts/preview_driver_navigation_puck.py`.
La fila superior muestra fondo claro y la inferior fondo oscuro. Son vistas
locales aproximadas del modelo, con inclinaciones de 0°, 30°, 45°, 55° y 65°.
La iluminación y la proyección finales dependen del renderizador de Mapbox.

El velocímetro y los controles quedan bajo la tarjeta de navegación, separados
de las atribuciones del borde inferior del mapa visible.
La cámara filtra saltos
de GPS y puede aproximarse a la ruta con precisión y rumbo suficientes. Las coordenadas del viaje conservan las lecturas originales.
La ruta se dibuja en la capa `top` para mejorar su visibilidad en Super 3D.
La disponibilidad de edificios depende de la cobertura de Mapbox.

### Ruta y maniobras

El viaje activo utiliza fuentes GeoJSON y capas nativas de Mapbox para el
contorno, el relleno, las maniobras y los puntos de llegada. El grosor depende
del zoom. El progreso confirmado recorta la línea recorrida mediante
`line-trim-offset`. Las flechas siguen los vértices de Directions y las
etiquetas se anclan a sus maniobras. Mapbox gestiona la colocación de símbolos
para reducir las superposiciones. La recogida y el destino tienen símbolos
distintos y el marcador de destino recibe un énfasis leve al acercarse.
El aviso de recogida usa verde esmeralda con texto y borde blancos para
distinguirse de la línea azul incluso cuando ambos coinciden en el mapa.
Los símbolos personalizados se registran como PNG para Mapbox en iOS y Android.
Si una imagen falla, un círculo nativo conserva el punto visible y las capas
de ruta siguen disponibles.

Una conexión discontinua señala la diferencia entre el extremo navegable y
la ubicación solicitada cuando ambos están separados entre 8 y 150 metros.
El tramo no representa una vía transitable. La posición original se conserva.
El enlace breve con el indicador del conductor solo se dibuja con un ajuste
GPS de precisión y rumbo suficientes.

El perfil habitual sigue siendo `driving`. Solo se solicitan anotaciones de
congestión cuando el consumidor elige `driving-traffic`. Las categorías
desconocidas o sin correspondencia con la geometría conservan el azul de la
ruta. No se habilita un perfil de pago ni se cambia la facturación.
El recálculo por desvío exige tres lecturas en movimiento con precisión
suficiente y aplica una espera mínima de 45 segundos entre solicitudes.
Si el recálculo falla se conserva la ruta anterior.

La aplicación usa las capas del SDK de Maps para Flutter 2.18.0. Las APIs
nativas de Route Line y Route Arrow del Navigation SDK sirven de referencia
para el diseño y no se invocan desde Flutter. La cobertura, la oclusión y la
colocación final dependen del estilo y del renderizador de cada plataforma.
Referencias de Mapbox sobre [rutas en Flutter](https://docs.mapbox.com/flutter/maps/examples/route_line/),
[capas de línea](https://docs.mapbox.com/flutter/maps/api/latest/mapbox_maps_flutter/LineLayer-class.html),
[rutas de navegación](https://docs.mapbox.com/android/navigation/guides/ui-components/route-line/)
y [flechas](https://docs.mapbox.com/android/navigation/v2/guides/ui-components/route-arrow/).
Consulta la [guía de verificación](../../../../docs/conductor/navigation-route-validation.md).

El logotipo y la atribución permanecen visibles en las esquinas inferiores
del área libre del mapa. Su posición sigue la altura del panel del viaje.
Consulta las guías de [estilos](https://docs.mapbox.com/map-styles/guides/standard-styles/),
[capas](https://docs.mapbox.com/flutter/maps/guides/styles/work-with-layers/) y
[atribución](https://docs.mapbox.com/help/dive-deeper/attribution/) de Mapbox.

## Próximas Mejoras

- [ ] Implementar pantalla de historial de viajes
- [ ] Implementar pantalla de ganancias con gráficos
- [ ] Implementar pantalla de perfil del conductor
- [ ] Agregar notificaciones push para nuevas solicitudes
- [ ] Implementar navegación en tiempo real con Mapbox
- [ ] Agregar chat en tiempo real con el cliente
- [ ] Implementar sistema de calificaciones bidireccional

## Notas Importantes

1. El conductor debe tener un registro en `detalles_conductor` para acceder al módulo
2. La disponibilidad se actualiza automáticamente al cerrar la app (pendiente implementar)
3. La ubicación se debe actualizar cada X segundos cuando esté disponible (pendiente implementar)
4. Todos los endpoints requieren autenticación (pendiente implementar middleware)

## Edición de documentos

La edición envía la sesión al guardar el vehículo y subir documentos. Cada
archivo fallido se informa al usuario. Los selectores de empresas y vehículos
usan una superficie Material para sus controles de lista. Las zonas de demanda
requieren la sesión del conductor.

Cuando la consulta de zonas falla, la aplicación aumenta progresivamente el tiempo entre reintentos hasta cinco minutos. Al recuperarse el servicio, vuelve al intervalo habitual.

Si la renovación de sesión falla al guardar el vehículo o la licencia, la app solicita iniciar sesión de nuevo. Los errores de permisos se muestran por separado.

## Carga de archivos del conductor

La app valida el contenido y el tamaño antes de subir licencias y documentos. Admite JPG, PNG y WEBP de hasta 5 MB y PDF de hasta 10 MB. Al guardar la licencia se muestran los errores de sesión, permisos, formato y almacenamiento.

## Conexión del conductor

Al cambiar la disponibilidad, la app distingue la sesión vencida, la falta de
permisos y la aprobación pendiente según la respuesta del servidor. El aviso
se ajusta al ancho de la pantalla y puede ocupar varias líneas.

## Verificación y disponibilidad

La empresa y la app muestran el estado operativo calculado por el backend a
partir de los datos, archivos, vencimientos y los tres indicadores de aprobación.
La vinculación histórica conserva su significado independiente. Después de editar
datos o archivos que requieren revisión, el conductor completa los pendientes y
la empresa o un administrador revisa y aprueba de nuevo el perfil.

## Alertas de verificación al trabajar

Al entrar al inicio del conductor y al intentar activar la disponibilidad, la app consulta el perfil. Si faltan datos o documentos, muestra una alerta con los pendientes y acceso para completar el perfil. Si el perfil está completo y aún no se ha enviado, permite enviar la solicitud desde la alerta. Durante la revisión se informa el estado al intentar conectarse. La disponibilidad se activa únicamente después de la aprobación del servidor.

## Presentación de la activación del conductor

El perfil agrupa los pasos de vehículo, licencia y documentos en una lista desplegable. El progreso indica cuántas secciones están completas y el primer paso pendiente se abre inicialmente. Cada sección conserva el acceso a su formulario y muestra los pendientes informados por el servidor. El indicador muestra un tramo por sección y anuncia el número de pasos completados a los lectores de pantalla.

## Modo de conducción

La vista despejada reutiliza la tarjeta de navegación y el indicador de velocidad.
Los botones independientes permiten centrar el mapa y abrir el chat, que muestra
el contador de mensajes sin leer. La tarjeta muestra la distancia restante sobre
la ruta y el tiempo estimado proporcional al recorrido pendiente. Si hay una
maniobra disponible, indica su distancia en el texto. Durante la espera muestra
el estado del pasajero. La acción principal del viaje permanece disponible.
El cambio de modo mantiene estables los controles compartidos y anima el
encuadre del mapa junto con la transición de la interfaz. Se respeta la
preferencia del sistema para reducir animaciones. La tarjeta de navegación
permanece montada y utiliza la misma distancia y el mismo tiempo en ambos modos.
Si aún no hay ruta, la distancia en línea recta se identifica como aproximada.

### Vista general de la ruta

La vista general muestra el recorrido hasta la recogida o el destino y reserva
espacio para la tarjeta inferior. Al abrirla se pausa el seguimiento de la
cámara. El botón de centrar vuelve a seguir al conductor.

### Finalización y seguimiento

El seguimiento serializa los envíos GPS y reduce los puntos estacionarios.
Ante una respuesta 429 respeta `Retry-After` y reintenta con espera progresiva.
Al finalizar se detienen los productores de puntos y se intenta sincronizar
la cola antes del cierre. La duración de cierre se envía en segundos y la
pantalla espera la confirmación del estado y la liquidación del servidor.

### Comisiones y pago de deuda

La deuda actual corresponde a la comisión de la empresa por viajes completados,
descontando los pagos registrados en el ciclo vigente. El periodo elegido cambia
el detalle de ganancias y comisiones, pero no la deuda actual. Si hay deuda,
la tarjeta ofrece «Pagar deuda». El conductor adjunta el comprobante y la empresa
lo revisa y confirma. Si ya hay un comprobante en revisión se muestra su estado.
La cuenta de transferencia debe estar configurada por la empresa.

### Mapa de solicitudes del conductor

Al recibir una solicitud, el mapa encuadra la ruta completa desde la ubicación
del conductor hasta el punto de recogida. El encuadre reserva espacio para la
barra superior y el panel de la solicitud. Las actualizaciones GPS mueven el
marcador direccional sin volver a centrar la cámara. El marcador naranja señala
el origen del pasajero. El destino del viaje se muestra al iniciar su recorrido.

### Tipo de vehículo en el menú del conductor

El encabezado muestra el tipo de vehículo registrado y su ícono. La opción del
menú utiliza el mismo ícono y nombre. Al inicializarse se consultan los datos
del conductor para completar el tipo aunque la sesión ya incluya una foto.
Si no hay un tipo registrado, el encabezado indica que está sin asignar.

El mapa ajusta su encuadre cuando la ruta está lista y cuando cambia la altura
del panel. La solicitud abre con el panel desplegado y muestra la tarifa,
las métricas y la ruta rápida. El conductor puede contraerlo y volver a abrirlo.
Si no se obtiene la ruta, se indica la línea recta aproximada y se ofrece
reintentar. Los marcadores cercanos se agrupan visualmente para mantener
visible el origen.

## Foto del pasajero en el viaje activo

Al recuperar un viaje, la pantalla actualiza el nombre, la foto y la calificación del pasajero con los datos de la consulta de estado. Las claves de imagen se resuelven mediante el servicio de imágenes de VIAX. Si no hay foto o no se puede cargar, el panel muestra el icono de persona.
