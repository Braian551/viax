# Navegación del conductor

## Alcance

La navegación interna conserva Mapbox Maps y Directions. El proveedor de navegación del conductor solicita una ruta con `driving-traffic` y pasos en español. Si la petición falla, intenta una vez con `driving`. Ambos resultados proceden de Mapbox y mantienen juntas la geometría, las maniobras y sus anotaciones. La ubicación GPS sigue siendo la fuente del registro del viaje.

Las preferencias se guardan en el dispositivo. Se accede a ellas desde el menú del viaje, en **Ajustes de navegación**. El modo 2.5D sigue siendo el predeterminado. La apariencia utiliza el ajuste de tema existente de la aplicación.

## Arquitectura y datos

| Función | Fuente | Comportamiento |
|---|---|---|
| Ruta y ETA | Mapbox Directions | Perfil con tráfico, con alternativa sin tráfico si falla |
| Tráfico | Anotaciones `congestion` y `congestion_numeric` | Bajo y desconocido conservan la línea azul. Moderado amarillo, elevado naranja, elevado con valor numérico de 75 o más rojo y severo rojo oscuro. El umbral es una decisión visual |
| Maniobras y carriles | Pasos e intersecciones de Directions | Flechas sobre la geometría y tarjeta de próxima maniobra. Los carriles se muestran solo cuando el proveedor los entrega |
| Límite de velocidad | `maxspeed` de Directions | Se convierte a km/h. Se oculta si falta el valor o no hay coincidencia fiable. Mapbox puede incluir límites orientativos señalizados |
| Nombre de vía | Nombre del paso actual | Se oculta sin coincidencia fiable o nombre |
| Progreso y ETA | Geometría GPS y `duration` por segmento | Barra por distancia recorrida. El tiempo usa segmentos pendientes cuando existen y una proporción de la duración como alternativa |
| Voz | Texto de Directions y voz del sistema | Avisos a 300, 100 y 30 m según el avance, llegada y recálculo. Android requiere una voz española instalada que funcione sin red |
| Búsqueda y geocodificación | Integraciones existentes de Google Places y servicios de ubicación | Se conservan los flujos existentes. Sus resultados requieren atribución y revisión de las condiciones de uso |
| Google Routes | Servicios existentes del backend para estimaciones y tráfico | No se utiliza su geometría para dibujar la navegación en Mapbox |

El proveedor de navegación se puede sustituir mediante `DriverNavigationProvider`. Los datos asociados a la ruta mantienen el orden de los segmentos de Directions. No se usan anotaciones cuyo número no coincide con la geometría. La coincidencia sobre la ruta se limita por precisión, distancia, orden y desplazamiento. El indicador solo se ajusta a la vía con rumbo y precisión suficientes. Fuera de esa condición se conserva el GPS. La desviación requiere tres lecturas precisas y aplica una espera creciente tras errores.

Al abrir el viaje, la cámara sigue al conductor antes de esperar la respuesta de Directions. La búsqueda de progreso usa distancia sobre la geometría y conserva brevemente la última indicación ante una lectura GPS imprecisa. Si falla la ruta inicial, se realizan hasta tres reintentos espaciados y se ofrece una acción manual. Un desvío grande confirmado puede recalcularse incluso con el vehículo detenido.

## Cobertura y límites

| Funcionalidad | Estado | Límite |
|---|---|---|
| Maniobras y ruta | Integrada | Dependen de la red vial y de los pasos devueltos |
| Congestión | Integrada | Se utiliza la categoría devuelta. `unknown` no confirma circulación normal |
| Carriles | Integrados cuando existen | `valid` indica carriles utilizables. La preferencia `active` no está garantizada en el perfil con tráfico |
| Velocidad | Integrada cuando existe | `maxspeed` es beta y la coincidencia conservadora puede ocultar el límite |
| Semáforos, pares y cruces | Disponibilidad parcial | Directions puede devolver atributos de intersección. No se dibujan estados semafóricos en tiempo real ni se crean símbolos sin una fuente comprobada |
| Map matching | Coincidencia local con la ruta | No se consulta Map Matching para cada posición. Las vías paralelas y el GPS impreciso requieren verificación en campo |
| Modos de mapa | 2D, 2.5D y Super 3D | Se conservan la cámara, el indicador y los controles existentes de atribución |
| Tráfico durante el viaje | Actualización al calcular o recalcular | No hay sondeo periódico adicional. Queda pendiente definir presupuesto para actualizar tráfico durante rutas largas |
| Voz y Bluetooth | Integración nativa iOS y Android | Usa el foco o la sesión de audio del sistema. Falta validación con llamadas y dispositivos Bluetooth reales |
| Unidades | km/h y km | Otras regiones y preferencias de unidades quedan pendientes |

