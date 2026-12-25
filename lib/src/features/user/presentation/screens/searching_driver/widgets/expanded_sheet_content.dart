import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:viax/src/theme/app_colors.dart';

import '../searching_driver_state.dart';

Color _sheetMutedTextColor(BuildContext context, {double alpha = 0.68}) {
  return Theme.of(context).colorScheme.onSurface.withValues(alpha: alpha);
}

Color _sheetPrimaryTint(
  BuildContext context, {
  double lightAlpha = 0.08,
  double darkAlpha = 0.16,
}) {
  final theme = Theme.of(context);
  return theme.colorScheme.primary.withValues(
    alpha: theme.brightness == Brightness.dark ? darkAlpha : lightAlpha,
  );
}

class ExpandedSheetContent extends StatelessWidget {
  final SearchingDriverState state;
  final String originLabel;
  final String destinationLabel;
  final String vehicleLabel;
  final String? priceLabel;
  final String paymentLabel;
  final VoidCallback? onAuthorizeExtension;
  final VoidCallback onCancel;
  final VoidCallback? onFareSelected;
  final VoidCallback? onReviewServices;

  const ExpandedSheetContent({
    super.key,
    required this.state,
    required this.originLabel,
    required this.destinationLabel,
    required this.vehicleLabel,
    required this.paymentLabel,
    this.onAuthorizeExtension,
    required this.onCancel,
    this.priceLabel,
    this.onFareSelected,
    this.onReviewServices,
  });

  @override
  Widget build(BuildContext context) {

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.flowState == SearchFlowState.searchingDriver) ...[
          _SearchMetrics(state: state),
          const SizedBox(height: 20),
        ],
        if (state.flowState == SearchFlowState.driverFound && state.visibleDriver != null) ...[
          _DriverPreviewCard(driver: state.visibleDriver!),
          const SizedBox(height: 16),
        ],
        _TripSummary(
          price: priceLabel,
          vehicle: vehicleLabel,
          payment: paymentLabel,
          company: state.currentCompany?.name.trim().isNotEmpty == true
              ? state.currentCompany!.name.trim()
              : state.searchMode == 'azar'
              ? 'Al azar'
              : null,
        ),
        const SizedBox(height: 24),
        _RouteDetail(origin: originLabel, destination: destinationLabel),
        const SizedBox(height: 24),
        if (state.flowState == SearchFlowState.selectingFare &&
            onFareSelected != null) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onFareSelected,
              child: const Text('Confirmar servicio'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (state.experience?.authorizationRequired == true && onAuthorizeExtension != null) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onAuthorizeExtension,
              child: const Text('Continuar buscando'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (state.noDriverTerminal && onReviewServices != null) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onReviewServices,
              child: const Text('Volver a elegir servicio'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: state.isCancelling ? null : onCancel,
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              side: BorderSide(
                color: Theme.of(context).colorScheme.error
                    .withValues(alpha: 0.30),
              ),
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text(
              state.isCancelling
                  ? 'Cancelando…'
                  : state.noDriverTerminal
                  ? 'Cerrar búsqueda'
                  : 'Cancelar solicitud',
            ),
          ),
        ),
      ],
    );
  }
}

class _SearchMetrics extends StatelessWidget {
  final SearchingDriverState state;

  const _SearchMetrics({required this.state});

