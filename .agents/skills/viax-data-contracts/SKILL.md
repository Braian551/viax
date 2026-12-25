---
name: viax-data-contracts
description: "Revisa alineación y normalización de datos compartidos de VIAX entre PHP, Flutter, SQL, Redis, WebSocket, workers y microservicios."
---

# viax-data-contracts

## Antes de cambiar datos

Localiza creación y actualización, lecturas, filtros, comparaciones, serialización, caché, publicación y consumo de eventos, claves Redis, workers y cron. Revisa solo los consumidores que correspondan al dato.

## Valores de alto riesgo

- Tipos de servicio como §viaje§, §transporte§, §paquete§ y §mensajeria§.
- Tipos de vehículo como §moto§, §mototaxi§, §moto_taxi§, §carro§, §sedan§ y §taxi§.
- Estados como §pendiente§, §buscando_conductor§, §aceptada§, §cancelada§ y §finalizada§.
- Identificadores §empresa_id§, §driver_id§, §request_id§, §trip_id§ y §user_id§, roles, canales, eventos, claves de caché y métricas.

En cambios de servicio, revisa creación, matching, búsquedas, filtros SQL, workers y UI de cliente y conductor. En estados, revisa también realtime, reportes y métricas. En vehículos, revisa persistencia y búsqueda de solicitudes y conductores.

## Seguridad de migración

No renombres, elimines o normalices valores legacy mientras existan consumidores sin verificar. Corrige la causa de una desalineación y conserva compatibilidad cuando sea necesaria.

## Skills compañeras

Carga [viax-backend](../viax-backend/SKILL.md), [viax-mobile](../viax-mobile/SKILL.md), [viax-services](../viax-services/SKILL.md) o [viax-web](../viax-web/SKILL.md) según los consumidores encontrados. Al cerrar, informa las fuentes verificadas de escritura, lectura, filtros, matching, Redis, WebSocket, workers y frontend que apliquen.

## Comisiones y deuda

Consulta la [regla de comisiones](references/comisiones.md) al modificar viajes,
cobros, pagos o saldos entre conductor, empresa y plataforma.