Mapbox incluye Colombia en su lista de países con tráfico histórico y en tiempo real. Esto no garantiza anotaciones para cada calle. No se consultaron rutas reales durante esta tarea.

| Municipio | Tráfico por calle | Carriles y límites | Recorrido en dispositivo |
|---|---|---|---|
| Medellín | Pendiente de comprobar | Pendiente de comprobar | Pendiente |
| Envigado | Pendiente de comprobar | Pendiente de comprobar | Pendiente |
| Sabaneta | Pendiente de comprobar | Pendiente de comprobar | Pendiente |
| Itagüí | Pendiente de comprobar | Pendiente de comprobar | Pendiente |
| La Estrella | Pendiente de comprobar | Pendiente de comprobar | Pendiente |

La validación de campo debe incluir vías estrechas, avenidas, pendientes, glorietas y autopistas, además de pérdida de GPS, desvíos, recuperación del viaje y desconexión. Las capturas comparativas y la evidencia de movimiento quedan pendientes de ejecutar la aplicación en dispositivos.

## Costos y frecuencia

Se reutiliza la caché existente de Directions de cinco minutos. La ruta activa no se solicita con cada lectura GPS. El perfil con tráfico sustituye la petición de ruta existente. Una falla puede provocar una segunda petición con el perfil alternativo. No se habilitan suscripciones nuevas, Map Matching remoto ni actualizaciones periódicas. El contador local existente registra respuestas exitosas cuando el monitoreo de cuota está habilitado. La facturación debe verificarse en la cuenta del proveedor.

La tarifa pública consultada para Directions indica hasta 100.000 solicitudes mensuales gratuitas y USD 2 por 1.000 en el siguiente tramo. Los contratos y el consumo de otros clientes de la misma cuenta pueden cambiar el costo real.

| Escenario ilustrativo | Solicitudes al mes | Costo estimado de Directions |
|---|---:|---:|
| 10.000 viajes, dos rutas por viaje | 20.000 | USD 0 si el tramo gratuito está disponible |
| Lo anterior y 0,2 recálculos por ruta | 24.000 | USD 0 bajo la misma condición |
| 120.000 solicitudes totales de la cuenta | 120.000 | USD 40 para las 20.000 del segundo tramo |
| Actualización hipotética cada cinco minutos en dos tramos de veinte minutos por viaje | 60.000 adicionales | Hasta USD 120 adicionales si todas caen en el tramo de USD 2 por 1.000 |

El último escenario no está habilitado. Los reintentos, otras pantallas y las consultas de otros usuarios aumentan el consumo. No se estiman cargos de mapas, Google ni otros servicios a partir de datos de uso que no están disponibles.

## Condiciones y alternativas

Las rutas y anotaciones de Mapbox se dibujan sobre Mapbox. Las políticas de Google Routes y Places exigen que los resultados mostrados sobre un mapa se presenten en Google Maps. Las vistas sin mapa también tienen requisitos de atribución. No se mezclan geometrías de ambos proveedores en la navegación nueva. Places UI Kit ofrece componentes nativos para búsqueda y detalles en iOS y Android, con sus propias atribuciones y condiciones. Evaluarlo para un flujo de búsqueda independiente requeriría revisar el costo y la integración Flutter. No se incorporó en esta entrega.

Fuentes oficiales

- [Mapbox Directions](https://docs.mapbox.com/api/navigation/directions/)
- [Cobertura de Mapbox Directions](https://docs.mapbox.com/help/dive-deeper/directions/)
- [Precios de Mapbox](https://www.mapbox.com/pricing)
- [Políticas de Google Routes](https://developers.google.com/maps/documentation/routes/policies)
- [Políticas de Google Places](https://developers.google.com/maps/documentation/places/web-service/policies)
- [Selección de campos de Google Routes](https://developers.google.com/maps/documentation/routes/choose_fields)
- [Places UI Kit para iOS](https://developers.google.com/maps/documentation/places/ios-sdk/places-ui-kit-overview)
- [Places UI Kit para Android](https://developers.google.com/maps/documentation/places/android-sdk/places-ui-kit-overview)

## Validación

Se realizaron análisis estáticos de archivos Dart afectados, lectura sintáctica de Swift y validación XML del manifiesto. El análisis de la pantalla conserva advertencias previas sobre campos sin uso y una API experimental. El servicio de Mapbox conserva advertencias previas sobre funciones de simplificación sin uso. Se añadieron pruebas unitarias con datos sintéticos para anotaciones, carriles, GPS impreciso y preferencias.

Las pruebas unitarias, de integración y visuales requieren ejecución por el desarrollador conforme a las reglas del repositorio. No se ejecutaron compilaciones, simuladores ni recorridos reales. La compatibilidad de la voz nativa y el comportamiento visual en movimiento siguen pendientes de validación. No se realizó un despliegue.
