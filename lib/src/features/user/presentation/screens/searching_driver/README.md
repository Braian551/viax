# Búsqueda del conductor

Durante la búsqueda, la cámara empieza cerca del punto de origen. El círculo
visible y el zoom crecen juntos de forma gradual hasta el radio comunicado por
el servidor. El radio real de búsqueda sigue siendo el que determina el servidor.
La transición respeta la preferencia de reducir movimiento.

La ruta se dibuja con mayor grosor en la vista de búsqueda para mantenerla
visible al alejar el mapa. Las demás vistas conservan su encuadre de ruta.

## Panel de asignación

El encabezado obtiene sus mensajes de `MatchingStatus` y el resumen del servidor.
La barra segmentada representa actividad observada. Los avatares anónimos
representan aperturas únicas. La hora estimada se muestra únicamente con
confianza suficiente comunicada por el servidor. Las transiciones respetan
la preferencia de reducir movimiento. Los detalles conservan las acciones
de cancelación y autorización de búsqueda.
