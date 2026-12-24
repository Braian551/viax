# Verificación del perfil del conductor

La app consulta el perfil con la sesión del conductor. Si la sesión venció o la consulta falla, muestra un error y permite volver a ingresar o reintentar. No genera un perfil vacío con documentos pendientes.

La pantalla de empresa muestra el estado de la solicitud de vinculación. El perfil móvil usa `estado_verificacion` y `aprobado` del registro del conductor para mostrar la aprobación del perfil. La disponibilidad también requiere que el perfil esté completo y no tenga documentos pendientes o rechazados.
