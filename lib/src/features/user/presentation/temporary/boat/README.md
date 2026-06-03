# Flujo temporal Lancha

Esta carpeta contiene el envoltorio temporal del flujo `Lancha`.

La prueba reutiliza las mismas pantallas, servicios y APIs del flujo cliente de viaje:

- `HomeUserScreen`
- `EnhancedDestinationScreen`
- `TripPreviewScreen`
- APIs existentes de busqueda, ruta, preview y vehiculos

El preview intenta pintar geometria de agua desde OpenStreetMap por Overpass
usando POST y fases livianas:

- Fase A: `waterway=river|canal`.
- Fase B: agrega `waterway=stream` y superficies `water=river|canal`.
- Fase C: consulta superficies de rio y `waterway=riverbank`.

Si un endpoint devuelve 406, 429, 5xx o timeout, prueba endpoints alternos y no
cachea ese fallo. Para mejorar la precision, primero intenta un grafo temporal
con segmentos de agua conectados. Si no hay suficientes segmentos confiables,
crea una mascara temporal de agua con superficies visibles del rio (`riverbank`,
`natural=water`, `water=river`) y calcula una ruta A* dentro de esa mascara. No
usa cache ni fallback de navegacion normal en modo fluvial. Si no hay geometria
fluvial confiable, no pinta ruta y permite mostrar el estado de ruta no
disponible.

Cuando existe una ruta fluvial, el sheet temporal muestra el boton `Navegar`.
Ese boton abre una pantalla removible de navegacion fluvial que reutiliza el
overlay 3D del conductor (`Route3DOverlay`) y sigue la ruta con GPS local. No
crea solicitudes, no publica tracking ni toca Redis/WebSocket; solo consume la
geometria fluvial ya calculada para guiar visualmente al usuario.

El servicio registra diagnostico fluvial con cantidad de features Overpass,
segmentos generados, distancia de origen/destino al agua y motivo de descarte
(`snap_distance`, `no_segments`, `no_path`, `route_too_short`,
`route_too_long`, `overpass_rejected_query`, `overpass_temporary_error`,
`parse_empty`). Las tolerancias permiten snap rural de pocos kilometros al
cauce, pero bloquean enganches de decenas de kilometros.

No se agregaron endpoints de backend para evitar mezclar una prueba visual con produccion.

## Remocion

Para eliminar esta funcionalidad temporal:

1. Borrar `lib/src/features/user/presentation/temporary/boat/`.
2. Quitar `RouteNames.boatRequestTrip` y su caso en `AppRouter`.
3. Quitar la pestana `Lancha` y los usos de `temporaryBoatMode` en `HomeUserScreen`.
4. Quitar el parametro `temporaryBoatMode` en `EnhancedDestinationScreen` y `TripPreviewScreen`.
5. Borrar `temporary_boat_river_route_service.dart` y `temporary_boat_navigation_screen.dart`.
