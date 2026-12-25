import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import '../../../../../theme/app_colors.dart';
import '../../../domain/models/company_vehicle_models.dart';
import '../../../data/services/company_vehicle_service.dart';
import 'package:viax/src/features/company/presentation/widgets/company_logo.dart';

/// Panel desplazable con la información detallada de una empresa.
class CompanyDetailsSheet extends StatefulWidget {
  const CompanyDetailsSheet({
    super.key,
    required this.empresaId,
    required this.isDark,
  });

  final int empresaId;
  final bool isDark;

  @override
  State<CompanyDetailsSheet> createState() => _CompanyDetailsSheetState();
}

class _CompanyDetailsSheetState extends State<CompanyDetailsSheet> {
  CompanyDetails? _details;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final details = await CompanyVehicleService.getCompanyDetails(
        widget.empresaId,
      );
      if (mounted) {
        setState(() {
          _details = details;
          _isLoading = false;
          if (details == null) {
            _error = 'No se pudo cargar la información';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Error de conexión';
        });
      }
    }
  }

  Color get _text =>
      widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

  Color get _secondary =>
      widget.isDark ? AppColors.darkTextSecondary : const Color(0xFF595959);

  Color get _surface =>
      widget.isDark ? AppColors.darkSurface : AppColors.lightBackground;

  Color get _border =>
      widget.isDark ? AppColors.darkDivider : AppColors.lightDivider;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      snap: true,
      snapSizes: const [0.5, 0.8, 0.95],
      builder: (context, scrollController) {
        return Material(
          color: widget.isDark
              ? AppColors.darkBackground
              : AppColors.lightSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ListView(
            controller: scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              // El tirador forma parte del área desplazable para poder arrastrarlo.
              _buildDragHandle(),
              if (_isLoading)
                _buildLoading()
              else if (_error != null)
                _buildError()
              else if (_details != null)
                _buildContent(_details!),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDragHandle() {
    return Semantics(
      label: 'Panel de empresa',
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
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

  Widget _buildLoading() {
    return SizedBox(
      height: 180,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(
              color: AppColors.primary,
              strokeWidth: 2.5,
            ),
            const SizedBox(height: 16),
            Text(
              'Cargando información...',
              style: TextStyle(color: _secondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return SizedBox(
      height: 200,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 36,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: _text, fontWeight: FontWeight.w500),
            ),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _isLoading = true;
                  _error = null;
                });
                _loadDetails();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Reintentar'),
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(CompanyDetails details) {
    final description = details.descripcion?.trim();
    final hasContact = [
      details.municipio,
      details.departamento,
      details.telefono,
      details.email,
      details.website,
    ].any((value) => value != null && value.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(details),
        const SizedBox(height: 20),
        _buildStats(details),
        if (details.tiposVehiculo.isNotEmpty) ...[
          const SizedBox(height: 24),
          _buildSectionTitle('Flota disponible'),
          const SizedBox(height: 12),
          _buildFleetChips(details),
        ],
        if ((description != null && description.isNotEmpty) ||
            details.anioFundacion != null) ...[
          const SizedBox(height: 24),
          _buildSectionTitle('Acerca de'),
          const SizedBox(height: 10),
          if (description != null && description.isNotEmpty)
            Text(
              description,
              style:
                  Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: _secondary,
                    fontSize: 14,
                    height: 1.5,
                  ) ??
                  TextStyle(color: _secondary, fontSize: 14, height: 1.5),
            ),
          if (details.anioFundacion != null) ...[
            if (description != null && description.isNotEmpty)
              const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.calendar_today_rounded, size: 15, color: _secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Fundada en ${details.anioFundacion}',
                    style: TextStyle(color: _secondary, fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
        ],
        if (hasContact) ...[
          const SizedBox(height: 24),
          _buildSectionTitle('Contacto'),
          const SizedBox(height: 12),
          _buildContactSection(details),
        ],
      ],
    );
  }

  Widget _buildHeader(CompanyDetails details) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 68,
          height: 68,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: CompanyLogo(
            logoKey: details.logoUrl,
            nombreEmpresa: details.nombre,
            size: 60,
            fontSize: 24,
            backgroundColor: _surface,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text(
                    details.nombre,
                    style:
                        Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: _text,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ) ??
                        TextStyle(
                          color: _text,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  if (details.verificada)
                    const Tooltip(
                      message: 'Empresa verificada',
                      child: Icon(
                        Icons.verified_rounded,
                        color: AppColors.primary,
                        size: 21,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 5,
                runSpacing: 3,
                children: [
                  Icon(
                    details.calificacionPromedio == null
                        ? Icons.star_outline_rounded
                        : Icons.star_rounded,
                    color: details.calificacionPromedio == null
                        ? _secondary
                        : const Color(0xFFFFB300),
                    size: 18,
                  ),
                  Text(
                    details.calificacionPromedio?.toStringAsFixed(1) ??
                        'Sin calificación',
                    style: TextStyle(
                      color: _text,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (details.totalCalificaciones > 0)
                    Text(
                      '· ${details.totalCalificaciones} reseñas',
                      style: TextStyle(color: _secondary, fontSize: 13),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStats(CompanyDetails details) {
    final items = [
      (Icons.route_rounded, details.viajesCompletados.toString(), 'Viajes'),
      (
        Icons.people_alt_rounded,
        details.totalConductores.toString(),
        'Conductores',
      ),
      (
        Icons.star_rounded,
        details.calificacionPromedio?.toStringAsFixed(1) ?? '—',
        'Calificación',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final vertical =
            constraints.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(14) > 19;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Flex(
            direction: vertical ? Axis.vertical : Axis.horizontal,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  vertical
                      ? Divider(height: 16, color: _border)
                      : SizedBox(
                          height: 48,
                          child: VerticalDivider(width: 1, color: _border),
                        ),
                if (vertical)
                  _buildStatItem(items[i].$1, items[i].$2, items[i].$3, true)
                else
                  Expanded(
                    child: _buildStatItem(
                      items[i].$1,
                      items[i].$2,
                      items[i].$3,
                      false,
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatItem(
    IconData icon,
    String value,
    String label,
    bool vertical,
  ) {
    final content = Column(
      crossAxisAlignment: vertical
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _text,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: _secondary, fontSize: 12),
        ),
      ],
    );
    final symbol = Icon(
      icon,
      color: icon == Icons.star_rounded
          ? const Color(0xFFFFB300)
          : AppColors.primary,
      size: 22,
    );
    if (vertical) {
      return Row(
        children: [
          symbol,
          const SizedBox(width: 10),
          Expanded(child: content),
        ],
      );
    }
    return Column(children: [symbol, const SizedBox(height: 6), content]);
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style:
          Theme.of(context).textTheme.titleMedium?.copyWith(
            color: _text,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ) ??
          TextStyle(color: _text, fontSize: 18, fontWeight: FontWeight.w700),
    );
  }

  Widget _buildFleetChips(CompanyDetails details) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: details.tiposVehiculo.map((tipo) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _getVehicleIcon(tipo.nombre),
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  tipo.nombre,
                  style: TextStyle(
                    color: _text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildContactSection(CompanyDetails details) {
    final location = [
      if (details.municipio != null && details.municipio!.trim().isNotEmpty)
        details.municipio!.trim(),
      if (details.departamento != null &&
          details.departamento!.trim().isNotEmpty)
        details.departamento!.trim(),
    ].join(', ');
    final rows = [
      if (location.isNotEmpty)
        _contactRow(
          Icons.location_on_outlined,
          'Ubicación',
          location,
          _mapsUri(location),
        ),
      if (details.telefono != null && details.telefono!.trim().isNotEmpty)
        _contactRow(
          Icons.phone_outlined,
          'Teléfono',
          details.telefono!.trim(),
          Uri(scheme: 'tel', path: details.telefono!.trim()),
        ),
      if (details.email != null && details.email!.trim().isNotEmpty)
        _contactRow(
          Icons.mail_outline_rounded,
          'Correo',
          details.email!.trim(),
          Uri(scheme: 'mailto', path: details.email!.trim()),
        ),
      if (details.website != null && details.website!.trim().isNotEmpty)
        _contactRow(
          Icons.language_rounded,
          'Sitio web',
          details.website!.trim(),
          _websiteUri(details.website!.trim()),
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: _border),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _contactRow(IconData icon, String label, String value, Uri? uri) {
    return Material(
      color: _surface,
      child: InkWell(
        onTap: uri == null ? null : () => _openContact(uri),
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStatePropertyAll(
          widget.isDark ? AppColors.darkCard : AppColors.lightDivider,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 21),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(color: _secondary, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        color: _text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (uri != null)
                Icon(Icons.chevron_right_rounded, color: _secondary, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Uri _mapsUri(String location) => Uri.https(
    'www.google.com',
    '/maps/search/',
    {'api': '1', 'query': location},
  );

  Uri? _websiteUri(String value) {
    final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  Future<void> _openContact(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // El sistema puede no disponer de una aplicación para este enlace.
    }
    if (!mounted) return;
    GlobalOverlayMessage.showSnackBar(
      const SnackBar(content: Text('No se pudo abrir el contacto')),
    );
  }

  IconData _getVehicleIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('moto') && !lower.contains('carro')) {
      return Icons.two_wheeler_rounded;
    }
    if (lower.contains('taxi')) return Icons.local_taxi_rounded;
    if (lower.contains('auto') || lower.contains('carro')) {
      return Icons.directions_car_rounded;
    }
    return Icons.directions_transit_rounded;
  }
}
