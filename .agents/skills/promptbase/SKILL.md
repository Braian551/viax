---
name: promptbase
description: "Coordina las skills de VIAX para tareas del proyecto y dirige al dominio correspondiente cuando se solicita la skill base."
---

# promptbase

## Uso

Conserva el objetivo de la tarea y consulta [AGENTS.md](../../../AGENTS.md) para las reglas universales y la tabla de enrutamiento. Selecciona las skills según los componentes afectados.

## Coordinación

- Lee la skill del dominio principal y sus referencias cuando correspondan.
- Sigue las condiciones de sus skills compañeras. Si una skill ya fue leída, reutiliza sus reglas.
- Las skills compañeras aportan reglas de su dominio y devuelven el control a la tarea principal.
- Mantén los cambios dentro del alcance autorizado y reporta las validaciones reales.
