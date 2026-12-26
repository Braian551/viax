import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:viax/src/features/conductor/services/document_upload_service.dart';

/// Panel del pasajero con niveles contraído, intermedio y expandido.
class PassengerTripPanel extends StatefulWidget {
  final String status;
  final int etaMinutes;
  final double remainingKm;
  final double progress;
  final String destination;
  final Map<String, dynamic>? driver;
  final double? traveledKm;
  final int elapsedSeconds;
  final DateTime? startTime;
  final double? price;
  final int tripId;
  final VoidCallback? onDriver;
  final VoidCallback onChat;
  final VoidCallback onSafety;
  final VoidCallback onShare;
  final VoidCallback onHelp;
  final ValueChanged<double> onExtentChanged;

  const PassengerTripPanel({
    super.key,
    required this.status,
    required this.etaMinutes,
    required this.remainingKm,
    required this.progress,
    required this.destination,
    required this.driver,
    required this.traveledKm,
    required this.elapsedSeconds,
    required this.startTime,
    required this.price,
    required this.tripId,
    required this.onDriver,
    required this.onChat,
    required this.onSafety,
    required this.onShare,
    required this.onHelp,
    required this.onExtentChanged,
  });

  @override
  State<PassengerTripPanel> createState() => _PassengerTripPanelState();
}

