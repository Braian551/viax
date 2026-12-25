# Sistema de Solicitud de Viajes y Panel de Conductores

## Cancelación de un viaje aceptado

La pantalla muestra un solo aviso de cancelación aunque el estado llegue por varias vías. Al confirmar el aviso se limpia el viaje activo y se vuelve desde la pantalla del viaje si sigue abierta.

## Vista previa desde recientes

La apertura desde un destino reciente se mantiene bloqueada hasta cerrar la vista previa. Las cargas simultáneas de la misma ruta comparten una sola solicitud, incluso si la precarga sigue pendiente.

## Errores al crear una solicitud

La app muestra un mensaje general cuando un servidor antiguo devuelve detalles de SQL. Los tipos de automóvil pueden llegar como `carro` o `auto`, según la versión del catálogo. La API y la base de datos deben admitir ambos valores.

## Nota Operativa 2026-06-05

- El tab `Lancha` del home de usuario quedo oculto temporalmente en el `DraggableNavBar` sin eliminar el flujo interno.
- La disponibilidad visible en `TripPreviewScreen` y en la busqueda de conductores ahora exige actividad realtime reciente.
- Si un conductor quedo con `detalles_conductor.disponible = 1` pero ya no tiene heartbeat ni ubicacion fresca, el backend lo sanea a `disponible = 0` antes de contarlo como disponible.

## 📋 Resumen de Cambios

Se ha implementado un sistema completo de solicitud de viajes con búsqueda de conductores en tiempo real y un panel para que los conductores vean y acepten solicitudes.

## 🎯 Funcionalidades Implementadas

### Para Usuarios
1. **Solicitar Viaje**: Los usuarios pueden solicitar un viaje desde `TripPreviewScreen`
2. **Búsqueda de Conductores**: Sistema automático que busca conductores cercanos disponibles
3. **Pantalla de Búsqueda**: Vista en tiempo real mientras se busca un conductor
4. **Cancelación**: Posibilidad de cancelar la búsqueda en cualquier momento

### Para Conductores
1. **Panel de Solicitudes**: Vista de todas las solicitudes de viaje pendientes cercanas
2. **Auto-refresh**: Actualización automática cada 5 segundos
3. **Información Detallada**: Ver origen, destino, distancia, duración y precio de cada viaje
4. **Aceptar Viajes**: Sistema para aceptar solicitudes y comenzar el servicio

## 📁 Archivos Creados

### Frontend (Flutter)
- `lib/src/global/config/api_config.dart` - Configuración de endpoints del API
- `lib/src/features/user/services/trip_request_service.dart` - Servicio para solicitudes de viaje
- `lib/src/features/user/presentation/screens/searching_driver_screen.dart` - Pantalla de búsqueda de conductor
- `lib/src/features/conductor/presentation/screens/conductor_requests_screen.dart` - Panel de solicitudes para conductores

### Backend (PHP)
- `viax/backend/user/create_trip_request.php` - Crear solicitud de viaje y buscar conductores
- `viax/backend/user/find_nearby_drivers.php` - Buscar conductores cercanos disponibles
- `viax/backend/conductor/get_pending_requests.php` - Obtener solicitudes pendientes para conductor
- `viax/backend/conductor/accept_trip_request.php` - Aceptar solicitud de viaje

## 🔧 Archivos Modificados

### Frontend
- `lib/src/features/user/presentation/screens/trip_preview_screen.dart`
  - Se ajustó la posición del cuadro de información del origen (offset: 65, -10)
  - Se implementó el método `_confirmTrip()` para crear solicitudes de viaje reales
  - Se agregaron imports para los nuevos servicios

## 🚀 Cómo Usar

### Para Usuarios

1. **Solicitar un Viaje**:
   ```dart
   // En RequestTripScreen, selecciona origen y destino
   // Navega a TripPreviewScreen
   // Presiona el botón "Solicitar viaje"
   ```

2. **Durante la Búsqueda**:
   - Se muestra la pantalla `SearchingDriverScreen`
   - El sistema busca conductores cada 3 segundos
   - Puedes cancelar en cualquier momento

### Para Conductores

1. **Ver Solicitudes Pendientes**:
   ```dart
   Navigator.push(
     context,
     MaterialPageRoute(
       builder: (context) => ConductorRequestsScreen(
         conductorId: tuConductorId,
       ),
     ),
   );
   ```

2. **Aceptar un Viaje**:
   - Las solicitudes se actualizan automáticamente
   - Presiona "Aceptar viaje" en la solicitud deseada
   - El sistema te asignará el viaje y actualizará tu disponibilidad

## 🔍 Lógica de Búsqueda de Conductores

