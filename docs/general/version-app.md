# Versión de la aplicación

La versión visible en los perfiles y ajustes de cliente, conductor, empresa
y administrador se obtiene de los metadatos de la aplicación instalada mediante
`package_info_plus`. Flutter genera estos metadatos a partir de `version` en
`pubspec.yaml`, salvo que se indiquen valores distintos al compilar.

La interfaz muestra solo la versión, por ejemplo `1.5.0`. El número de
compilación de `pubspec.yaml` se conserva para la distribución y se omite
en la interfaz. Si no se pueden leer los datos, se indica que no están disponibles.
