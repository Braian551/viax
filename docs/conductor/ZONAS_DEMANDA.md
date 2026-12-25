# Zonas de demanda en el mapa del conductor

La app consulta `/conductor/get_demand_zones.php` con la sesión del conductor y su ubicación. Si la ruta devuelve HTTP 404, elimina las zonas en caché de la vista, informa la incidencia una vez y vuelve a comprobarla después de 15 minutos. Los demás errores conservan el reintento progresivo.

La ruta debe estar incluida en el mapa público del backend y en la configuración activa del proxy. Publicar el código en Git no actualiza por sí solo el servidor de producción.
