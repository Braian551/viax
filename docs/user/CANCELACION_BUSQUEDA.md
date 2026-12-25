# Cancelación durante la búsqueda

La pantalla de búsqueda permite volver mediante el botón superior o la acción Atrás del sistema. Ambas acciones muestran una confirmación con las opciones de seguir buscando y cancelar el viaje. Cancelar viaje aparece en rojo a la izquierda y Seguir buscando en azul sólido a la derecha. Ambos usan texto blanco y mantienen espacio entre ellos. En pantallas muy estrechas o con texto muy ampliado, ocupan filas completas para mantener las etiquetas legibles.

Al pasar la aplicación a segundo plano durante la búsqueda, la app solicita cancelar la búsqueda. Si falla la conexión, reintenta mientras la pantalla siga activa. El servidor verifica que la solicitud continúe pendiente y conserva los viajes ya asignados.

La app renueva la presencia de la búsqueda al consultar su estado. Si el sistema termina la app sin entregar el aviso de salida, el worker de despacho cancela la búsqueda cuando vence el plazo de presencia de 90 segundos. La recuperación depende de Redis y del worker en ejecución.

La salida de la app durante un viaje ya aceptado o en curso conserva el flujo normal de recuperación del viaje.

Al reiniciar la app, una búsqueda iniciada en este dispositivo se cancela si sigue pendiente. Los viajes aceptados se recuperan normalmente. Si falla la cancelación, se conserva la marca para reintentar en otro inicio.
