# Navegación del conductor

## Funcionamiento

La navegación interna utiliza Mapbox Maps y Directions. Solicita `driving-traffic` con pasos en español y, si falla, intenta `driving`. La geometría, las maniobras y las anotaciones proceden de una misma respuesta. El GPS del dispositivo conserva la posición real para el registro del viaje.

Los ajustes del viaje guardan las preferencias en el dispositivo. El modo predeterminado es 2.5D. También están disponibles 2D y Super 3D. La apariencia sigue el tema de la aplicación y se conserva la atribución de Mapbox.

| Función | Fuente y comportamiento |
|---|---|
| Ruta y ETA | Directions entrega geometría, distancia, duración y pasos. El panel inferior muestra distancia, duración y hora estimadas cuando hay una ruta disponible |
| Tráfico | `congestion` por segmento. Azul para circulación baja o desconocida, naranja para moderada, rojo para elevada y rojo oscuro para severa. El azul desconocido no confirma circulación normal |
| Maniobras | Los pasos proporcionan las instrucciones y los nombres. Las flechas sobre la ruta siguen su geometría. La tarjeta superior distingue distancia a la maniobra y distancia total |
| Carriles | Se muestran bajo la tarjeta cuando existen datos de la intersección de la maniobra. Se destacan los carriles activos o, si no hay preferencia, los válidos |
| Velocidad | GPS y `maxspeed` cuando existe coincidencia fiable. La unidad predeterminada es km/h y puede cambiarse a mph. Sin límite disponible se oculta la señal |
| Nombre de vía | Nombre del paso actual cuando hay coincidencia fiable |
| Intersecciones | Avisos de semáforo, pare, ceda el paso o cruce ferroviario si Directions los informa cerca de la maniobra. No se representan estados semafóricos en tiempo real |
| Progreso | La ruta recorrida se atenúa según el avance sobre la geometría. El tiempo restante utiliza `duration` por segmento cuando existe |
| Voz | Instrucciones de Directions mediante el sistema de voz, llegada y recálculo. Los avisos se emiten a 300, 100 y 30 m sin repetir umbrales por oscilaciones del GPS |

El proveedor de rutas se expone mediante `DriverNavigationProvider` y el de actualización de tráfico mediante `DriverTrafficProvider`. `DriverGuidanceProvider` y `DriverSpeedLimitProvider` consultan los pasos y límites de la respuesta existente. Sus modelos aún son de Mapbox. La interfaz de búsqueda y geocodificación existente se mantiene separada del viaje. Sustituir esos modelos por contratos independientes del proveedor queda pendiente.

La coincidencia local con la ruta considera precisión, rumbo y distancia. Cuando no es fiable se conserva el GPS. La desviación exige tres lecturas precisas y aplica una espera creciente tras errores. Al iniciar el viaje la cámara sigue al conductor mientras se calcula la ruta. Hay hasta tres reintentos espaciados si falla la ruta inicial. No se consulta Map Matching remoto con cada posición.

## Colores de navegación

