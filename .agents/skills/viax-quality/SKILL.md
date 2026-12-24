---
name: viax-quality
description: "Coordina auditorías amplias o validaciones transversales de VIAX y define comprobaciones ligeras enfocadas para los cambios."
---

# viax-quality

## Alcance

Cada skill técnica realiza sus comprobaciones focalizadas. Usa esta skill para auditorías solicitadas, riesgos transversales o cuando una comprobación local no aclare el impacto.

## Validación

1. Revisa el diff propio, consumidores directos, documentación y archivos accidentales. Conserva cambios previos.
2. En Dart, si resulta viable sin sobrecargar el equipo, analiza rutas editadas y dependencias directas con §flutter analyze lib/ruta/archivo.dart§. Evita análisis global por defecto. Amplía el alcance solo si la causa lo exige y respeta las restricciones de [AGENTS.md](../../../AGENTS.md).
3. Corrige errores introducidos por el cambio y repite la comprobación afectada. Reporta errores previos sin modificar código ajeno.
4. No ejecutes builds, arranques ni pruebas que compilen. El desarrollador los realiza en macOS y Windows.

Cuando haya análisis Dart, registra las rutas y el comando exacto. Si una configuración global, rutas, temas, providers o `pubspec.yaml` amplían el impacto, revisa los consumidores pertinentes y deja el análisis global al desarrollador cuando resulte pesado. Si no se pudo analizar, indica el motivo.

## Skills compañeras

Carga únicamente las skills de los componentes auditados. Para datos compartidos usa [viax-data-contracts](../viax-data-contracts/SKILL.md). Para infraestructura usa [viax-infrastructure](../viax-infrastructure/SKILL.md).

## Cierre

Reporta archivos modificados, comandos realmente ejecutados y resultados. Indica validaciones pendientes, documentación y temporales propios eliminados. Menciona despliegue o migraciones solo si aplicaron y especifica su resultado.
