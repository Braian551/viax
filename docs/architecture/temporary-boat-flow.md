# Flujo temporal Lancha

Se agrego una entrada temporal `Lancha` en el home cliente.

La funcionalidad reutiliza el flujo existente de destino y preview de viaje:

- seleccion de origen/destino
- busqueda de lugares
- cache de ruta
- cotizacion y vehiculos por APIs actuales

En el preview temporal se cambia solo la presentacion:

- la geometria dibujada pinta agua OSM consultada por Overpass POST en fases: `waterway=river|canal`, luego `stream` y superficies `water=river|canal`, y finalmente superficies de rio/`riverbank`
- si Overpass responde 406, 429, 5xx o timeout, se prueban endpoints alternos y ese fallo no se cachea como una ruta vacia
- el trazado temporal evita cache y fallback de navegacion normal; primero intenta un grafo OSM de agua conectado y luego una mascara A* de agua
- si no hay geometria fluvial confiable, no pinta ruta y muestra estado de no disponibilidad
- el servicio fluvial registra diagnostico de features Overpass, segmentos, distancia al agua y motivo de descarte antes de devolver `null`
- no dibuja conectores rectos entre origen/destino y el cauce cuando hay datos OSM suficientes
- Mapbox Directions no se usa para rutas fluviales porque sus perfiles publicos son viales/peatonales/bici y no soportan rutas atravesando cuerpos de agua
- si Overpass no responde o no hay cauces cercanos confiables, no se pinta ruta fluvial
- el panel de vehiculos queda fijo, sin arrastre
- la cabecera del panel muestra `Modo fluvial` y, cuando ya hay ruta fluvial, un boton `Navegar`
- el boton `Navegar` abre una pantalla temporal que reutiliza el overlay 3D del conductor y sigue la geometria fluvial con GPS local
- los badges del mapa muestran solo origen y destino, sin ETA ni hora de llegada
- no se agregan endpoints ni reglas de negocio nuevas
- la navegacion temporal no crea solicitud, no publica tracking y no usa Redis/WebSocket; queda limitada al preview de lancha para poder eliminarla junto con la carpeta temporal

Remocion: borrar `lib/src/features/user/presentation/temporary/boat/`, la ruta `RouteNames.boatRequestTrip`, la pestana `Lancha` y los flags `temporaryBoatMode`.
