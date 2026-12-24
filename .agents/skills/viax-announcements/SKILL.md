---
name: viax-announcements
description: "Implementa avisos, promociones, novedades y mantenimiento dentro de la aplicación VIAX con segmentación y estado local."
---

# viax-announcements

## Skills compañeras

- [viax-mobile](../viax-mobile/SKILL.md) para estado, navegación y persistencia local.
- [viax-design](../viax-design/SKILL.md) para modales, onboarding y splash.

## Comportamiento

- Mantén la configuración en código con activación explícita mediante §true§ o §false§, sin depender de base de datos.
- Permite segmentar por §todos§, §cliente§, §conductor§, §admin§, §empresa§ y §soporte§. Añade filtro por empresa cuando corresponda.
- Guarda localmente la visualización con claves versionadas o ventanas temporales.
- Muestra avisos cerrables como modal u onboarding al entrar al home del rol con sesión iniciada y segmentación coincidente. Para mantenimiento obligatorio usa una pantalla bloqueante no cerrable.
- Si se agrega una función visible, actualiza el anuncio de actualización correspondiente con un resumen breve.
