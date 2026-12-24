---
name: viax-services
description: "Trabaja sobre microservicios Node.js de VIAX para dispatch, pricing y tracking, sus contratos Redis y métricas operativas."
---

# viax-services

## Alcance

Revisa §services/dispatch/§, §services/pricing/§ y §services/tracking/§ según el servicio afectado. Consulta la documentación específica en §docs/architecture/§.

## Skills compañeras

- [viax-data-contracts](../viax-data-contracts/SKILL.md) para cambios de eventos, claves Redis, estados o payloads.
- [viax-backend](../viax-backend/SKILL.md) si cambia el contrato con PHP o sus workers.
- [viax-infrastructure](../viax-infrastructure/SKILL.md) para configuración, operación o despliegues expresamente autorizados.
- [viax-documentation](../viax-documentation/SKILL.md) para cambios de comportamiento u operación.

## Validación y métricas

Comprueba la sintaxis de cada archivo JavaScript editado con §node --check ruta/al/archivo.js§. Revisa productores y consumidores de colas y eventos. Los scripts §scripts/check_dispatch_metrics.sh§, §scripts/check_pricing_metrics.sh§ y §scripts/check_tracking_metrics.sh§ sirven para inspecciones operativas según su contenido. Comprueba su destino antes de ejecutarlos. Las consultas a producción requieren autorización.

Para despliegue autorizado sigue [la referencia de servicios](../viax-infrastructure/references/node-deploy.md). La imagen la compila el desarrollador.
