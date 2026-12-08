# Gestión de Roles de Usuarios

## Cambio administrativo de conductor a otro rol

- Al editar un usuario que actualmente es `conductor` y seleccionar un rol distinto, el panel de admin muestra una alerta de confirmación antes de guardar.
- El frontend envía la bandera `confirm_role_downgrade: true` para que el backend procese la degradación como una acción confirmada.
- El backend limpia los datos operativos de conductor asociados al usuario:
  - `detalles_conductor`
  - `documentos_conductor_historial`
  - `documentos_verificacion`
  - `solicitudes_vinculacion_conductor`
  - `drivers_live_location`
  - `empresa_vehiculo_notificaciones`
  - `conductores_favoritos`
  - `historial_confianza`
- Se conservan históricos administrativos y financieros como pagos, facturas y viajes.
- Después del cambio, el sistema envía un correo al usuario notificando que el cambio de rol fue realizado por administración.