La línea y su borde siguen la paleta del [ejemplo de Mapbox Navigation](https://docs.mapbox.com/android/navigation/ux/guides/configuration/component-styles/#route-line-coloring). El azul de la línea es #3064F5 y el borde #1247B2. El borde mejora la separación del mapa y no indica tráfico. El ejemplo usa #FF8E00 para congestión moderada, #FF3543 para elevada y #9C1447 para severa. Los datos desconocidos conservan el azul base. Se mantiene la misma paleta en los modos claro y oscuro.

## Solicitudes y cobertura

Se solicitan `congestion`, `congestion_numeric`, `maxspeed` y `duration` para rutas con pasos y tráfico. Se descartan anotaciones cuyo número de elementos no corresponde a los segmentos de la geometría. No se solicitan `speed` ni `distance` como anotaciones porque el flujo actual no las necesita. Directions puede devolver límites de velocidad orientativos y su disponibilidad es variable.

Mapbox publica cobertura de tráfico para Colombia. Esa cobertura no garantiza carriles, límites o tráfico para cada calle. No se hicieron consultas de campo con credenciales ni se verificaron recorridos reales en esta entrega.

| Municipio | Tráfico por segmento | Carriles y límites | Maniobras, calles e intersecciones | Movimiento |
|---|---|---|---|---|
| Medellín | Pendiente | Pendiente | Pendiente | Pendiente |
| Envigado | Pendiente | Pendiente | Pendiente | Pendiente |
| Sabaneta | Pendiente | Pendiente | Pendiente | Pendiente |
| Itagüí | Pendiente | Pendiente | Pendiente | Pendiente |
| La Estrella | Pendiente | Pendiente | Pendiente | Pendiente |

La validación debe incluir calles estrechas, avenidas, pendientes, glorietas y autopistas. Cuando faltan carriles, límites o nombres fiables se ocultan. La categoría `unknown` no confirma circulación normal.

## Diagnóstico de tráfico

En modo de depuración, `[MapboxTraffic]` indica el perfil solicitado, si la respuesta vino de la API o de caché, el estado HTTP cuando corresponde, el número de segmentos y las categorías recibidas. `raw` cuenta las anotaciones originales y `parsed` las aceptadas por la app. Si difieren, las anotaciones no coinciden con la geometría y se omiten. El perfil `driving` de respaldo no proporciona congestión. El registro no incluye coordenadas ni credenciales.

El 25 de diciembre de 2026 se consultaron dos rutas públicas de prueba en Medellín. Ambas respondieron HTTP 200 con anotaciones. Una devolvió 218 segmentos `low` y 34 `unknown`. La otra devolvió 291 `low` y 67 `unknown`. Ninguna devolvió `moderate`, `heavy` o `severe`. Estas consultas no corresponden necesariamente al viaje de la captura. Para comprobar ese viaje, revisar `[MapboxTraffic]` al calcular su ruta. El azul de `unknown` no confirma que la vía esté libre.

## Proveedores y condiciones

Mapbox Maps y Directions comparten la geometría de navegación. Google Places (New) se utiliza en la búsqueda existente. El servidor solicita campos concretos para predicciones y detalles y recibe el token de sesión del cliente. Google Routes se utiliza en servicios de estimación del backend con máscaras de campos de duración y distancia. La navegación del conductor no dibuja geometría de Google sobre Mapbox.

Las políticas de Google exigen mostrar en Google Maps los resultados de Places o Routes que se presentan sobre un mapa. Las vistas sin mapa también tienen requisitos de atribución. Los flujos de búsqueda ajenos a la navegación del conductor requieren una revisión independiente de sus mapas, atribución y caché. Places UI Kit ofrece componentes nativos para iOS y Android. Su integración Flutter y facturación requieren evaluación antes de habilitarlo. No se contrató ningún servicio adicional.

## Costos y frecuencia

Directions reutiliza una caché de cinco minutos cuando corresponde. No se solicita una ruta por cada lectura GPS. Un fallo puede generar una segunda solicitud con el perfil alternativo. La actualización periódica está desactivada de forma predeterminada y se habilita desde los ajustes con una advertencia de costo. Durante el tramo al destino solicita tráfico cada diez minutos y aplica esperas de 20, 40 y 60 minutos tras fallos. Solo acepta anotaciones si la nueva geometría coincide con la anterior dentro de un metro por vértice. Si cambia la ruta, conserva los datos anteriores.

La tarifa pública consultada para Directions indica hasta 100.000 solicitudes mensuales gratuitas y USD 2 por 1.000 en el siguiente tramo. El contrato y el consumo de toda la cuenta pueden cambiar el costo real.

| Escenario ilustrativo | Solicitudes al mes | Costo estimado |
|---|---:|---|
| 10.000 viajes con dos rutas por viaje | 20.000 | USD 0 si el tramo gratuito está disponible |
| Lo anterior y 0,2 recálculos por ruta | 24.000 | USD 0 bajo la misma condición |
| 120.000 solicitudes totales de la cuenta | 120.000 | USD 40 para las 20.000 del segundo tramo |
| 10.000 viajes con 30 minutos de actualización habilitada | Hasta 30.000 adicionales | Hasta USD 60 adicionales si todas caen en el tramo de USD 2 por 1.000 |

Las cifras excluyen reintentos y otros clientes. Maps tiene facturación independiente de Directions. El contador local existente registra respuestas exitosas cuando el monitoreo de cuota está habilitado. El contador de actualizaciones del viaje es local a la sesión y no sustituye la facturación del proveedor. No se dispone de datos de cuenta para calcular cargos reales de Google o Maps.

## Fuentes oficiales

- [Mapbox Directions y anotaciones](https://docs.mapbox.com/api/navigation/directions/)
- [Cobertura de Mapbox Directions](https://docs.mapbox.com/help/dive-deeper/directions/)
- [Precios de Mapbox](https://www.mapbox.com/pricing)
- [Precios del SDK de Maps para iOS](https://docs.mapbox.com/ios/maps/guides/pricing/)
- [Políticas de Google Routes](https://developers.google.com/maps/documentation/routes/policies)
- [Selección de campos de Google Routes](https://developers.google.com/maps/documentation/routes/choose_fields)
- [Políticas de Google Places](https://developers.google.com/maps/documentation/places/web-service/policies)
- [Facturación y sesiones de Google Places](https://developers.google.com/maps/documentation/places/web-service/usage-and-billing/)
- [Places UI Kit para iOS](https://developers.google.com/maps/documentation/places/ios-sdk/places-ui-kit-overview)
- [Places UI Kit para Android](https://developers.google.com/maps/documentation/places/android-sdk/places-ui-kit-overview)

## Validación y pendientes

El bloqueo de dependencias de main registra Mapbox Maps Flutter 2.18.0, Geolocator 14.0.2 y latlong2 0.9.1. El entorno local usado para el análisis tenía Mapbox Maps Flutter 2.31.3. Se ejecutó análisis estático por archivo con ese entorno. Persisten avisos previos de campos sin uso, API experimentales y elementos obsoletos.

Las pruebas sintéticas de `test/driver_navigation_data_test.dart` cubren anotaciones, carriles, intersecciones, preferencias y GPS impreciso. Su ejecución, las pruebas de integración y las compilaciones corresponden al desarrollador según las reglas del repositorio. Quedan pendientes la validación con el SDK bloqueado, recorridos GPS, recuperación de viajes, pérdida de conexión, desvíos, audio con llamadas y Bluetooth, y revisión visual de los tres modos en iOS y Android.

No hay capturas comparativas ni evidencia de navegación en movimiento verificadas en esta entrega. Se deben obtener en dispositivos durante la validación. No se realizó un despliegue.
