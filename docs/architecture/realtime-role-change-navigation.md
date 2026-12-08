# Cambio de rol en tiempo real

## 2026-06-05

- El backend admin ahora publica `user.role_changed` por el canal realtime `user:{id}` cuando cambia el `tipo_usuario`.
- La app Flutter escucha ese evento de forma global, actualiza la sesion persistida y redirige de inmediato a la home del nuevo rol sin cerrar sesion.
- La reconciliacion con `profile.php` queda en segundo plano para completar datos finales sin retrasar la navegacion visible cuando llega el WebSocket.
- Se corrigio tambien la persistencia local de `empresa_id` para eliminarla cuando el backend devuelve `null`, evitando contexto stale al pasar de conductor o empresa a cliente.
