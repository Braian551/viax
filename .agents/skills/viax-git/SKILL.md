---
name: viax-git
description: "Guía operaciones Git de desarrollo en VIAX, incluidos repositorios independientes, protección de cambios existentes e integración solicitada."
---

# viax-git

## Repositorios y estado

- El repositorio principal, `backend/` y `sitioweb/` pueden tener historiales independientes. Comprueba raíz, rama, remoto y `git status` en cada uno antes de operar.
- En `backend/` trabaja en `mac`. Si está en otra rama, conserva los cambios existentes y determina cómo continuar sin forzar el cambio de rama.
- Protege cambios staged, unstaged y untracked. Incluye en commits solo archivos propios relacionados con la tarea. Evita reset, clean, force push y borrado de ramas ajenas.

## Cierre y publicación

Al terminar cambios solicitados, crea un commit solo con los archivos propios y súbelo a la rama remota correspondiente según [AGENTS.md](../../../AGENTS.md). Revisa las referencias remotas antes de subir. Si el remoto incluye trabajo ajeno pendiente de publicación, no lo publiques sin verificar su alcance. Un push no autoriza despliegues.

En el reporte final, identifica cada publicación con estos datos:

- Componente afectado: móvil, backend o web. Distingue `sitioweb/` de Flutter web cuando corresponda.
- Repositorio, remoto, rama y hash del commit publicado.
- Si un commit abarca varios componentes, enuméralos. Si hay varios repositorios, informa cada publicación por separado. Para reglas compartidas sin cambios de producto, indica «reglas del repositorio principal».
- Si el commit o el push quedó pendiente o falló, indica el estado y el motivo. No lo presentes como publicado sin verificar el resultado del push.

## Integración

Para tareas que incluyan integración o publicación, usa Git normal. `main` es la rama de integración del repositorio principal cuando así lo confirme el remoto. No introduzcas Git Flow.

1. Revisa referencias y diferencias con el remoto antes de integrar. Actualiza referencias con `git fetch` cuando la operación de integración lo requiera.
2. Revisa las ramas pendientes relacionadas con móvil, web y backend. Comprueba los contratos entre componentes antes de integrar cada cambio.
3. Usa una rama de trabajo o un worktree cuando sea necesario para aislar cambios. Respeta `mac` en el backend.
4. Resuelve conflictos revisando ambos lados y valida el alcance afectado. Publica e integra solo dentro de la autorización de la tarea y las reglas del remoto.

En macOS, para cambios de backend con integración solicitada, revisa también las ramas móviles y web relacionadas. En Windows, para cambios móviles o web con integración solicitada, revisa las ramas relacionadas del backend y la configuración Docker necesaria. Valida contratos antes de integrar.

En macOS y Windows el desarrollador realiza las compilaciones. Git se utiliza en desarrollo. Para producción consulta [viax-infrastructure](../viax-infrastructure/SKILL.md).
