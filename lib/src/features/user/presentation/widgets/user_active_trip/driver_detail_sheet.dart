import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:viax/src/global/services/rating_service.dart';

import '../../../../../core/utils/colombian_plate_utils.dart';
import '../../../../../theme/app_colors.dart';
import '../../../../conductor/services/document_upload_service.dart';

/// Panel de información y reseñas del conductor.
class DriverDetailSheet extends StatefulWidget {
  final Map<String, dynamic> conductor;
  final bool isDark;
  final ScrollController? scrollController;

  const DriverDetailSheet({
    super.key,
    required this.conductor,
    required this.isDark,
    this.scrollController,
  });

  @override
  State<DriverDetailSheet> createState() => _DriverDetailSheetState();
}

class _DriverDetailSheetState extends State<DriverDetailSheet> {
  List<Map<String, dynamic>> _reviews = [];
  bool _isLoading = true;

  Color get _surface =>
      widget.isDark ? AppColors.darkSurface : AppColors.lightSurface;
  Color get _inset =>
      widget.isDark ? AppColors.darkCard : AppColors.lightBackground;
  Color get _border =>
      widget.isDark ? AppColors.darkDivider : AppColors.lightDivider;
  Color get _text =>
      widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  Color get _secondaryText =>
      widget.isDark ? AppColors.darkTextSecondary : const Color(0xFF595959);

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  Future<void> _loadReviews() async {
    final id = widget.conductor['id'] ?? widget.conductor['id_conductor'];
    final idInt = id is int ? id : int.tryParse(id?.toString() ?? '');
    if (idInt == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final response = await RatingService.obtenerCalificaciones(
        usuarioId: idInt,
        tipoUsuario: 'conductor',
        limit: 10,
      );
      if (!mounted) return;
      setState(() {
        if (response['success'] == true) {
          _reviews = List<Map<String, dynamic>>.from(
            response['calificaciones'] ?? [],
          );
        }
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error al cargar las reseñas: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nombre = widget.conductor['nombre'] as String? ?? 'Conductor';
    final foto = widget.conductor['foto'] as String?;
    final calificacion =
        (widget.conductor['calificacion_promedio'] as num?)?.toDouble() ??
        (widget.conductor['calificacion'] as num?)?.toDouble() ??
        5.0;
    final vehiculo = widget.conductor['vehiculo'] as Map<String, dynamic>?;

    return _sheetSurface(
      child: ListView(
        controller: widget.scrollController,
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _buildHandle(),
          const SizedBox(height: 8),
          _buildProfile(nombre, foto, calificacion),
          const SizedBox(height: 20),
          _buildVehicleCard(vehiculo),
          const SizedBox(height: 24),
          _buildReviewsSection(),
        ],
      ),
    );
  }

  Widget _sheetSurface({required Widget child}) {
    return Material(
      color: _surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _buildHandle() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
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
    );
  }

  Widget _buildProfile(String nombre, String? foto, double calificacion) {
    return Row(
      children: [
        _buildAvatar(foto),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nombre,
                style: TextStyle(
                  color: _text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              _buildRating(calificacion),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar(String? foto) {
    const fallback = Icon(
      Icons.person_rounded,
      size: 32,
      color: AppColors.primary,
    );
    return Container(
      width: 68,
      height: 68,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      child: ClipOval(
        child: ColoredBox(
          color: _inset,
          child: foto != null && foto.isNotEmpty
              ? Image.network(
                  DocumentUploadService.getDocumentUrl(foto),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => fallback,
                )
              : fallback,
        ),
      ),
    );
  }

  Widget _buildRating(double rating) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _inset,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, color: AppColors.warning, size: 18),
          const SizedBox(width: 4),
          Text(
            rating.toStringAsFixed(1),
            style: TextStyle(color: _text, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleCard(Map<String, dynamic>? vehicle) {
    final name = "${vehicle?['marca'] ?? ''} ${vehicle?['modelo'] ?? ''}"
        .trim();
    final plate = ColombianPlateUtils.formatForDisplay(
      vehicle?['placa'] as String?,
      fallback: '',
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _inset,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Icon(
            _getVehicleIcon(vehicle?['tipo'] as String?),
            color: AppColors.primary,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Vehículo no especificado' : name,
                  style: TextStyle(
                    color: _text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (plate.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    plate,
                    style: TextStyle(
                      color: _secondaryText,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              'Reseñas de usuarios',
              style: TextStyle(
                color: _text,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_reviews.length > 3)
              TextButton(
                onPressed: _showAllReviews,
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                child: const Text('Ver todas'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          )
        else if (_reviews.isEmpty)
          _buildEmptyReviews()
        else
          ..._reviews.take(3).map(_buildReviewCard),
      ],
    );
  }

  Widget _buildEmptyReviews() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: _inset,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Icon(Icons.rate_review_outlined, color: _secondaryText, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Aún no hay reseñas',
              style: TextStyle(color: _secondaryText, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewCard(Map<String, dynamic> review) {
    final nombre = review['nombre_calificador']?.toString() ?? 'Usuario';
    final fecha = review['fecha_calificacion']?.toString() ?? '';
    final comentario = review['comentario'] as String? ?? '';
    final rating = (review['calificacion'] as num?)?.toDouble() ?? 5.0;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _inset,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                nombre,
                style: TextStyle(color: _text, fontWeight: FontWeight.w700),
              ),
              if (fecha.isNotEmpty)
                Text(
                  fecha.length >= 10 ? fecha.substring(0, 10) : fecha,
                  style: TextStyle(color: _secondaryText, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              5,
              (index) => Icon(
                index < rating
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: AppColors.warning,
                size: 16,
              ),
            ),
          ),
          if (comentario.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              comentario,
              style: TextStyle(
                color: _secondaryText,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showAllReviews() {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        snap: true,
        snapSizes: const [0.5, 0.85, 0.95],
        builder: (context, controller) => _sheetSurface(
          child: ListView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              _buildHandle(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Todas las reseñas (${_reviews.length})',
                      style: TextStyle(
                        color: _text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: _secondaryText),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ..._reviews.map(_buildReviewCard),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getVehicleIcon(String? tipo) {
    final type = (tipo ?? '').toLowerCase().trim();
    if (type == 'mototaxi') return Icons.electric_rickshaw_rounded;
    if (type.contains('moto')) return Icons.two_wheeler_rounded;
    return Icons.directions_car_filled_rounded;
  }
}
