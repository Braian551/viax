---
name: viax-git
description: "Guía operaciones Git de desarrollo en VIAX, incluidos repositorios independientes, protección de cambios existentes e integración solicitada."
---

# viax-git

## Repositorios y estado

- El repositorio principal, `backend/` y `sitioweb/` pueden tener historiales independientes. Comprueba raíz, rama, remoto y `git status` en cada uno antes de operar.
- En `backend/` trabaja en `mac`. Si está en otra rama, conserva los cambios existentes y determina cómo continuar sin forzar el cambio de rama.
- Protege cambios staged, unstaged y untracked. Incluye en commits solo archivos propios relacionados con la tarea. Evita reset, clean y force push. Al limpiar ramas, verifica que estén integradas y sin trabajo activo antes de eliminarlas.

## Cierre y publicación

En macOS, trabaja exclusivamente en `main` para móvil y reglas del repositorio principal, y en `mac` para backend. Publica en `origin/main` y `origin/mac` respectivamente. Está prohibido crear o usar otras ramas de trabajo para estos componentes. Al terminar cambios solicitados, crea un commit solo con los archivos propios y súbelo a la rama indicada, salvo instrucción contraria del usuario, según [AGENTS.md](../../../AGENTS.md). Revisa las referencias remotas antes de subir. Si el remoto incluye trabajo ajeno pendiente de publicación, no lo publiques sin verificar su alcance. Un push no autoriza despliegues.

En el reporte final, identifica cada publicación con estos datos:

- Componente afectado: móvil, backend o web. Distingue `sitioweb/` de Flutter web cuando corresponda.
- Repositorio, remoto, rama y hash del commit publicado.
- Si un commit abarca varios componentes, enuméralos. Si hay varios repositorios, informa cada publicación por separado. Para reglas compartidas sin cambios de producto, indica «reglas del repositorio principal».
- Si el commit o el push quedó pendiente o falló, indica el estado y el motivo. No lo presentes como publicado sin verificar el resultado del push.

## Integración

1. Usa únicamente el repositorio original de VIAX. Está prohibido crear clones, copias del proyecto o árboles de trabajo de Git, incluso temporales. Publica en `main` para móvil y reglas y en `mac` para backend.
2. Actualiza referencias con `git fetch`. Si la rama activa contiene cambios ajenos, usa un índice temporal basado en la rama de destino y crea el commit con los archivos propios sin cambiar la rama activa. Conserva el índice y los archivos existentes.
3. Revisa los contratos entre componentes antes de integrar cambios relacionados. Resuelve conflictos revisando ambos lados.
4. Elimina ramas redundantes únicamente después de comprobar que sus commits están integrados y que ningún árbol de trabajo las utiliza. Conserva ramas sin integrar y las usadas por árboles de trabajo activos. Al cerrar cada tarea, compara las ramas locales y remotas con `main` o `mac` según el repositorio y aplica la limpieza autorizada en [AGENTS.md](../../../AGENTS.md). Antes de borrar una rama remota, confirma que su referencia sigue integrada y sin trabajo activo.

En macOS y Windows el desarrollador realiza las compilaciones. Git se utiliza en desarrollo. Para producción consulta [viax-infrastructure](../viax-infrastructure/SKILL.md).