class _PassengerTripPanelState extends State<PassengerTripPanel> {
  final _controller = DraggableScrollableController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onExtentChanged);
  }

  void _onExtentChanged() {
    if (!_controller.isAttached) return;
    widget.onExtentChanged(_controller.size);
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onExtentChanged);
    _controller.dispose();
    super.dispose();
  }

  void _goTo(double extent) {
    if (!_controller.isAttached) return;
    _controller.animateTo(
      extent,
      duration: MediaQuery.disableAnimationsOf(context)
          ? const Duration(milliseconds: 1)
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  String _duration(int seconds) {
    if (seconds < 60) return 'Menos de 1 min';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return hours > 0 ? '$hours h $minutes min' : '$minutes min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final safeBottom = MediaQuery.paddingOf(context).bottom;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = math.max(1.0, constraints.maxHeight);
        final textHeight = MediaQuery.textScalerOf(context).scale(16);
        final minSize = ((54 + textHeight * 1.7 + safeBottom) / height)
            .clamp(0.13, 0.48)
            .toDouble();
        final middle = math.max(0.42, minSize + 0.14);
        final maxSize = math
            .max(0.90, middle + 0.10)
            .clamp(0.0, 0.98)
            .toDouble();
        final extent = _controller.isAttached ? _controller.size : middle;
        final details = ((extent - minSize) / (middle - minSize)).clamp(
          0.0,
          1.0,
        );
        final expanded = ((extent - middle) / (maxSize - middle)).clamp(
          0.0,
          1.0,
        );
        final driver = widget.driver;
        final vehicle = driver?['vehiculo'];
        final vehicleData = vehicle is Map ? vehicle : const {};
        final vehicleName = [vehicleData['marca'], vehicleData['modelo']]
            .whereType<String>()
            .where((value) => value.trim().isNotEmpty)
            .join(' ');
        final plate = vehicleData['placa']?.toString();
        final photo = driver?['foto']?.toString();
        final name = driver?['nombre']?.toString() ?? 'Tu conductor';
        final rating =
            driver?['calificacion_promedio'] ?? driver?['calificacion'];

        Widget reveal(double factor, Widget child) => ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: factor,
            child: ExcludeSemantics(
              excluding: factor < 0.95,
              child: IgnorePointer(ignoring: factor < 0.95, child: child),
            ),
          ),
        );

        Widget line(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: colors.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        );

        return DraggableScrollableSheet(
          initialChildSize: middle,
          minChildSize: minSize,
          maxChildSize: maxSize,
          snap: true,
          snapSizes: [middle],
          snapAnimationDuration: MediaQuery.disableAnimationsOf(context)
              ? const Duration(milliseconds: 1)
              : const Duration(milliseconds: 260),
          shouldCloseOnMinExtent: false,
          builder: (context, scrollController) => Material(
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              side: BorderSide(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              controller: scrollController,
              physics: const ClampingScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  0,
                  20,
                  math.max(12, safeBottom),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      button: true,
                      label: 'Cambiar altura del panel',
                      child: InkWell(
                        onTap: () => _goTo(
                          extent < middle - 0.02
                              ? middle
                              : extent < maxSize - 0.02
                              ? maxSize
                              : minSize,
                        ),
                        child: SizedBox(
                          height: 48,
                          child: Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              decoration: BoxDecoration(
                                color: colors.outline,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            widget.etaMinutes > 0
                                ? widget.etaMinutes.toString() +
                                      ' min restantes'
                                : 'Calculando llegada',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            widget.status,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    reveal(
                      details,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.remainingKm > 0
                                      ? widget.remainingKm.toStringAsFixed(1) +
                                            ' km restantes'
                                      : 'Distancia por calcular',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Text(
                                (widget.progress.clamp(0.0, 1.0) * 100)
                                        .round()
                                        .toString() +
                                    '%',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: widget.progress.clamp(0.0, 1.0)),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 240),
                            builder: (context, value, child) =>
                                LinearProgressIndicator(
                                  value: value,
                                  minHeight: 4,
                                  borderRadius: BorderRadius.circular(4),
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  color: colors.primary,
                                ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.flag_outlined,
                                color: colors.primary,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  widget.destination,
                                  style: theme.textTheme.bodyLarge,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: widget.onDriver,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor:
                                        colors.surfaceContainerHighest,
                                    child: photo == null || photo.isEmpty
                                        ? Icon(
                                            Icons.person_rounded,
                                            color: colors.onSurfaceVariant,
                                          )
                                        : ClipOval(
                                            child: Image.network(
                                              DocumentUploadService.getDocumentUrl(
                                                photo,
                                              ),
                                              width: 48,
                                              height: 48,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Icon(
                                                    Icons.person_rounded,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        if (rating is num && rating > 0)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.star_rounded,
                                                size: 16,
                                                color: colors.primary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                rating.toStringAsFixed(1),
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            ],
                                          ),
                                        if (vehicleName.isNotEmpty ||
                                            (plate != null && plate.isNotEmpty))
                                          Text(
                                            [
                                              if (vehicleName.isNotEmpty)
                                                vehicleName,
                                              if (plate != null &&
                                                  plate.isNotEmpty)
                                                plate,
                                            ].join(' · '),
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (widget.onDriver != null)
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  IconButton(
                                    tooltip: 'Mensaje al conductor',
                                    onPressed: widget.onChat,
                                    icon: Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      color: colors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 4,
                            children: [
                              TextButton.icon(
                                onPressed: widget.onSafety,
                                icon: const Icon(Icons.shield_outlined),
                                label: const Text('Seguridad'),
                              ),
                              TextButton.icon(
                                onPressed: widget.onShare,
                                icon: const Icon(Icons.share_outlined),
                                label: const Text('Compartir'),
                              ),
                              TextButton.icon(
                                onPressed: widget.onHelp,
                                icon: const Icon(Icons.support_agent_rounded),
                                label: const Text('Ayuda'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    reveal(
                      expanded,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(height: 24),
                          Text(
                            'Detalles del viaje',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (rating is num && rating > 0)
                            line(
                              Icons.star_outline_rounded,
                              'Calificación del conductor',
                              rating.toStringAsFixed(1),
                            ),
                          if (vehicleName.isNotEmpty)
                            line(
                              Icons.directions_car_outlined,
                              'Vehículo',
                              vehicleName,
                            ),
                          if (plate != null && plate.isNotEmpty)
                            line(Icons.pin_outlined, 'Placa', plate),
                          line(
                            Icons.flag_outlined,
                            'Destino',
                            widget.destination,
                          ),
                          if (widget.traveledKm != null)
                            line(
                              Icons.route_rounded,
                              'Distancia recorrida',
                              widget.traveledKm!.toStringAsFixed(1) + ' km',
                            ),
                          if (widget.remainingKm > 0)
                            line(
                              Icons.route_outlined,
                              'Distancia restante',
                              widget.remainingKm.toStringAsFixed(1) + ' km',
                            ),
                          if (widget.elapsedSeconds > 0)
                            line(
                              Icons.schedule_rounded,
                              'Tiempo transcurrido',
                              _duration(widget.elapsedSeconds),
                            ),
                          if (widget.startTime != null)
                            line(
                              Icons.access_time_rounded,
                              'Hora de inicio',
                              MaterialLocalizations.of(context).formatTimeOfDay(
                                TimeOfDay.fromDateTime(widget.startTime!),
                              ),
                            ),
                          if (widget.price != null && widget.price! > 0)
                            line(
                              Icons.payments_outlined,
                              'Precio del viaje',
                              r'$' + widget.price!.toStringAsFixed(0),
                            ),
                          line(
                            Icons.confirmation_number_outlined,
                            'Viaje',
                            '#' + widget.tripId.toString(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
