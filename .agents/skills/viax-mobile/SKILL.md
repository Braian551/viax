---
name: viax-mobile
description: "Implementa o revisa Flutter y Dart de VIAX en pantallas, widgets, estado, navegación, inicialización y permisos móviles."
---

# viax-mobile

## Alcance

Trabaja en §lib/§, §test/§, §integration_test/§ y configuración móvil relacionada. Reutiliza widgets, providers y servicios existentes.

## Skills compañeras

- [viax-design](../viax-design/SKILL.md) para cambios visuales, tema, responsive o animaciones.
- [viax-announcements](../viax-announcements/SKILL.md) para avisos, novedades o mantenimiento dentro de la app.
- [viax-data-contracts](../viax-data-contracts/SKILL.md) cuando cambien modelos compartidos, estados, roles o payloads.
- [viax-legal](../viax-legal/SKILL.md) cuando cambien permisos, datos personales o capacidades.
- [viax-backend](../viax-backend/SKILL.md) cuando cambie o se investigue el contrato de la API.
- [viax-quality](../viax-quality/SKILL.md) cuando se solicite una auditoría amplia o la validación sea transversal.

## Rendimiento

- Evita HTTP antes de §runApp()§. Inicializa Firebase y orientación según el arranque existente y difiere servicios que puedan esperar. Usa §Future.wait()§ para operaciones independientes cuando corresponda.
- Usa constructores §const§ cuando sea posible, widgets pequeños y listas perezosas para colecciones crecientes. Evita trabajo pesado en §build()§.
- Libera §StreamSubscription§, §Timer§ y controladores en §dispose()§. Evita notificar cambios de estado sin cambios de datos.
- Para imágenes remotas reutiliza el mecanismo de caché del proyecto y define dimensiones apropiadas. Optimiza los assets locales según su uso.

## Git y publicación

- Realiza los cambios móviles en el repositorio original de VIAX y publícalos en `origin/main`. Está prohibido crear ramas de trabajo, clones, copias del proyecto o árboles de trabajo de Git, incluso temporales. Sigue el procedimiento de [viax-git](../viax-git/SKILL.md) para conservar cambios ajenos.
- Revisa el estado y las referencias remotas antes de confirmar y subir. Conserva los cambios ajenos y sigue [viax-git](../viax-git/SKILL.md).
- La publicación en Git no autoriza desplegar a producción.

## Validación

Revisa archivos editados y consumidores directos. Si resulta ligero y está disponible, usa análisis estático enfocado sobre las rutas afectadas. El desarrollador realiza builds y arranques. Sigue [viax-quality](../viax-quality/SKILL.md) para el alcance de validación y el reporte.

## Comisiones del conductor

Aplica la [regla compartida de comisiones](../viax-data-contracts/references/comisiones.md).
La acción de pago debe estar visible con deuda positiva y consultar el contexto
actual antes de abrir el formulario.
