---
name: viax-backend
description: "Implementa o revisa el backend PHP de VIAX, sus endpoints, autenticación, workers, SQL y migraciones en el repositorio backend."
---

# viax-backend

## Alcance

Trabaja en §backend/§ y su documentación relacionada. Antes de editar, comprueba la rama §mac§ y el estado del repositorio. Usa exclusivamente §mac§ y publica en §origin/mac§. Está prohibido crear o usar otras ramas de trabajo para backend. Respeta §backend/AGENTS.md§ y conserva cambios existentes.

## Skills compañeras

- [viax-data-contracts](../viax-data-contracts/SKILL.md) cuando cambien valores compartidos, estados, identificadores, payloads, SQL, Redis o eventos.
- [viax-services](../viax-services/SKILL.md) cuando el cambio afecte dispatch, pricing, tracking o sus consumidores.
- [viax-legal](../viax-legal/SKILL.md) cuando cambie el tratamiento de datos, permisos o capacidades declaradas.
- [viax-infrastructure](../viax-infrastructure/SKILL.md) solo si se solicita un despliegue autorizado o se modifica infraestructura.
- [viax-documentation](../viax-documentation/SKILL.md) cuando haya impacto funcional, operativo o arquitectónico.

## Implementación y validación

Revisa rutas, consumidores y migraciones existentes. Valida entradas y permisos en el servidor y evita exponer secretos en respuestas y logs. Usa comprobaciones de sintaxis ligeras sobre archivos PHP modificados cuando sean viables. Revisa el contrato con Flutter y la web si cambia una API. El desarrollador ejecuta las compilaciones.

## Comisiones y pagos

Aplica la [regla compartida de comisiones](../viax-data-contracts/references/comisiones.md).
Usa el cálculo común de deuda para consultas, reportes y confirmaciones.
