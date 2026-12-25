# Comisiones entre conductor, empresa y plataforma

## Cálculo y registro

- Al finalizar un viaje se guardan en `viaje_resumen_tracking` el porcentaje y el valor de la comisión cobrada al conductor, su ganancia y la parte de administración. La ganancia del conductor es el precio final menos la comisión.
- Los campos históricos se llaman `comision_plataforma_*` y representan la comisión que el conductor debe a la empresa en este flujo. El cálculo de deuda usa primero el valor guardado y, si no existe un valor positivo, el porcentaje guardado sobre el precio final disponible.
- `CommissionDebt::summary` es la fuente común para ganancias, contexto de pago, reporte, confirmación y deudores de empresa. Solo cuenta viajes completados. Ordena los cargos y pagos por fecha, conserva los abonos parciales y descarta los sobrepagos al cerrar un saldo. La deuda nunca es negativa.
- El periodo de Hoy, Semana o Mes filtra el detalle de ganancias. La deuda actual se consulta por separado y no depende del periodo.

## Pago y responsabilidades

1. Con deuda positiva, el conductor ve «Pagar deuda». La empresa debe configurar su cuenta de transferencia para abrir el formulario. La app consulta de nuevo el saldo y la cuenta antes de abrirlo.
2. El conductor transfiere y adjunta un comprobante. El servidor valida la sesión, el saldo, el monto y la cuenta. Un reporte en revisión impide enviar otro.
3. La empresa aprueba el comprobante y después confirma el pago. Solo la confirmación registra el abono en `pagos_comision`. Un rechazo permite volver a enviar el comprobante.
4. Al confirmar, el servidor incrementa `empresas_transporte.saldo_pendiente` por el porcentaje `comision_admin_porcentaje` del monto aplicado y registra el cargo en `pagos_empresas`. La empresa reporta su pago a la plataforma mediante el flujo de pagos de empresa.

## Precauciones

- Un comprobante pendiente o aprobado todavía no es un abono. Conserva los viajes completados durante la revisión y el saldo de los pagos parciales.
- No reconstruyas la deuda sumando el historial visible del móvil. El historial puede estar limitado y contener otros ciclos.
- Cambios de cálculo requieren revisar el cierre de viajes, el reporte del conductor, la confirmación de empresa y las consultas de ganancias y deudores. No alteres comisiones históricas al cambiar la configuración actual.
