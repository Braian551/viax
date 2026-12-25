# Experiencia de búsqueda de conductor

## Flujo

El trabajador de asignación busca conductores disponibles y elegibles para el vehículo, la empresa y los bloqueos del pasajero. La ubicación y la presencia provienen de los índices de disponibilidad del servidor. El radio comienza en 1 km y aumenta 1 km cada 15 segundos hasta 10 km. Los límites vigentes se configuran en el trabajador.

El panel compacto conserva el tirador, el título, el texto de estado, el indicador y el enlace para ver detalles. La barra superior segmentada indica las fases observadas de búsqueda, envío, apertura y confirmación. El título cambia cuando un conductor abre la solicitud y muestra cuántos conductores distintos la han visto. Las siluetas representan aperturas confirmadas. Sin aperturas se muestra el indicador de búsqueda. El panel expandido conserva el origen, destino, vehículo, empresa, precio y pago seleccionados. Al terminar se puede volver a elegir un servicio.

Una tarjeta abierta en primer plano indica revisión activa. Si se cierra o deja de enviar señales, el texto vuelve al conteo histórico. La asignación solo se anuncia cuando el servidor confirma el viaje.

Las referencias de DiDi sobre el [centro de viajes](https://web.didiglobal.com/au/blog/introducing-trip-centre/) y [las solicitudes inmediatas](https://web.didiglobal.com/au/help-center/ride-now-with-didi/) distinguen la solicitud de la aceptación. No documentan un contador público de visualizaciones. El indicador de VIAX utiliza sus propios eventos confirmados.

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

## Estimación y prioridad

La hora de asignación es independiente de la llegada del conductor y de la duración del viaje. Solo aparece cuando el servidor dispone de historial comparable suficiente y disponibilidad actual. Si no existe una estimación fiable, se mantiene el mensaje de búsqueda.

El servidor prioriza las solicitudes que llevan al menos 30 segundos en la cola. Si hay solicitudes normales esperando, se atiende una después de dos extracciones prioritarias. El contador usa la hora del servidor y solo se muestra mientras la solicitud está en cola. La prioridad no garantiza asignación ni cambia el precio.

Los avatares son anónimos y representan conductores únicos que abrieron la tarjeta. El panel muestra la autorización para continuar cuando el servidor la solicita. Los rechazos y vencimientos devuelven la búsqueda a un estado neutral.
