# Municipios de operacion de empresa

## 2026-06-05

- Se corrigio la lectura de `municipios_operacion` en configuracion de empresa.
- Si la tabla normalizada `empresa_municipios_operacion` no existe o no tiene filas para la empresa, el backend ahora hace fallback a `empresas_configuracion.zona_operacion`.
- Esto evita que una zona de operacion guardada se pierda visualmente al recargar en sitio web o app cuando el entorno sigue usando el almacenamiento legacy.
