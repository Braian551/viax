# Seguimiento del viaje del pasajero

La pantalla de viaje activo mantiene el mapa visible y utiliza superficies sólidas del tema para el encabezado y el panel inferior. El modo del mapa sigue la preferencia de tema de la aplicación.

## Panel

El panel comienza en el nivel intermedio. Se puede arrastrar o pulsar el tirador para cambiar de nivel.

- Contraído muestra el tiempo restante y el estado.
- Intermedio añade distancia, progreso, destino, conductor, placa y accesos a seguridad, compartir y ayuda.
- Expandido permite consultar los datos disponibles del vehículo, las métricas del viaje, la hora de inicio y el precio.

El panel adapta su altura al espacio disponible y al tamaño del texto. Las animaciones respetan la preferencia del sistema para reducir el movimiento.

## Mapa y datos

El marcador reutiliza los recursos de vehículos existentes y se interpola entre ubicaciones recibidas. La línea distingue el tramo recorrido del pendiente. La cámara enfoca la ubicación del pasajero a nivel de calle y considera la altura del panel. Si aún no hay ubicación del pasajero, utiliza el vehículo como referencia y, en último término, el origen. El seguimiento se pausa al mover el mapa y el botón de ubicación permite recentrarlo. La ruta utiliza un trazo más ancho que se adapta al zoom.

La distancia restante se calcula sobre la geometría recibida de Mapbox. La llegada se estima a partir de la duración de la ruta y la distancia restante. La ruta se solicita con tráfico cuando está disponible y se actualiza de forma limitada por tiempo o desviación. Si no hay una duración válida, se muestra «Calculando llegada».

Seguridad ofrece acceso a las funciones existentes de compartir ubicación y contactar con soporte. El centro de contactos de confianza y los reportes de emergencia requieren servicios específicos antes de incorporar esas acciones a esta vista. Los datos que no estén disponibles, como el método de pago o la empresa, no se muestran como si fueran confirmados.

La atribución conserva el logotipo de Mapbox y enlaces a Mapbox, OpenStreetMap y la opción de mejorar el mapa. Los logotipos proceden del [recurso de Mapbox GL JS](https://github.com/mapbox/mapbox-gl-js/blob/main/src/css/svg/mapboxgl-ctrl-logo.svg), con las variantes de contraste de su hoja de estilo.
