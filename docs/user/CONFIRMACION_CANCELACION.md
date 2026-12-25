# Confirmación de cancelación

La búsqueda de conductor y la vista de viaje aceptado comparten
`TripCancellationDialog`. El diálogo adapta las acciones cuando el texto
del sistema está ampliado y utiliza los colores VIAX para continuar o cancelar.

Durante la búsqueda se puede seguir buscando o cancelar la solicitud. Si no hay
conductores disponibles, el diálogo permite volver al inicio. En un viaje
aceptado se informa de la posible tarifa de cancelación antes de confirmar.
Cada pantalla conserva su propio flujo de cancelación.
