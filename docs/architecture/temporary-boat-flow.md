# Flujo temporal Lancha

Se agrego una entrada temporal `Lancha` en el home cliente.

La funcionalidad reutiliza el flujo existente de destino y preview de viaje:

- seleccion de origen/destino
- busqueda de lugares
- cache de ruta
- cotizacion y vehiculos por APIs actuales

En el preview temporal se cambia solo la presentacion:

- la geometria dibujada pinta agua OSM consultada por Overpass POST en fases: `waterway=river|canal`, luego `stream` y superficies `water=river|canal`, y finalmente superficies de rio/`riverbank`
- la consulta fluvial se divide por corredor en bounds pequenos entre origen/destino; cada parte se cachea como red fluvial y luego se deduplica por id/geometria OSM
- si Overpass responde 406, 429, 5xx, 504 o timeout, se prueban endpoints alternos y ese fallo no se cachea como una ruta vacia
- el trazado temporal evita cache y fallback de navegacion normal; primero intenta un grafo OSM de agua conectado, no dirigido y bidireccional, y luego una mascara A* de agua
- si no hay geometria fluvial confiable, no pinta ruta y muestra estado de no disponibilidad
- el servicio fluvial registra diagnostico de features Overpass, segmentos, distancia al agua y motivo de descarte antes de devolver `null`
- no dibuja conectores rectos entre origen/destino y el cauce cuando hay datos OSM suficientes
- Mapbox Directions no se usa para rutas fluviales porque sus perfiles publicos son viales/peatonales/bici y no soportan rutas atravesando cuerpos de agua
- si Overpass no responde o no hay cauces cercanos confiables, no se pinta ruta fluvial
- el origen fluvial usa GPS/punto crudo como coordenada base; el geocoder queda solo para texto de display y no reemplaza lat/lng en modo Lancha
- antes de calcular la ruta, el servicio temporal snapea origen y destino al segmento de agua cercano y usa esos puntos finales en cache, marcadores y polyline
- si el origen o destino estan lejos del agua, el preview muestra un mensaje especifico en vez de intentar navegacion terrestre
- el panel de vehiculos queda fijo, sin arrastre
- la cabecera del panel muestra `Modo fluvial` y, cuando ya hay ruta fluvial, un boton `Navegar`
- el boton `Navegar` abre una pantalla temporal que reutiliza el patron Mapbox nativo del viaje activo del conductor: pitch 3D, location puck por heading, camara en seguimiento, lectura de compas y el indicador de velocidad del conductor
- la ruta fluvial queda en memoria del preview y se repinta sobre Mapbox al recargar estilo, para mantener la guia visual aun con conexion inestable
- los controles de centrar/3D y velocidad se ubican por encima del panel inferior para que el drag no los tape
- la navegacion deja visible el puck nativo de Mapbox como ubicacion principal y solo dibuja un conector corto desde el GPS real cuando el punto queda separado del cauce
- el aviso de GPS sin actualizacion se oculta solo y reaparece con cooldown si la condicion continua
- los badges del mapa muestran solo origen y destino, sin ETA ni hora de llegada
- no se agregan endpoints ni reglas de negocio nuevas
- la navegacion temporal no crea solicitud, no publica tracking y no usa Redis/WebSocket porque el preview aun no tiene viaje activo; queda limitada al preview de lancha para poder eliminarla junto con la carpeta temporal

Remocion: borrar `lib/src/features/user/presentation/temporary/boat/`, la ruta `RouteNames.boatRequestTrip`, la pestana `Lancha` y los flags `temporaryBoatMode`.
