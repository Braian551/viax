# Cámara de navegación del conductor

## Diagnóstico

La cámara anterior recibía órdenes de centrado limitadas a intervalos de 1,5 segundos y transiciones independientes del indicador de ubicación de Mapbox. El indicador nativo consumía su propio rumbo, mientras la cámara usaba muestras del GPS de la aplicación. Esto podía dejar la cámara atrás y mostrar el indicador girado respecto a la vía. El modelo también requiere una corrección de su eje local.

## Seguimiento

DriverNavigationCamera coordina el encuadre y el indicador a partir de posiciones válidas. Interpola las coordenadas y los ángulos por el arco corto. Prioriza la tangente de una ruta cercana y confiable, seguida del curso GPS y del desplazamiento. Conserva el último rumbo al detenerse y puede recuperar el rumbo por desplazamiento confirmado cuando el GPS informa velocidad cero. En iOS puede usar una sola lectura inicial de brújula con norte verdadero y precisión suficiente. En Android se evita usar la brújula sin corregir la declinación magnética.

El controlador del viaje envía los fotogramas a Mapbox de forma serializada y limita su frecuencia a aproximadamente 30 por segundo. El indicador 3D utiliza una capa de modelos y las mismas muestras interpoladas. Si la capa falla, se habilita el indicador nativo como respaldo, cuyo rumbo depende de Mapbox.

La flecha usa una escala uniforme de pantalla de 12 unidades tanto en la capa sincronizada como en el indicador nativo de respaldo. La reducción deja visible la línea de ruta sin alejar la cámara. El frente del modelo usa un ajuste de −90° para alinearse con el rumbo de avance en ambos renderizadores. Mapbox mantiene el tamaño en pantalla mediante el modo viewport.

La sombra de contacto está integrada en el mismo modelo GLB y comparte la posición y la rotación de la flecha. Se desactiva la sombra proyectada de Mapbox para evitar que se actualice por separado. El modelo se genera y comprueba con `python3 scripts/generate_driver_navigation_puck.py --contact-shadow --check`.

Los estados son seguimiento, exploración libre, vista general, recentrado y ubicación no disponible. Los gestos suspenden el seguimiento. Tras diez segundos sin gestos se recupera automáticamente si hay una ubicación válida. El botón de recentrado también lo recupera desde la cámara actual. La vista general permanece abierta hasta que el conductor decide volver. Una posición imprecisa conserva la última vista válida. El panel inferior modifica el margen de cámara y el encuadre sitúa al conductor aproximadamente al 70 % de la altura útil.

## Perspectiva y ruta

Los modos 2D, 2.5D, 3D y Super 3D conservan la preferencia del conductor. El zoom se adapta gradualmente a la velocidad y a la distancia a la maniobra. Parte de 18,8 al detenerse, se limita a 17,2 en vías rápidas y alcanza 19,2 cerca de una maniobra. Una variación inferior a 0,15 evita ajustes repetidos. La velocidad del GPS local dirige el encuadre. La coincidencia con la vía se usa solo cuando la geometría y la precisión lo permiten. El GPS original se conserva para el registro del viaje. La detección de desvíos confirma varias muestras antes de solicitar un recálculo.

## Validación

Las pruebas unitarias de cámara cubren cruces del norte, giros, movimiento, GPS impreciso, pérdida y recuperación, exploración, vista general, recentrado y encuadre. Las pruebas de modos y progreso de ruta están en test/driver_navigation_mode_test.dart.

La orientación del modelo, la carga de la capa y la fluidez deben verificarse en dispositivos físicos Android e iOS durante recorridos con giros. También quedan pendientes las comprobaciones de temas, recuperación tras bloqueo, regreso desde aplicaciones externas y grabación del recorrido.

## Referencias

- [Animaciones de cámara de Mapbox Flutter](https://docs.mapbox.com/flutter/maps/guides/camera-and-animation/animations/)
- [Capas de modelos de Mapbox](https://docs.mapbox.com/style-spec/reference/layers/#model)
