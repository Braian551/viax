---
name: viax-web
description: "Implementa o revisa el sitio web de VIAX en sitioweb y los flujos de Flutter web, incluidos contratos con el backend y contenido legal."
---

# viax-web

## Alcance

Distingue §sitioweb/§, que puede ser un repositorio independiente, de Flutter web en el repositorio principal. Revisa la configuración y las instrucciones locales antes de editar.

## Skills compañeras

- [viax-git](../viax-git/SKILL.md) para operaciones de repositorio e integración solicitadas.
- [viax-mobile](../viax-mobile/SKILL.md) para Flutter web.
- [viax-backend](../viax-backend/SKILL.md) y [viax-data-contracts](../viax-data-contracts/SKILL.md) cuando cambien contratos o datos compartidos.
- [viax-legal](../viax-legal/SKILL.md) para términos, privacidad y permisos.
- [viax-documentation](../viax-documentation/SKILL.md) para cambios observables.

## Validación

Revisa rutas, configuración, consumidores de API y diseño adaptable. La compilación del despliegue se ejecuta en GitHub Actions. Para cambios web solicitados, la regla de [AGENTS.md](../../../AGENTS.md) autoriza desplegar `sitioweb/` mediante Actions. Activa `deploy` manualmente o incluye `[deploy-web]` en el commit que deba desplegarse. Comprueba el resultado del flujo. No uses este procedimiento para backend ni móvil.
