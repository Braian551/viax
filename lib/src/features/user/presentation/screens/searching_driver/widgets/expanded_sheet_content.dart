import 'package:flutter/material.dart';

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
  final List<String> serviceFeatures;
  final VoidCallback onCancel;
  final VoidCallback? onFareSelected;

  const ExpandedSheetContent({
    super.key,
    required this.state,
    required this.originLabel,
    required this.destinationLabel,
    required this.vehicleLabel,
    required this.paymentLabel,
    required this.serviceFeatures,
    required this.onCancel,
    this.priceLabel,
    this.onFareSelected,
  });

  @override
  Widget build(BuildContext context) {
    // Omitir las etiquetas generales del servicio y conservar las específicas.
    const generalFeatures = {
      'seguimiento en tiempo real',
      'asignacion continua',
      'asignación continua',
      'asignacion prioritaria',
      'asignación prioritaria',
      'cobertura ampliada',
    };
    final additionalFeatures = serviceFeatures
        .map((feature) => feature.trim())
        .where(
          (feature) =>
              feature.isNotEmpty &&
              !generalFeatures.contains(feature.toLowerCase()),
        )
        .toSet()
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.visibleDriver != null) ...[
          _DriverPreviewCard(driver: state.visibleDriver!),
          const SizedBox(height: 16),
        ],
        _TripSummary(
          price: priceLabel,
          vehicle: vehicleLabel,
          payment: paymentLabel,
        ),
        const SizedBox(height: 20),
        _RouteDetail(origin: originLabel, destination: destinationLabel),
        if (additionalFeatures.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Incluye',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            additionalFeatures.join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 16),
        if (state.flowState == SearchFlowState.selectingFare &&
            onFareSelected != null) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onFareSelected,
              child: const Text('Confirmar servicio'),
            ),
          ),
          const SizedBox(height: 4),
        ],
        Center(
          child: TextButton.icon(
            onPressed: state.isCancelling ? null : onCancel,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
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

class _TripSummary extends StatelessWidget {
  final String? price;
  final String vehicle;
  final String payment;

  const _TripSummary({
    required this.price,
    required this.vehicle,
    required this.payment,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasPrice = price != null && price!.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _sheetPrimaryTint(context, lightAlpha: 0.06, darkAlpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasPrice) ...[
            Text(
              'Tarifa estimada',
              style: theme.textTheme.labelMedium?.copyWith(
                color: _sheetMutedTextColor(context),
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            hasPrice ? price! : vehicle,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            hasPrice ? '$vehicle · $payment' : payment,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: _sheetMutedTextColor(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteDetail extends StatelessWidget {
  final String origin;
  final String destination;

  const _RouteDetail({required this.origin, required this.destination});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ruta',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        _RouteStop(label: origin, isDestination: false),
        const SizedBox(height: 12),
        _RouteStop(label: destination, isDestination: true),
      ],
    );
  }
}

class _RouteStop extends StatelessWidget {
  final String label;
  final bool isDestination;

  const _RouteStop({required this.label, required this.isDestination});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            isDestination
                ? Icons.location_on_rounded
                : Icons.trip_origin_rounded,
            size: 18,
            color: colors.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w500,
              height: 1.3,
            ),
          ),
        ),
      ],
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
