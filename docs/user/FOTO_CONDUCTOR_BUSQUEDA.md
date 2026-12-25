# Foto del conductor durante la búsqueda

Por defecto, el pasajero ve un avatar anónimo mientras busca conductor. En su perfil, el conductor puede autorizar que su foto se muestre mientras mantiene abierta la tarjeta de esa solicitud. Puede retirar la autorización desde el mismo control.

El servidor comprueba la sesión del pasajero, la presencia activa de la oferta y la autorización del conductor. Si falta la autorización, la foto o la señal de revisión, la app conserva el avatar. Después de la asignación continúa el flujo habitual de datos del conductor.

## Requisito del backend

La migración `079_driver_search_photo_consent.sql` agrega la preferencia desactivada por defecto. Debe aplicarse mediante el procedimiento de migraciones antes de habilitar el control en un entorno. La publicación del código no ejecuta la migración.

La foto de búsqueda se vuelve a consultar al recibir el estado actualizado del viaje. Al retirar el permiso puede haber una demora de hasta el siguiente ciclo de consulta del pasajero.
