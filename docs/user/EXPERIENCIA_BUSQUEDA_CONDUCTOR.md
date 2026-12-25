# Experiencia de búsqueda de conductor

## Flujo

El trabajador de asignación busca conductores disponibles y elegibles para el vehículo, la empresa y los bloqueos del pasajero. La ubicación y la presencia provienen de los índices de disponibilidad del servidor. El radio comienza en 8 km y puede ampliarse hasta 10 km cuando no quedan candidatos. Los límites vigentes se configuran en el trabajador.

La app muestra actividad indeterminada mientras consulta el estado. Las siluetas representan candidatos agregados confirmados en la última ronda. El panel expandido conserva el origen, destino, vehículo, empresa, precio y pago seleccionados. La búsqueda no cambia esas condiciones automáticamente. Al terminar se puede volver a elegir un servicio.

## Datos y eventos

`get_trip_status.php` incluye `trip.search_experience` mientras existe una búsqueda pendiente con datos disponibles. Contiene `version`, `round`, `phase`, `candidate_count`, `offers_sent`, `offers_viewed`, `radius_km`, `max_radius_km`, `started_at` y `expires_at`. Las horas son segundos Unix del servidor.

- `searching`, `candidates_found`, `expanding_search` y `limited_availability` reflejan consultas reales del trabajador.
- `offers_dispatched` indica una oferta enviada al canal del conductor. No confirma entrega al dispositivo.
- `offers_viewed` indica que la tarjeta visible confirmó una apertura autenticada. El contador acumula ofertas abiertas una vez por oferta. No mide revisión activa.
- La aceptación y la asignación se reflejan mediante el estado canónico del viaje. Solo entonces se muestran los datos del conductor asignado.

El cliente se suscribe al canal de la solicitud. Los eventos `request.status_changed` solicitan una actualización autenticada. El long polling recupera cambios perdidos y la versión descarta respuestas antiguas. Al volver al primer plano se consulta el estado vigente. La política existente de presencia puede cerrar búsquedas abandonadas.

No se muestran ubicaciones ni fotografías de conductores sin asignar. No se calcula una hora de asignación sin una estimación fiable. El radio del mapa usa la distancia real comunicada por el servidor.

## Validación pendiente en dispositivos

Verificar el flujo con un pasajero y varios conductores, incluidas aperturas, rechazos, vencimientos, aceptación simultánea, cancelación, pérdida de conexión y recuperación. Revisar movimiento reducido, tamaños de texto, modo oscuro y accesibilidad en Android e iOS.
