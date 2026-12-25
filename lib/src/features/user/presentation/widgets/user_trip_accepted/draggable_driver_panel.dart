import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../conductor/services/document_upload_service.dart';
import '../../../../../core/utils/colombian_plate_utils.dart';
import '../../../../../theme/app_colors.dart';
import 'user_trip_accepted_colors.dart';

/// Panel arrastrable con información del conductor.
///
/// Diseño moderno consistente con el estilo de la app.
/// Usa un panel deslizante con tres posiciones de ajuste.
class DraggableDriverPanel extends StatefulWidget {
  final Map<String, dynamic>? conductor;
  final double? conductorEtaMinutes;
  final double? conductorDistanceKm;
  final VoidCallback onCall;
  final VoidCallback onMessage;
  final VoidCallback? onProfileTap;
  final bool isDark;
  final int unreadCount;

  /// Notifica cambios en el tamaño del panel.
  /// Recibe el tamaño actual (0.0 - 1.0) del panel.
  final ValueChanged<double>? onSizeChanged;

  const DraggableDriverPanel({
    super.key,
    required this.conductor,
    required this.conductorEtaMinutes,
    required this.conductorDistanceKm,
    required this.onCall,
    required this.onMessage,
    this.onProfileTap,
    required this.isDark,
    this.unreadCount = 0,
    this.onSizeChanged,
  });

  @override
  State<DraggableDriverPanel> createState() => _DraggableDriverPanelState();
}

class _DraggableDriverPanelState extends State<DraggableDriverPanel> {
  final DraggableScrollableController _dragController =
      DraggableScrollableController();

  // Tamaños del panel (fracción de la pantalla)
  static const double _minSize = 0.18;
  static const double _midSize = 0.38;
  static const double _maxSize = 0.55;

  @override
  void initState() {
    super.initState();
    _dragController.addListener(_onDragUpdate);
  }

  @override
  void dispose() {
    _dragController.removeListener(_onDragUpdate);
    _dragController.dispose();
    super.dispose();
  }

  void _onDragUpdate() {
    if (_dragController.isAttached) {
      widget.onSizeChanged?.call(_dragController.size);
    }
  }