### Criterios de Búsqueda
- **Radio**: 5 km desde el punto de origen
- **Estado**: Solo conductores con `disponibilidad = 1`
- **Verificación**: Solo conductores con `estado_verificacion = 'aprobado'`
- **Tipo de Vehículo**: Debe coincidir con el solicitado
- **Ubicación**: Conductores con coordenadas actuales válidas

### Cálculo de Distancia
Se usa la fórmula de Haversine para calcular la distancia entre el conductor y el punto de origen:

```sql
(6371 * acos(
    cos(radians(lat_origen)) * cos(radians(lat_conductor)) *
    cos(radians(lon_conductor) - radians(lon_origen)) +
    sin(radians(lat_origen)) * sin(radians(lat_conductor))
)) AS distancia_km
```

## 📊 Flujo de Datos

### Solicitud de Viaje
```
Usuario → TripPreviewScreen._confirmTrip()
    ↓
TripRequestService.createTripRequest()
    ↓
Backend: create_trip_request.php
    ↓
1. Crear registro en solicitudes_servicio
2. Buscar conductores cercanos
3. Retornar solicitud_id y lista de conductores
    ↓
SearchingDriverScreen (búsqueda en tiempo real)
```

### Panel de Conductor
```
ConductorRequestsScreen.initState()
    ↓
Auto-refresh cada 5 segundos
    ↓
Backend: get_pending_requests.php
    ↓
Buscar solicitudes pendientes cercanas al conductor
    ↓
Mostrar lista de solicitudes
    ↓
Conductor acepta viaje
    ↓
Backend: accept_trip_request.php
    ↓
1. Actualizar solicitud a 'aceptada'
2. Crear asignación
3. Cambiar disponibilidad del conductor a 0
```

## ⚙️ Configuración

### 1. Configurar URL del Backend
En `lib/src/global/config/api_config.dart`:
```dart
class ApiConfig {
  static const String baseUrl = 'http://tu-servidor:8000';
}
```

### 2. Iniciar el Servidor Backend
```bash
cd viax/backend
php -S localhost:8000
```

### 3. Sistema de Autenticación
Actualmente usa `userId: 1` temporal. Para integrar con tu sistema de auth:

```dart
// Reemplazar en trip_preview_screen.dart
final response = await TripRequestService.createTripRequest(
  userId: AuthService.currentUser.id, // Tu sistema de auth
  // ... resto de parámetros
);
```

## 🗄️ Estructura de Base de Datos

### Tabla: solicitudes_servicio
```sql
- id
- usuario_id
- latitud_origen, longitud_origen, direccion_origen
- latitud_destino, longitud_destino, direccion_destino
- tipo_servicio ('viaje' o 'paquete')
- tipo_vehiculo ('moto', 'carro', 'moto_carga', 'carro_carga')
- distancia_km
- duracion_minutos
- precio_estimado
- estado ('pendiente', 'aceptada', 'en_curso', 'completada', 'cancelada')
- fecha_solicitud
```

### Tabla: asignaciones_conductor
```sql
- id
- solicitud_id
- conductor_id
- fecha_asignacion
- estado ('asignado', 'aceptado', 'rechazado')
```

## 🐛 Solución de Problemas

### No se encuentran conductores
- Verificar que hay conductores con `disponibilidad = 1`
- Verificar que los conductores tienen `estado_verificacion = 'aprobado'`
- Verificar que los conductores tienen coordenadas actuales (`latitud_actual`, `longitud_actual`)
- Aumentar el radio de búsqueda si es necesario

### Error al crear solicitud
- Verificar que el backend está corriendo
- Verificar la URL en `api_config.dart`
- Revisar logs del servidor PHP
- Verificar que el usuario existe en la base de datos

### Conductor no ve solicitudes
- Verificar que `conductor_id` es correcto
- Verificar que el conductor está aprobado
- Verificar que hay solicitudes pendientes en los últimos 10 minutos
- Verificar que el tipo de vehículo coincide

## 📝 TODOs

- [ ] Integrar con sistema de autenticación real
- [ ] Implementar notificaciones push para conductores
- [ ] Agregar sistema de chat entre usuario y conductor
- [ ] Implementar seguimiento en tiempo real del viaje
- [ ] Agregar sistema de calificaciones después del viaje
- [ ] Implementar historial de viajes
- [ ] Agregar métodos de pago

## 🎨 Ajustes de UI Realizados

### Posición del Cuadro de Origen
- **Antes**: Tapaba el marcador del punto de origen
- **Después**: Posicionado al lado derecho con offset (65, -10)
- **Resultado**: El cuadro aparece al lado sin obstruir el marcador

### Cambio Rápido en Top Panel
- El resumen superior del preview ahora muestra un único botón `Cambiar` alineado a la derecha
- Al tocar `Cambiar`, el flujo reutiliza la pantalla anterior y reactiva por defecto el input de `Destino`
- La tarjeta de origen y destino se compactó para verse más minimalista, quitando los lápices por fila y la raya divisoria central

