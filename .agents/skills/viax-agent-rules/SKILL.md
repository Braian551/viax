---
name: viax-agent-rules
description: "Mantiene AGENTS.md, las skills y sus referencias de VIAX. Úsala para dividir, editar o auditar reglas y rutas de carga."
---

# viax-agent-rules

## Fuente de cada regla

- [AGENTS.md](../../../AGENTS.md) contiene reglas universales, autorización y rutas de carga.
- Cada skill contiene reglas de su dominio y condiciones para cargar compañeras.
- Las referencias de una skill contienen procedimientos extensos de ese dominio.
- La documentación en §docs/§ describe el estado del producto. Evita convertirlo en una regla permanente sin motivo.

## Edición

1. Localiza la regla existente antes de crear otra. Cambia su fuente canónica y enlázala desde los consumidores.
2. Mantén §name§ igual al directorio y una descripción específica en el frontmatter YAML.
3. Usa enlaces relativos para skills y referencias. Comprueba que cada enlace exista y que el enrutamiento coincida con el alcance.
4. Para reglas técnicas, carga la skill propietaria correspondiente. Actualiza también la tabla de [AGENTS.md](../../../AGENTS.md) si cambia el enrutamiento.
5. Revisa el diff, la codificación UTF-8 y las reglas contradictorias. Conserva el trabajo previo del usuario.

No cargues todas las skills para cambiar una regla universal.
