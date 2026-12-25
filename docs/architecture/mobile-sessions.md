# Sesión móvil persistente

La app conserva la sesión local al fallar la red o la validación legal. Renueva
el acceso breve antes de que venza y reintenta las solicitudes autorizadas
cuando corresponde. La pantalla legal ofrece reintentar y el cierre explícito
regresa a la bienvenida con todos los métodos de acceso.

El servidor conserva la sesión renovable para clientes móviles actualizados.
La renovación no permite cuentas inactivas ni identidades Apple revocadas.
Consulta [la guía del backend](../../backend/docs/auth/MOBILE_SESSIONS.md)
para la migración, las limitaciones de sesiones antiguas y la verificación.
