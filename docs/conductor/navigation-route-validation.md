# Verificación de rutas del conductor

## Alcance

Las pruebas de `test/driver_route_visuals_test.dart` cubren el progreso,
la geometría de las flechas y la lectura de anotaciones de Directions.
Las coordenadas de esas pruebas son una geometría sintética próxima a Medellín.
No representan instrucciones de circulación reales.

## Colores según el tema

La línea y la conexión del conductor usan azul más luminoso en modo oscuro.
El contorno se adapta al fondo y los niveles de tráfico conservan sus colores
semánticos con mayor luminosidad nocturna. El cambio de tema actualiza las capas
existentes durante el viaje, incluidos los tramos de tráfico ya dibujados.
Las capas de línea usan `line-emissive-strength: 1` para conservar sus colores
con la iluminación nocturna de Mapbox Standard.
El indicador 3D solicita emisión 1 y desactiva la recepción de sombras para
mantener visibles su cara azul y su contorno. En la versión actual del
complemento, Android aplica estos valores e iOS conserva los valores nativos
del indicador.

El renderizado de Mapbox requiere revisión en dispositivo. La validación
visual y las pruebas de ejecución quedan a cargo del desarrollador, que realiza
las compilaciones y los arranques del proyecto.

## Revisión en Android e iOS

| Escenario | Comprobación |
| --- | --- |
| 2D, 2.5D y Super 3D | Línea alineada con la vía, perspectiva legible y atribución visible. |
| Claro y oscuro | Contraste del contorno, flechas y etiquetas. |
| Ruta corta y larga | Grosor al cambiar zoom y recorte del tramo recorrido. |
| Giros consecutivos y glorietas | Flechas sobre los vértices reales y etiquetas sin superposición. |
| Flecha sobre la ruta azul | La punta blanca conserva su orientación y queda visible sobre la línea al inclinar el mapa. |
| Conductor sobre la ruta | El indicador 3D permanece visible al coincidir con la línea azul, incluso sin una maniobra próxima. |
| Calles estrechas y laderas de Medellín | Ausencia de atajos visuales entre vías y edificios. |
| Desvío y pérdida de GPS | Sin saltos de progreso, sin maniobras engañosas y recálculo tras confirmar el desvío. |
| Recogida y destino | Símbolos distintos, conexión discontinua solo cuando hay separación y llegada confirmada manualmente. |
| Recuperación de viaje | Restauración de las capas y del objetivo actual. |
| Panel expandido y mapa desplazado | Marcadores, logotipo y atribución accesibles. |
| Navegación externa | Google Maps y Waze siguen disponibles. |

Para documentar la revisión, guardar una captura antes y después en el mismo
tramo y una grabación con avance, giro y recálculo. Registrar plataforma,
modo, estilo y ubicación de prueba. Evitar publicar datos personales del viaje.

## Límites

El análisis estático no verifica el resultado de las capas nativas, la
colocación de símbolos ni la fluidez de la cámara. El perfil `driving` no
proporciona congestión. Los colores de tráfico solo aparecen cuando Directions
entrega anotaciones válidas para el perfil `driving-traffic`.
