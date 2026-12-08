# Confirmacion de degradacion de rol en admin

## 2026-06-05

- Se reforzo la confirmacion al cambiar un usuario desde `conductor` hacia `cliente` u otro rol en el modulo admin.
- La hoja de edicion ahora vuelve a pedir confirmacion al guardar si el selector de rol no la dejo marcada antes.
- El modal ya no se cierra cuando el backend rechaza la actualizacion, para que el admin pueda confirmar y reintentar sin perder el contexto.
- El panel web en `sitioweb/src/features/admin/pages/AdminUsers.jsx` ahora muestra advertencia visible, checkbox de confirmacion y fallback con `window.confirm()` antes de enviar `confirm_role_downgrade` al backend.