  @override
  Widget build(BuildContext context) {
    final seconds = state.totalSecondsElapsed;
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    final experience = state.experience;
    final estimate = experience?.estimatedAssignmentAt;
    final showEstimate = estimate != null &&
        estimate > (experience?.serverNow ?? 0) &&
        (experience?.estimationConfidence == 'medium' ||
            experience?.estimationConfidence == 'high') &&
        (experience?.activeOffers ?? 0) == 0 &&
        (experience?.activeViewers ?? 0) == 0 &&
        experience?.phase != 'confirming_assignment' &&
        experience?.authorizationRequired != true;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (showEstimate)
          _MetricPill(
            icon: Icons.schedule_rounded,
            label: 'Asignación estimada · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(estimate * 1000)))}',
          ),
        if (state.experience?.radiusKm != null)
          _MetricPill(
            icon: Icons.radar_rounded,
            label: 'Radio · ${state.experience!.radiusKm!.toStringAsFixed(state.experience!.radiusKm! % 1 == 0 ? 0 : 1)} km',
          ),
        _MetricPill(icon: Icons.schedule_rounded, label: 'Tiempo · $minutes:$remainder'),
        if ((state.experience?.candidateCount ?? 0) > 0)
          _MetricPill(icon: Icons.people_outline_rounded,
            label: '${state.experience!.candidateCount} conductores disponibles'),
        if ((state.experience?.offersSent ?? 0) > 0)
          _MetricPill(icon: Icons.send_outlined, label: 'Solicitudes compartidas · ${state.experience!.offersSent}'),
        if ((state.experience?.offersViewed ?? 0) > 0)
          _MetricPill(icon: Icons.visibility_outlined, label: 'Solicitudes vistas · ${state.experience!.offersViewed}'),
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetricPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: colors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TripSummary extends StatelessWidget {
  final String? price;
  final String vehicle;
  final String payment;
  final String? company;

  const _TripSummary({
    required this.price,
    required this.vehicle,
    required this.payment,
    required this.company,
  });

  String _formatPrice(String value) {
    final match = RegExp(r'^\s*\$\s*(\d+)\s*$').firstMatch(value);
    final amount = match == null ? null : int.tryParse(match.group(1)!);
    if (amount == null) return value;
    return r'$' + NumberFormat.decimalPattern('es_CO').format(amount);
  }

  IconData get _vehicleIcon {
    switch (vehicle.toLowerCase().trim()) {
      case 'moto':
        return Icons.two_wheeler_rounded;
      case 'mototaxi':
        return Icons.electric_rickshaw_rounded;
      case 'taxi':
        return Icons.local_taxi_rounded;
      case 'carro':
      case 'auto':
        return Icons.directions_car_rounded;
      default:
        return Icons.directions_rounded;
    }
  }

  String get _paymentLabel {
    final value = payment.trim();
    switch (value.toLowerCase()) {
      case 'efectivo':
      case 'efectivo o tarjeta':
        return 'Efectivo';
      case 'tarjeta':
        return 'Tarjeta';
      default:
        return value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasPrice = price != null && price!.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          colors.onSurface.withValues(alpha: 0.025),
          colors.surface,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.onSurface.withValues(alpha: 0.10)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tarifa estimada',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.brightness == Brightness.dark
                            ? colors.primary
                            : AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasPrice ? _formatPrice(price!) : 'Por confirmar',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ExcludeSemantics(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    size: 20,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: colors.onSurface.withValues(alpha: 0.10)),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
              final service = _SummaryField(
                icon: _vehicleIcon,
                label: 'Servicio',
                value: vehicle,
              );
              final method = _SummaryField(
                icon: Icons.account_balance_wallet_outlined,
                label: 'Pago',
                value: _paymentLabel,
              );
              if (constraints.maxWidth < 260 || largeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [service, const SizedBox(height: 12), method],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: service),
                  const SizedBox(width: 12),
                  Expanded(child: method),
                ],
              );
            },
          ),
          if (company != null && company!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.apartment_outlined, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Empresa',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurface.withValues(alpha: 0.64),
                          letterSpacing: 0,
                        ),
                      ),
                      Text(
                        company!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryField extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SummaryField({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 20, color: colors.primary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurface.withValues(alpha: 0.64),
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _RouteDetail extends StatelessWidget {
  final String origin;
  final String destination;

  const _RouteDetail({required this.origin, required this.destination});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle(title: 'Ruta'),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.primary.withValues(alpha: 0.18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RouteStop(label: 'Origen', address: origin, connectToNext: true),
              _RouteStop(label: 'Destino', address: destination),
            ],
          ),
        ),
      ],
    );
  }
}

class _RouteStop extends StatelessWidget {
  final String label;
  final String address;
  final bool connectToNext;

  const _RouteStop({
    required this.label,
    required this.address,
    this.connectToNext = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.only(left: 32, bottom: connectToNext ? 16 : 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 20,
          child: ExcludeSemantics(
            child: Column(
              children: [
                Icon(
                  connectToNext
                      ? Icons.radio_button_checked_rounded
                      : Icons.location_on_rounded,
                  size: 20,
                  color: colors.primary,
                ),
                if (connectToNext) const Expanded(child: _RouteConnector()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteConnector extends StatefulWidget {
  const _RouteConnector();

  @override
  State<_RouteConnector> createState() => _RouteConnectorState();
}

class _RouteConnectorState extends State<_RouteConnector>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // La línea mantiene su forma cuando el sistema solicita reducir el movimiento.
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = _controller.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Center(
                child: SizedBox(
                  width: 2,
                  height: double.infinity,
                  child: ColoredBox(color: color.withValues(alpha: 0.32)),
                ),
              ),
            ),
            Align(
              alignment: Alignment(0, 2 * progress - 1),
              child: Opacity(
                opacity: math
                    .sin(math.pi * progress)
                    .clamp(0.0, 1.0)
                    .toDouble(),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DriverPreviewCard extends StatelessWidget {
  final DriverPreview driver;

  const _DriverPreviewCard({required this.driver});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _sheetPrimaryTint(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: colorScheme.primary.withValues(alpha: 0.14),
            backgroundImage: driver.photoUrl != null
                ? NetworkImage(driver.photoUrl!)
                : null,
            child: driver.photoUrl == null
                ? Icon(Icons.person_rounded, color: colorScheme.primary)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driver.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: Color(0xFFFFC857),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          driver.rating.toStringAsFixed(1),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _sheetMutedTextColor(context, alpha: 0.74),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 15,
                          color: _sheetMutedTextColor(context, alpha: 0.74),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${driver.etaMinutes} min',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _sheetMutedTextColor(context, alpha: 0.74),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
