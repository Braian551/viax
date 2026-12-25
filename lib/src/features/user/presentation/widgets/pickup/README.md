# Selección del punto de encuentro

La cabecera muestra un botón circular para volver y una insignia con el icono
de ubicación y el título. La insignia usa el azul VIAX, una superficie sólida
y un borde adaptado al tema. El título puede ocupar varias líneas en pantallas
estrechas o con texto ampliado.

## Puntos de guía peatonal

Los puntos conectan el GPS con el punto de encuentro durante la selección y
la espera del conductor. Se usa la geometría peatonal de Mapbox Directions
cuando está disponible. Los puntos azul claro y más separados representan
solo una conexión directa de referencia y no garantizan un paso transitable.

La guía se oculta cerca del punto según la precisión del GPS. Los cambios
de destino se agrupan y las actualizaciones de GPS respetan un intervalo
mínimo de 15 segundos entre consultas. Se respeta la preferencia de reducir
animaciones.

El mapa de estas vistas usa `flutter_map` 8.2.2 con teselas Mapbox. La capa
`PolylineLayer` con `StrokePattern.dotted` dibuja los círculos en píxeles.
El SDK nativo de Mapbox ofrece
[GeoJsonSource y LineLayer](https://docs.mapbox.com/flutter/maps/examples/geojson_line/)
con `lineCap` y
[lineDasharray](https://docs.mapbox.com/flutter/maps/api/latest/mapbox_maps_flutter/LineLayer/lineDasharray.html).
La consulta existente de [Directions](https://docs.mapbox.com/help/glossary/routing-profile/)
usa el perfil `mapbox/walking`.
