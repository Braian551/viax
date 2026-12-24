---
name: viax-infrastructure
description: Guía infraestructura, backups y despliegues expresamente autorizados de VIAX para PHP, servicios Node.js, Docker, Nginx y Supervisor.
---

# viax-infrastructure

## Autorización

No despliegues, reinicies servicios, ejecutes migraciones ni modifiques producción sin autorización explícita. Un cambio de código por sí solo no autoriza operaciones productivas. Confirma el componente y alcance autorizados. El desarrollador ejecuta las compilaciones, incluidas imágenes Docker.

## Referencias operativas

- [Backend PHP](references/php-deploy.md) para despliegues autorizados del backend.
- [Servicios Node.js](references/node-deploy.md) para despliegues autorizados de dispatch, pricing y tracking.
- [Backups](../../../docs/architecture/backup-rules.md) para creación o validación de backups autorizados.

Consulta la configuración vigente antes de actuar. La infraestructura se encuentra en `infra/nginx/` y `infra/supervisor/`. No uses Git en producción. El VPS legacy solo se consulta si se solicita revisión histórica, comparación o migración residual.

## Skills compañeras

- [viax-backend](../viax-backend/SKILL.md) para cambios PHP y migraciones.
- [viax-services](../viax-services/SKILL.md) para servicios Node.js y métricas.
- [viax-git](../viax-git/SKILL.md) para repositorios de desarrollo.

Reporta los pasos realmente ejecutados y las verificaciones pendientes. Si falta una imagen compilada por el desarrollador, deja el despliegue pendiente.
