# Flujo temporal Lancha

Esta carpeta contiene el envoltorio temporal del flujo `Lancha`.

La prueba reutiliza las mismas pantallas, servicios y APIs del flujo cliente de viaje:

- `HomeUserScreen`
- `EnhancedDestinationScreen`
- `TripPreviewScreen`
- APIs existentes de busqueda, ruta, preview y vehiculos

El preview intenta pintar geometria de agua desde OpenStreetMap por Overpass
usando POST y fases livianas. La consulta ya no depende de un unico bbox grande:
se divide en partes de corredor entre origen y destino, cada parte usa un bounds
pequeno expandido y la red resultante se une/deduplica por id/geometria OSM.

- Fase A: `waterway=river|canal`.
- Fase B: agrega `waterway=stream` y superficies `water=river|canal`.
- Fase C: consulta superficies de rio y `waterway=riverbank`.

Si un endpoint devuelve 406, 429, 5xx, 504 o timeout, prueba endpoints alternos
y no cachea ese fallo como ruta vacia. La cache es por bounds de red fluvial para
reutilizar el mismo rio desde puntos cercanos. Para mejorar la precision,
primero intenta un grafo temporal no dirigido con segmentos de agua conectados.
Si no hay suficientes segmentos confiables, crea una mascara temporal de agua con
superficies visibles del rio (`riverbank`, `natural=water`, `water=river`) y
calcula una ruta A* dentro de esa mascara. No usa cache ni fallback de navegacion
normal en modo fluvial. Si no hay geometria fluvial confiable, no pinta ruta y
permite mostrar el estado de ruta no disponible.

En modo Lancha, la direccion resuelta por geocoder se usa solo como texto de
display. Las coordenadas de origen salen del GPS o del punto seleccionado y el
servicio fluvial las proyecta al segmento de agua mas cercano antes de calcular
la ruta. El destino recibe el mismo tratamiento para evitar que un lugar de
Google Places ubicado en tierra cercana al rio contamine el trazado. La cache
fluvial y los marcadores del preview usan esos puntos finales sobre agua.

El buscador de destino tambien queda limitado al contexto fluvial temporal. En
modo Lancha, la pantalla muestra textos de navegacion fluvial, sesga
GooglePlaces con la misma logica del flujo terrestre existente y filtra
recientes lejanos. La busqueda de texto no usa proveedores alternos ni fallback
propio del modo Lancha: reutiliza el proveedor que ya muestra sugerencias en
carretera. Antes de mostrar candidatos fluviales, el autocomplete se resuelve
con el detalle existente de Places para obtener coordenadas reales; si la
distancia queda en `unknown`, el candidato se rechaza con
`missing_coordinates_or_distance`. La seleccion inline, el sheet y el preview
vuelven a validar la distancia antes de aceptar o guardar el lugar. Si un
homonimo terrestre queda lejos del corredor actual, no se selecciona ni abre
preview; se muestra un mensaje especifico y se registra `[BoatSearch]` con
distancia, aceptacion y motivo de rechazo.

Cuando existe una ruta fluvial, el sheet temporal muestra el boton `Navegar`.
Ese boton abre una pantalla removible de navegacion fluvial que reutiliza el
patron Mapbox nativo del viaje activo del conductor: camara con pitch 3D,
location puck con `PuckBearing.HEADING`, seguimiento por GPS local, lectura de
compas para indicar hacia donde mira el usuario e indicador de velocidad del
conductor. La ruta fluvial se mantiene en memoria y se vuelve a pintar en el
estilo del mapa cuando Mapbox recarga, por lo que el usuario conserva la guia
basica aunque la conexion sea inestable. Los controles quedan separados del
panel inferior para que el drag no los tape. La pantalla deja visible el puck
nativo de Mapbox como punto principal de ubicacion y, si el GPS real queda
separado del cauce, agrega un conector corto hasta la ruta para que no parezca
suelto. El aviso de GPS sin actualizacion se muestra por pocos segundos y solo
reaparece despues de un cooldown si la condicion persiste. No crea solicitudes,
no publica tracking ni toca Redis/WebSocket; solo consume la geometria fluvial
ya calculada para guiar visualmente al usuario.

El servicio registra diagnostico fluvial con cantidad de features Overpass,
segmentos generados, distancia de origen/destino al agua y motivo de descarte
(`snap_distance`, `no_segments`, `no_path`, `route_too_short`,
`route_too_long`, `overpass_rejected_query`, `overpass_temporary_error`,
`overpass_partial_temporary_error`, `parse_empty`, `origin_far_from_water`,
`destination_far_from_water`). Tambien registra `part_status`,
`partial_failure` y `final_reason` por red Overpass para distinguir un 504 o
timeout parcial de una zona realmente sin geometria fluvial. Las tolerancias
permiten snap rural de pocos kilometros al cauce, pero bloquean enganches de
decenas de kilometros.

El preview temporal no corta la ruta fluvial con un timeout externo: deja que el
servicio termine sus fases y reintentos por parte de corredor. Esto evita que la
UI marque `source=none` mientras Overpass todavia esta resolviendo un tramo.
Las rutas terrestres siguen usando la cache y tiempos normales.

No se agregaron endpoints de backend para evitar mezclar una prueba visual con produccion.

## Remocion

Para eliminar esta funcionalidad temporal:

1. Borrar `lib/src/features/user/presentation/temporary/boat/`.
2. Quitar `RouteNames.boatRequestTrip` y su caso en `AppRouter`.
3. Quitar la pestana `Lancha` y los usos de `temporaryBoatMode` en `HomeUserScreen`.
4. Quitar el parametro `temporaryBoatMode` en `EnhancedDestinationScreen` y `TripPreviewScreen`.
5. Borrar `temporary_boat_river_route_service.dart` y `temporary_boat_navigation_screen.dart`.