### Accesos Guardados Anclados al Campo Activo
- Los accesos de `Casa`, `Trabajo` y `Favoritos` ahora se muestran debajo del campo activo (`Origen` o `Destino`)
- El bloque aparece antes de la lista de sugerencias para mantenerse visible aunque no existan resultados en ese momento
- El cambio evita que los accesos queden fijos al final del panel y mantiene el contexto visual junto al input que el cliente está editando

### Preview de Vehículos con Drag y Enfoque Dinámico
- El `drag` de vehículos ya no desaparece por completo al bajarlo; ahora conserva un estado compacto estable para que el usuario siga viendo el contexto del viaje mientras libera más mapa
- Cuando el `drag` baja a su estado mínimo, el panel ya no colapsa por completo: conserva una tarjeta compacta con el vehículo seleccionado y sigue siendo arrastrable para volver a expandirse sin quedarse pegado
- Mientras el usuario sube o baja el `drag`, las tarjetas de vehículos ahora cambian su densidad en tiempo real: al expandirse ganan aire y crecen ligeramente, y al cerrarse se compactan de forma progresiva para acercarse al patrón visual de DiDi
- El `drag` del preview dejó de usar `snap` por posiciones fijas: ahora puede moverse de forma continua, sin quedarse pegado en puntos intermedios, y el mapa acompaña ese cambio con actualizaciones más frecuentes
- Cuando la cotización inicial o un refresco por ventana tarifaria tarda en responder, el listado muestra un `shimmer` dentro del mismo `drag` con tarjetas esqueleto más cercanas al layout real: vehículo principal, precio, bloque del operador y CTA inferior, para que la carga no se vea como rectángulos genéricos
- Ese `shimmer` del `drag` ahora reutiliza el mismo `scrollController` del `DraggableScrollableSheet` y sube un poco el contraste de sus superficies derivadas del `theme`, de modo que la carga vuelve a distinguirse claramente también en modo oscuro mientras se refrescan las opciones
- El encuadre del mapa ahora responde con más aire al entrar al preview para que la ruta completa se vea mejor de inicio; al bajar el `drag`, la cámara espera al `snap` del panel y se reajusta con una animación corta y suave para evitar saltos bruscos
- Si el usuario mueve manualmente el mapa, aparece un botón flotante para reenfocar la ruta; al tocarlo, el mapa vuelve a ajustarse y el botón se oculta con animación
- En el home del cliente, el botón de reenfoque ya no aparece de entrada: solo se muestra cuando el usuario desplaza manualmente el mapa, vuelve al punto de origen al tocarlo y se oculta otra vez tras recentrar
- El header superior del preview ahora muestra `Origen` y `Destino` en una tarjeta más pequeña, sin divisor central y con un solo botón `Cambiar`, manteniendo el regreso directo al selector con `Destino` activo
- El botón circular de regreso del preview queda centrado en eje `Y` respecto a la tarjeta superior y ahora prioriza revelar el `home` que ya estaba en la pila antes de crear uno nuevo; con eso el mapa principal del usuario conserva su instancia y evita recargar tiles al volver
- La línea de la ruta en `TripPreviewScreen` se dibuja más delgada y el mapa sigue dejando margen amplio al hacer `fit`, pero los badges de origen y destino ya no dependen solo de ese encuadre: ahora se proyectan como overlay en pantalla y se reubican hacia adentro del viewport visible para no quedar cortados en los bordes.
- Los carteles del mapa se extrajeron a componentes reutilizables del módulo `trip_preview`, se redujeron de tamaño y ahora usan una animación propia desacoplada del `MarkerLayer`, con actualización ligera cuando cambia la cámara para mantener fluidez mientras siguen la vista de la ruta; además, el badge de destino ahora se separa usando un sesgo adicional según la huella visual del pin para que no quede visualmente pegado al marcador.
- Si hay conductores dentro del radio amplio, esos badges enseñan `En X min` para la recogida y `Llegada: h:mm` para el destino; si no hay disponibilidad, cambian al nombre corto de cada punto con la misma transición dinámica y con colores derivados del `theme` de la app.
- La animación inicial del preview ahora arranca la ruta y los badges cuando el mapa ya está listo, y la revelación de la polilínea se agrupa en menos pasos para que la vista se sienta más rápida y fluida.
- El drag del panel de vehículos ahora trabaja con tres posiciones definidas tipo `snap` (compacta, intermedia y expandida), con acople rápido al soltar y una transición más viva del contenido; además, la cabecera completa del panel funciona como zona de agarre para que el gesto sea más fácil de tomar y más responsivo.
- El mapa del preview ya no persigue el drag en tamaños intermedios: reajusta la ruta cuando el panel cae en cada una de esas posiciones, alejando o acercando la cámara de forma más estable para mantener la ruta completa visible según el nivel del panel.
- La transición interna del panel ya no conserva capas viejas del listado mientras cambia entre estados; con eso se elimina la duplicación visual de tarjetas y textos que podía aparecer al acoplar el drag.
- La transición del cuerpo del panel ahora normaliza el rango de su animación y conserva constraints válidos para el hijo saliente durante el cambio entre lista y modo compacto; con eso se corrigen los asserts de runtime que podían dejar la interfaz en negro al arrastrar el sheet cerca del umbral compacto.
- El estado compacto del panel ya no reutiliza el `scroll` del listado expandido: ahora deja toda su superficie libre como zona de arrastre y mantiene la tarjeta seleccionada anclada arriba, de modo que volver a subir el sheet desde la posición mínima ya no se siente bloqueado ni dispara un regreso visual incómodo al cambiar de modo.
- El modo compacto volvió a quedar conectado al `scrollController` interno del `DraggableScrollableSheet`; con eso el panel deja de quedarse pegado cerca del tamaño mínimo y vuelve a responder cuando el usuario intenta subirlo desde el estado colapsado.
- La tarjeta seleccionada del preview ahora empata mejor sus medidas entre el modo compacto y el listado expandido, y el bloque de empresa operadora se despliega de forma progresiva; con eso el cambio de tamaño se siente más fluido y deja de verse como un salto brusco al abrir el panel.
- El preview dejó de alternar entre dos widgets distintos para el vehículo seleccionado al cruzar el umbral del drag: ahora el modo compacto y el expandido comparten el mismo árbol visual y solo revelan progresivamente el resto de opciones, evitando la sensación de contenido duplicado durante la transición.
- Los badges flotantes de ETA y llegada del mapa ahora usan la misma paleta neutra del `theme` que los badges del estado sin conductores, evitando el acento azul fuerte en oscuro y manteniendo una apariencia más consistente con el resto del preview.

