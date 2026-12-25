---
name: viax-design
description: "Guía cambios visuales de VIAX en Flutter, tema, widgets, accesibilidad, responsive y comentarios de lógica de vistas."
---

# viax-design

## Skills compañeras

- [viax-mobile](../viax-mobile/SKILL.md) para implementación Flutter y ciclo de vida.
- [viax-announcements](../viax-announcements/SKILL.md) cuando la interfaz sea un aviso o una pantalla de mantenimiento.

## Reglas visuales

- Usa §Theme.of(context)§, §ColorScheme§ y §TextTheme§. Reserva §AppColors§ para colores globales o de marca ya definidos.
- Aplica la [regla de colores sólidos y azul principal VIAX](../../../AGENTS.md#reglas-universales) en toda la interfaz.
- Reutiliza componentes y tokens existentes. Comprueba modo claro y oscuro, anchos estrechos, texto ampliado y teclado visible.
- Evita dimensiones fijas que produzcan overflow. Mantén etiquetas y controles accesibles.
- Comenta en español la intención de bloques no triviales que cambien flujo, estado, animaciones, carga diferida, mapas, caché, navegación o transformación de datos. Evita comentarios línea por línea.
