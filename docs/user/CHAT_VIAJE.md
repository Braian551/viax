# Chat del viaje

El chat combina el historial inicial, las actualizaciones periódicas y las respuestas de envío mediante el identificador del mensaje del servidor. Si una actualización llega antes de que termine el envío, el mensaje se muestra una sola vez.

Los mensajes con el mismo texto y distintos identificadores se conservan. Las actualizaciones de otras solicitudes se descartan.

Mientras el chat está visible, la app confirma los mensajes recibidos y reintenta
si falla la confirmación. El remitente consulta periódicamente las lecturas de
sus mensajes y ve la doble marca cuando el destinatario los lee. Al pasar la
app a segundo plano se pausa esta sincronización y se reanuda al volver.