  /// Cambia el tamaño al tocar el tirador.
  void _handleTap() {
    if (!_dragController.isAttached) return;

    HapticFeedback.lightImpact();
    final current = _dragController.size;

    if (current < _midSize - 0.05) {
      _dragController.animateTo(
        _midSize,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else if (current < _maxSize - 0.05) {
      _dragController.animateTo(
        _maxSize,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _dragController.animateTo(
        _midSize,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.conductor == null) {
      return const SizedBox.shrink();
    }

    return DraggableScrollableSheet(
      controller: _dragController,
      initialChildSize: _midSize,
      minChildSize: _minSize,
      maxChildSize: _maxSize,
      snap: true,
      snapSizes: const [_minSize, _midSize, _maxSize],
      builder: (context, scrollController) {
        return _buildPanelContent(scrollController);
      },
    );
  }

  Widget _buildPanelContent(ScrollController scrollController) {
    final conductor = widget.conductor!;
    final nombre = conductor['nombre'] as String? ?? 'Conductor';
    final foto = conductor['foto'] as String?;
    final calificacion = (conductor['calificacion'] as num?)?.toDouble() ?? 4.5;
    final vehiculo = conductor['vehiculo'] as Map<String, dynamic>?;

    return Material(
      color: UserTripAcceptedColors.surface(widget.isDark),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: UserTripAcceptedColors.border(widget.isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        controller: scrollController,
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDragHandle(),
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                20 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                children: [
                  _buildDriverRow(nombre, foto, calificacion),
                  const SizedBox(height: 16),
                  Divider(
                    height: 1,
                    color: UserTripAcceptedColors.border(widget.isDark),
                  ),
                  if (vehiculo != null) ...[
                    const SizedBox(height: 16),
                    _buildVehicleCard(vehiculo),
                  ],
                  if (widget.conductorEtaMinutes != null ||
                      widget.conductorDistanceKm != null) ...[
                    const SizedBox(height: 12),
                    _buildEtaRow(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDragHandle() {
    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: widget.isDark
                  ? AppColors.darkTextHint
                  : const Color(0xFFBDBDBD),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDriverRow(String nombre, String? foto, double calificacion) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(16) > 21;
        final profile = _buildProfile(nombre, foto, calificacion);
        final actions = _buildActionButtons();
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              profile,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: profile),
            const SizedBox(width: 10),
            actions,
          ],
        );
      },
    );
  }

  Widget _buildProfile(String nombre, String? foto, double calificacion) {
    return InkWell(
      onTap: widget.onProfileTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onProfileTap!.call();
            },
      borderRadius: BorderRadius.circular(14),
      splashFactory: NoSplash.splashFactory,
      overlayColor: WidgetStatePropertyAll(
        UserTripAcceptedColors.secondarySurface(widget.isDark),
      ),
      child: Row(
        children: [
          _buildAvatar(foto),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        nombre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: UserTripAcceptedColors.text(widget.isDark),
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.onProfileTap != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: UserTripAcceptedColors.secondaryText(
                          widget.isDark,
                        ),
                        size: 18,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Color(0xFFFFB300),
                      size: 17,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      calificacion.toStringAsFixed(1),
                      style: TextStyle(
                        color: UserTripAcceptedColors.secondaryText(
                          widget.isDark,
                        ),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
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

  Widget _buildAvatar(String? foto) {
    Widget fallback() =>
        const Icon(Icons.person_rounded, color: AppColors.primary, size: 26);

    return Container(
      width: 50,
      height: 50,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      child: ClipOval(
        child: ColoredBox(
          color: UserTripAcceptedColors.secondarySurface(widget.isDark),
          child: foto != null && foto.isNotEmpty
              ? Image.network(
                  DocumentUploadService.getDocumentUrl(foto),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => fallback(),
                )
              : fallback(),
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildActionButton(
          icon: Icons.call_rounded,
          label: 'Llamar al conductor',
          filled: true,
          onTap: widget.onCall,
        ),
        const SizedBox(width: 8),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _buildActionButton(
              icon: Icons.chat_bubble_rounded,
              label: 'Abrir chat',
              filled: false,
              onTap: widget.onMessage,
            ),
            if (widget.unreadCount > 0)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFC62828),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: UserTripAcceptedColors.surface(widget.isDark),
                      width: 2,
                    ),
                  ),
                  child: Text(
                    widget.unreadCount > 9
                        ? '9+'
                        : widget.unreadCount.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required bool filled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: filled
          ? AppColors.primary
          : UserTripAcceptedColors.secondarySurface(widget.isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: filled
            ? BorderSide.none
            : BorderSide(color: UserTripAcceptedColors.border(widget.isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: label,
        onPressed: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll(
            filled
                ? AppColors.primary
                : UserTripAcceptedColors.border(widget.isDark),
          ),
        ),
        icon: Icon(
          icon,
          color: filled ? Colors.white : AppColors.primary,
          size: 22,
        ),
      ),
    );
  }

  Widget _buildVehicleCard(Map<String, dynamic> vehiculo) {
    final marca = vehiculo['marca'] as String? ?? '';
    final modelo = vehiculo['modelo'] as String? ?? '';
    final color = vehiculo['color'] as String? ?? '';
    final placa = ColombianPlateUtils.formatForDisplay(
      vehiculo['placa'] as String?,
    );
    final tipo = (vehiculo['tipo'] as String? ?? 'auto').toLowerCase().trim();
    final icon = tipo == 'mototaxi'
        ? Icons.electric_rickshaw_rounded
        : tipo.contains('moto')
        ? Icons.two_wheeler_rounded
        : Icons.directions_car_filled_rounded;
    final nombre = ('$marca $modelo').trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UserTripAcceptedColors.secondarySurface(widget.isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: UserTripAcceptedColors.border(widget.isDark)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 300 ||
              MediaQuery.textScalerOf(context).scale(14) > 19;
          final info = Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre.isEmpty ? 'Vehículo' : nombre,
                      style: TextStyle(
                        color: UserTripAcceptedColors.text(widget.isDark),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (color.isNotEmpty)
                      Text(
                        color,
                        style: TextStyle(
                          color: UserTripAcceptedColors.secondaryText(
                            widget.isDark,
                          ),
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
          final plate = _buildPlate(placa);
          return stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [info, const SizedBox(height: 8), plate],
                )
              : Row(
                  children: [
                    Expanded(child: info),
                    const SizedBox(width: 10),
                    plate,
                  ],
                );
        },
      ),
    );
  }

  Widget _buildPlate(String placa) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: UserTripAcceptedColors.surface(widget.isDark),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: UserTripAcceptedColors.border(widget.isDark)),
      ),
      child: Text(
        placa,
        style: TextStyle(
          color: UserTripAcceptedColors.text(widget.isDark),
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Widget _buildEtaRow() {
    final items = [
      if (widget.conductorEtaMinutes != null)
        _buildEtaStat(
          Icons.access_time_rounded,
          widget.conductorEtaMinutes!.round().toString(),
          'min',
          'Llegada',
        ),
      if (widget.conductorDistanceKm != null)
        _buildEtaStat(
          Icons.route_rounded,
          widget.conductorDistanceKm!.toStringAsFixed(1),
          'km',
          'Distancia',
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: UserTripAcceptedColors.secondarySurface(widget.isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: UserTripAcceptedColors.border(widget.isDark)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(14) > 19;
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  stacked
                      ? Divider(
                          height: 16,
                          color: UserTripAcceptedColors.border(widget.isDark),
                        )
                      : SizedBox(
                          height: 36,
                          child: VerticalDivider(
                            width: 16,
                            color: UserTripAcceptedColors.border(widget.isDark),
                          ),
                        ),
                if (stacked) items[i] else Expanded(child: items[i]),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildEtaStat(IconData icon, String value, String unit, String label) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$value $unit',
                style: TextStyle(
                  color: UserTripAcceptedColors.text(widget.isDark),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  color: UserTripAcceptedColors.secondaryText(widget.isDark),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
