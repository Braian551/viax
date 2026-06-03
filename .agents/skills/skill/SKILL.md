# MANDATORY FLUTTER ANALYZE RULE

Si se modifica cualquier archivo bajo:

* `lib/`
* `test/`
* `integration_test/`
* `pubspec.yaml`

el agente debe ejecutar análisis estático antes de finalizar, pero de forma enfocada para evitar consumo excesivo de tokens, tiempo o créditos.

## Regla principal

El agente NO debe ejecutar `flutter analyze` completo por defecto.

Debe analizar únicamente:

1. Archivos editados directamente.
2. Archivos relacionados con la vista, widget, provider, servicio o flujo afectado.
3. Archivos importados o dependientes que puedan romperse por el cambio.
4. Tests específicos relacionados, si existen.

## Comando recomendado

Para archivos específicos:

```bash
flutter analyze lib/ruta/archivo_editado.dart
```

Para varios archivos relacionados:

```bash
flutter analyze lib/ruta/archivo_editado.dart lib/ruta/archivo_relacionado.dart
```

## Cuándo ejecutar `flutter analyze` completo

Solo ejecutar:

```bash
flutter analyze
```

cuando aplique alguno de estos casos:

1. El cambio toca `pubspec.yaml`.
2. El cambio modifica configuración global de Flutter.
3. El cambio afecta rutas, temas globales, providers globales, inicialización o navegación principal.
4. El cambio genera errores cruzados difíciles de aislar.
5. El usuario lo pide explícitamente.
6. El análisis enfocado no permite confirmar seguridad mínima del cambio.

## Si hay errores

Si el análisis enfocado reporta errores, el agente debe:

1. Corregir errores introducidos por el cambio actual.
2. Reejecutar análisis solo sobre los archivos editados y relacionados.
3. Ampliar el análisis únicamente si el error apunta a dependencias externas al archivo editado.
4. No intentar corregir errores antiguos o no relacionados sin autorización del usuario.

## Reporte obligatorio

Al finalizar, el agente debe reportar:

1. Archivos analizados.
2. Comando exacto ejecutado.
3. Resultado resumido.
4. Si NO ejecutó `flutter analyze` completo, explicar que se usó análisis enfocado por alcance del cambio.
5. Si no pudo ejecutarse ningún análisis, reportar:

```text
FLUTTER ANALYZE NOT EXECUTED
```

# REGLA OBLIGATORIA DE ALINEACIÓN DE DATOS Y NORMALIZACIÓN

Si el agente modifica, normaliza, renombra, migra o transforma cualquier dato utilizado por:

* Base de datos
* Backend PHP
* Flutter
* Workers
* Redis
* WebSockets
* Microservicios
* APIs
* DTOs
* Modelos
* Enums
* Estados
* Tipos de vehículo
* Tipos de servicio
* Roles
* Identificadores

DEBE verificar que todos los consumidores del dato sigan alineados.

## Regla principal

El agente NO puede asumir que una normalización es segura.

Antes de modificar un valor debe identificar:

1. Dónde se escribe.
2. Dónde se lee.
3. Dónde se filtra.
4. Dónde se compara.
5. Dónde se serializa.
6. Dónde se cachea.
7. Dónde se publica por WebSocket.
8. Dónde se consume por WebSocket.
9. Dónde se usa en Redis.
10. Dónde se usa en workers o cron jobs.

## Ejemplos críticos

### Tipos de servicio

Si se modifica:

```text
viaje
transporte
paquete
mensajeria
```

debe verificarse:

* creación de solicitud
* matching
* búsqueda de conductores
* filtros
* workers
* consultas SQL
* UI cliente
* UI conductor

### Tipos de vehículo

Si se modifica:

```text
moto
mototaxi
moto_taxi
carro
sedan
taxi
```

debe verificarse:

* persistencia
* matching
* filtros SQL
* búsqueda de solicitudes
* búsqueda de conductores
* Redis
* WebSocket

### Estados

Si se modifica:

```text
pendiente
buscando_conductor
aceptada
cancelada
finalizada
```

debe verificarse:

* backend
* workers
* frontend cliente
* frontend conductor
* realtime
* reportes
* métricas

## Regla de búsqueda obligatoria

Antes de cambiar un valor de negocio el agente debe localizar:

```text
Dónde se crea
Dónde se actualiza
Dónde se compara
Dónde se filtra
Dónde se consume
```

No basta con encontrar un único archivo.

## Prohibición

El agente NO puede:

* cambiar nombres de estados
* cambiar enums
* cambiar tipos
* cambiar normalizaciones
* cambiar mappings

sin revisar consumidores relacionados.

## Validación obligatoria

Si modifica una normalización o dato compartido, debe reportar:

```text
FUENTES VERIFICADAS

- Escritura:
- Lectura:
- Filtros:
- Matching:
- Redis:
- WebSocket:
- Workers:
- Frontend:
```

## Regla de seguridad

Si existe duda sobre si un dato legacy sigue siendo utilizado:

```text
NO ELIMINAR
NO RENOMBRAR
NO NORMALIZAR
```

hasta confirmar todos los consumidores.

## Casos de alto riesgo

Requieren revisión completa antes de modificar:

* tipo_servicio
* tipo_vehiculo
* estado
* empresa_id
* driver_id
* request_id
* trip_id
* user_id
* roles
* canales Redis
* eventos WebSocket
* claves de caché
* claves de métricas

## Regla final

Si el agente detecta una posible desalineación entre:

* Base de datos
* Backend
* Frontend
* Workers
* Redis
* WebSockets

debe corregir la causa raíz y NO aplicar parches temporales que oculten el problema.


## Regla de ahorro

El agente debe evitar análisis globales innecesarios.

El objetivo es validar el cambio actual sin gastar tokens, tiempo o créditos revisando archivos no relacionados.

