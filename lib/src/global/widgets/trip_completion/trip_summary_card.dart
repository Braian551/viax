import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';

/// Card con resumen del viaje completado.
///
/// Muestra origen, destino, distancia, duración y precio.
/// Reutilizable para conductor y cliente.
class TripSummaryCard extends StatelessWidget {
  final String origen;
  final String destino;
  final double distanciaKm;

  /// Duración en segundos (para formato flexible)
  final int duracionSegundos;

  /// Duración en minutos, usada cuando duracionSegundos es cero
  final int duracionMinutos;
  final double precio;
  final String? metodoPago;
  final Map<String, dynamic>? desglosePrecio;
  final bool mostrarPrecio;
  final String etiquetaTotal;
  final bool isDark;

  const TripSummaryCard({
    super.key,
    required this.origen,
    required this.destino,
    required this.distanciaKm,
    this.duracionSegundos = 0,
    this.duracionMinutos = 0,
    required this.precio,
    this.metodoPago,
    this.desglosePrecio,
    this.mostrarPrecio = true,
    this.etiquetaTotal = 'Total del viaje',
    required this.isDark,
  });

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
  }

  /// Formatea la duración en formato legible (seg/min/horas)
  String get _duracionFormateada {
    // Usar segundos si está disponible, sino convertir minutos a segundos
    final totalSeg = duracionSegundos > 0
        ? duracionSegundos
        : (duracionMinutos * 60);

    if (totalSeg < 60) {
      return '$totalSeg seg';
    } else if (totalSeg < 3600) {
      final min = totalSeg ~/ 60;
      final seg = totalSeg % 60;
      if (seg == 0) return '$min min';
      return '$min min $seg seg';
    } else {
      final hours = totalSeg ~/ 3600;
      final mins = (totalSeg % 3600) ~/ 60;
      if (mins == 0) return '${hours}h';
      return '${hours}h ${mins}m';
    }
  }

  Color get _textoPrincipal =>
      isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

  Color get _textoSecundario =>
      isDark ? AppColors.darkTextSecondary : const Color(0xFF595959);

  Color get _borde => isDark ? AppColors.darkDivider : AppColors.lightDivider;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.receipt_long_rounded,
                color: AppColors.primary,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Resumen del viaje',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
              ),
            ],
          ),
          if (mostrarPrecio) ...[const SizedBox(height: 16), _buildTotal()],
          const SizedBox(height: 20),
          _buildRouteSection(),
          const SizedBox(height: 16),
          Divider(height: 1, color: _borde),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildStatItem(
                  Icons.route_rounded,
                  '${distanciaKm.toStringAsFixed(1)} km',
                  'Distancia',
                ),
              ),
              Container(width: 1, height: 48, color: _borde),
              Expanded(
                child: _buildStatItem(
                  Icons.schedule_rounded,
                  _duracionFormateada,
                  'Duración',
                ),
              ),
            ],
          ),
          if (!mostrarPrecio && metodoPago != null) ...[
            const SizedBox(height: 12),
            _buildPaymentLabel(),
          ],
          if (mostrarPrecio &&
              desglosePrecio != null &&
              desglosePrecio!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(height: 1, color: _borde),
            const SizedBox(height: 16),
            _buildBreakdownCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildTotal() {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 10,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                etiquetaTotal,
                style: TextStyle(
                  color: _textoSecundario,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '\$${_formatCurrency(precio)}',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (metodoPago != null) _buildPaymentLabel(),
        ],
      ),
    );
  }

  Widget _buildPaymentLabel() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.payments_outlined,
            color: AppColors.primary,
            size: 18,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              metodoPago!,
              style: TextStyle(
                color: _textoPrincipal,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownCard() {
    final data = desglosePrecio!;
    final tarifaBase = _toDouble(data['tarifa_base']);
    final precioDistancia = _toDouble(data['precio_distancia']);
    final precioTiempo = _toDouble(data['precio_tiempo']);
    final descuentoDistancia = _toDouble(data['descuento_distancia_larga']);
    final recargoNocturno = _toDouble(data['recargo_nocturno']);
    final recargoHoraPico = _toDouble(data['recargo_hora_pico']);
    final recargoFestivo = _toDouble(data['recargo_festivo']);
    final recargoEspera = _toDouble(data['recargo_espera']);
    final totalRecargosBackend = _toDouble(data['total_recargos']);
    final subtotalSinRecargos = _toDouble(data['subtotal_sin_recargos']);
    final subtotalConDescuentoBackend = _toDouble(
      data['subtotal_con_descuento'],
    );
    final aplicoMinimo = data['aplico_tarifa_minima'] == true;
    final ajusteMinimoBackend = _toDouble(data['ajuste_tarifa_minima']);
    final precioRealBackend = _toDouble(data['precio_real']);
    final precioFinalBackend = _toDouble(data['precio_final']);
    final precioCongelado = data['precio_congelado'] == true;

    final totalRecargos = totalRecargosBackend > 0
        ? totalRecargosBackend
        : recargoNocturno + recargoHoraPico + recargoFestivo + recargoEspera;

    final subtotalBase = subtotalSinRecargos > 0
        ? subtotalSinRecargos
        : tarifaBase + precioDistancia + precioTiempo;

    final subtotalConDescuento = subtotalConDescuentoBackend > 0
        ? subtotalConDescuentoBackend
        : (subtotalBase - descuentoDistancia).clamp(0.0, double.infinity);

    final subtotalOperativo = subtotalConDescuento + totalRecargos;

    final ajusteTarifaMinima = ajusteMinimoBackend > 0
        ? ajusteMinimoBackend
        : (aplicoMinimo
              ? (precioRealBackend > 0
                    ? (precioRealBackend - subtotalOperativo).clamp(
                        0.0,
                        double.infinity,
                      )
                    : 0.0)
              : 0.0);

    final totalFinal = precioFinalBackend > 0 ? precioFinalBackend : precio;
    final subtotalOperativoCop = subtotalOperativo.round();
    final ajusteTarifaMinimaCop = ajusteTarifaMinima.round();
    final totalFinalCop = totalFinal.round();
    final subtotalComponentesCop = subtotalOperativoCop + ajusteTarifaMinimaCop;
    final ajustePrecioFinalCop = totalFinalCop - subtotalComponentesCop;

    final mostrarAjusteFinal = ajustePrecioFinalCop != 0;
    final etiquetaAjusteFinal = precioCongelado
        ? 'Ajuste por precio fijo'
        : (ajustePrecioFinalCop.abs() < 100
              ? 'Ajuste por redondeo'
              : 'Ajuste final');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Desglose del valor',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 10),
        _buildBreakdownRow('Tarifa base', tarifaBase),
        if (precioDistancia != 0)
          _buildBreakdownRow('Costo por distancia', precioDistancia),
        if (precioTiempo != 0)
          _buildBreakdownRow('Costo por tiempo', precioTiempo),
        if (descuentoDistancia > 0)
          _buildBreakdownRow(
            'Descuento por distancia larga',
            -descuentoDistancia,
          ),
        if (recargoNocturno > 0)
          _buildBreakdownRow('Recargo nocturno', recargoNocturno),
        if (recargoHoraPico > 0)
          _buildBreakdownRow('Recargo hora pico', recargoHoraPico),
        if (recargoFestivo > 0)
          _buildBreakdownRow('Recargo festivo', recargoFestivo),
        if (recargoEspera > 0)
          _buildBreakdownRow('Recargo por espera', recargoEspera),
        _buildBreakdownRow(
          'Subtotal',
          subtotalOperativoCop.toDouble(),
          isStrong: true,
        ),
        if (ajusteTarifaMinimaCop > 0)
          _buildBreakdownRow(
            'Ajuste por tarifa mínima',
            ajusteTarifaMinimaCop.toDouble(),
          ),
        if (mostrarAjusteFinal)
          _buildBreakdownRow(
            etiquetaAjusteFinal,
            ajustePrecioFinalCop.toDouble(),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Divider(color: _borde, height: 1),
        ),
        _buildBreakdownRow(
          'Total final',
          totalFinalCop.toDouble(),
          isStrong: true,
          isTotal: true,
        ),
      ],
    );
  }

  Widget _buildBreakdownRow(
    String label,
    double value, {
    bool isStrong = false,
    bool isTotal = false,
  }) {
    final amountText =
        (value < 0 ? '-\$' : '\$') + _formatCurrency(value.abs());

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: isTotal ? 20 : 13,
                color: isTotal
                    ? AppColors.primary
                    : (isStrong ? _textoPrincipal : _textoSecundario),
                fontWeight: isStrong ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amountText,
            style: TextStyle(
              fontSize: isTotal ? 20 : 13,
              color: isTotal ? AppColors.primary : _textoPrincipal,
              fontWeight: isStrong ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteSection() {
    return Column(
      children: [
        _buildAddress(Icons.location_on_outlined, 'Origen', origen),
        const SizedBox(height: 12),
        _buildAddress(Icons.flag_outlined, 'Destino', destino),
      ],
    );
  }

  Widget _buildAddress(IconData icon, String label, String address) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(color: _textoSecundario, fontSize: 12),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: TextStyle(
                  color: _textoPrincipal,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatItem(IconData icon, String value, String label) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primary, size: 19),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: _textoPrincipal,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              Text(
                label,
                style: TextStyle(color: _textoSecundario, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Formatea la moneda con separadores de miles
  String _formatCurrency(double amount) {
    return amount
        .toStringAsFixed(0)
        .replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }
}