## 📞 Soporte

Si tienes problemas o preguntas sobre la implementación, revisa:
1. Los logs del servidor backend
2. Los logs de Flutter con `flutter run -v`
3. La consola del navegador para errores del API

## Presentación de listas

La lista de favoritos del selector de destino utiliza una superficie Material propia para mostrar la respuesta visual al seleccionar un lugar.

## Icono del vehículo durante la búsqueda

El indicador de búsqueda muestra el icono correspondiente al tipo de vehículo seleccionado, incluidos carro, moto, mototaxi y taxi. Si el tipo es desconocido, muestra un icono genérico.

## Panel de búsqueda

Al ampliar el panel se muestran el estado y el radio de búsqueda, el tiempo transcurrido, la tarifa, el vehículo, el pago y la empresa seleccionada. Una línea animada conecta el origen y el destino. La animación se detiene si el sistema solicita reducir el movimiento. Las acciones de confirmar o cancelar permanecen accesibles. El botón «Ver detalles» también permite ampliar el panel.

El medio de pago predeterminado es efectivo, de acuerdo con la creación actual de solicitudes. Si se proporciona un medio específico, el panel muestra su nombre.

El botón para salir usa una superficie neutral con contraste sobre el mapa. El resumen de tarifa destaca el importe y agrupa servicio, pago y empresa con colores adaptados al tema. El encabezado compacto evita repetir el mismo mensaje de búsqueda.

La etiqueta de tarifa y los iconos del resumen usan el azul de marca. Las etiquetas secundarias mantienen un tono más suave para distinguirlas de sus valores.

### Espacio en la cabecera de búsqueda

La flecha para salir y la insignia de duración y distancia mantienen una
separación de 16 píxeles lógicos. La insignia aprovecha el ancho disponible
hasta 320 píxeles lógicos y las métricas pueden ocupar dos líneas. En anchos
muy pequeños, la insignia se coloca debajo de la flecha.

El panel compacto coloca «Ver detalles» junto al encabezado y calcula su altura
según la pantalla, el tamaño del texto y el área segura inferior.

El panel admite el arrastre desde toda su superficie, incluso cuando el
contenido cabe en la vista compacta. El asa dispone de una zona de 36 píxeles
lógicos de alto. El tamaño se actualiza localmente para mantener fluido el mapa
y la altura del contenido no se anima durante el gesto.

### Arrastre del panel de búsqueda

El panel tiene dos posiciones, compacta y ampliada. La posición mínima
conserva el encabezado y evita que el panel quede vacío. Se puede deslizar
desde cualquier parte de la superficie, incluidos los márgenes interiores.
En la vista ampliada, el contenido se desplaza cuando supera el espacio disponible.
