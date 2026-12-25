
import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../theme/app_colors.dart';
import '../../providers/conductor_profile_provider.dart';
import '../../models/conductor_profile_model.dart';
import 'vehicle_only_registration_screen.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/routes/route_names.dart';
import '../../../profile/presentation/screens/edit_profile_screen.dart';
import 'package:viax/src/features/company/presentation/widgets/company_logo.dart';
import 'package:viax/src/core/utils/colombian_plate_utils.dart';
import '../widgets/search_photo_consent_tile.dart';

class ConductorProfileScreen extends StatefulWidget {
  final int conductorId;
  final Map<String, dynamic>? conductorUser;
  final bool showBackButton;

  const ConductorProfileScreen({
    super.key,
    required this.conductorId,
    this.conductorUser,
    this.showBackButton = true,
  });

  @override
  State<ConductorProfileScreen> createState() => _ConductorProfileScreenState();
}

class _ConductorProfileScreenState extends State<ConductorProfileScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  Map<String, dynamic>? _conductorUser;
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();
    _conductorUser = widget.conductorUser;
    
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<ConductorProfileProvider>(
        context,
        listen: false,
      );
      provider.loadProfile(widget.conductorId).then((_) {
        final empresaId = widget.conductorUser?['empresa_id'];
        if (empresaId != null) {
          provider.loadCompanyInfo(int.parse(empresaId.toString()));
        }
      });
      _animationController.forward();
    });
  }

  Future<void> _editProfile() async {
    if (_conductorUser == null) return;

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfileScreen(),
        settings: RouteSettings(
          arguments: {
            'userId': widget.conductorId,
            'nombre': _conductorUser!['nombre'],
            'apellido': _conductorUser!['apellido'],
            'email': _conductorUser!['email'],
            'telefono': _conductorUser!['telefono'],
            'foto_perfil': _conductorUser!['foto_perfil'],
          },
        ),
      ),
    );

    if (result == true) {
      // Recargar datos del usuario
      final updatedSession = await UserService.getSavedSession();
      if (updatedSession != null && mounted) {
        setState(() {
          _conductorUser = updatedSession;
        });
        GlobalOverlayMessage.showSnackBar(
          const SnackBar(
            content: Text('Perfil actualizado'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.lightBackground,
      body: Consumer<ConductorProfileProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return _buildShimmerLoading(isDark);
          }

          final profile = provider.profile;
          if (profile == null) {
            return _buildErrorView(provider, isDark);
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildSliverAppBar(isDark, profile),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (profile.aprobado && profile.estadoVerificacion == VerificationStatus.aprobado)
                        _buildApprovedContent(profile, isDark)
                      else
                        _buildVerificationContent(profile, isDark),

                      const SearchPhotoConsentTile(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSliverAppBar(bool isDark, ConductorProfileModel profile) {
    final name = _conductorUser?['nombre'] ?? 'Conductor';
    final lastName = _conductorUser?['apellido'] ?? '';
    final fullName = '$name $lastName'.trim();
    // Usar la calificación del perfil recibido del servidor.
    final rating = profile.calificacionPromedio;
    // Priorizar la foto del perfil recibido del servidor.
    final photoUrlStr = profile.fotoPerfil ?? _conductorUser?['foto_perfil'];
    final photoUrl = photoUrlStr != null ? UserService.getR2ImageUrl(photoUrlStr) : null;
  
    // Usar los datos del proveedor.
    final trips = profile.viajes;
    final registrationDate = profile.fechaRegistro ?? 
        (_conductorUser?['fecha_registro'] != null 
            ? DateTime.tryParse(_conductorUser!['fecha_registro']) 
            : null);

    // Calcular tiempo en la plataforma
    String timeOnPlatform = '0 días';
    String timeLabel = 'Tiempo';
    
    if (registrationDate != null) {
      try {
        final now = DateTime.now();
        final difference = now.difference(registrationDate);
        final days = difference.inDays;
        
        if (days < 30) {
          timeOnPlatform = '$days';
          timeLabel = 'Días';
        } else if (days < 365) {
          final months = (days / 30).floor();
          timeOnPlatform = '$months';
          timeLabel = months == 1 ? 'Mes' : 'Meses';
        } else {
          final years = (days / 365).toStringAsFixed(1);
          timeOnPlatform = years;
          timeLabel = 'Años';
        }
      } catch (e) {
        debugPrint('Error parsing date: $e');
      }
    }
    
    return SliverAppBar(
      expandedHeight: 340.0,
      floating: false,
      pinned: true,
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.primary,
      elevation: 0,
      leading: widget.showBackButton
          ? IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
              ),
              onPressed: () => Navigator.pop(context),
            )
          : null,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
            ),
            onPressed: _editProfile,
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.primaryDark),
            
            // Información del perfil
            SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 20),
                  // Foto de perfil
                  Hero(
                    tag: 'profile_avatar',
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: CircleAvatar(
                        radius: 45,
                        backgroundColor: Colors.white,
                        backgroundImage: photoUrl != null 
                            ? NetworkImage(photoUrl) 
                            : null,
                        child: photoUrl == null 
                            ? Text(
                                name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'C',
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Nombre
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      fullName.isNotEmpty ? fullName : name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Indicador de calificación
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, color: Color(0xFFFFD700), size: 18),
                        const SizedBox(width: 4),
                        Text(
                          '$rating',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _getDriverLevel(rating),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Estadísticas
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildStatItem('Viajes', '$trips'),
                      _buildVerticalDivider(),
                      _buildStatItem(timeLabel, timeOnPlatform),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerticalDivider() {
    return Container(
      height: 24,
      width: 1,
      color: Colors.white.withValues(alpha: 0.3),
      margin: const EdgeInsets.symmetric(horizontal: 20),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.8),
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  /// Determina el nivel del conductor según su calificación.
  String _getDriverLevel(double rating) {
    if (rating >= 4.8) return 'Nivel Diamante';
    if (rating >= 4.5) return 'Nivel Oro';
    if (rating >= 4.0) return 'Nivel Plata';
    if (rating >= 3.5) return 'Nivel Bronce';
    return 'Nuevo';
  }

  Widget _buildApprovedContent(ConductorProfileModel profile, bool isDark) {
    return Column(
      children: [
        _buildSectionTitle('Información del Vehículo', isDark),
        const SizedBox(height: 12),
        _buildVehicleCard(profile, isDark),
        
        const SizedBox(height: 24),
        _buildSectionTitle('Documentos', isDark),
        const SizedBox(height: 12),
        _buildDocumentsList(profile, isDark),
      ],
    );
  }

  Widget _buildVerificationContent(ConductorProfileModel profile, bool isDark) {
    final issues = List.generate(3, (_) => <String>[]);
    // Agrupar los pendientes del servidor según el formulario que permite corregirlos.
    for (final item in [
      ...profile.documentosPendientes,
      ...profile.documentosRechazados,
    ]) {
      final text = item.trim();
      if (text.isEmpty) continue;
      final group = _verificationGroup(text);
      if (!issues[group].contains(text)) issues[group].add(text);
    }

    final steps = [
      (
        title: 'Datos del vehículo',
        icon: Icons.directions_car_rounded,
        complete: profile.vehiculo?.isBasicComplete == true && issues[0].isEmpty,
        description: 'Revisa la placa, marca, modelo, año, color y foto del vehículo.',
        action: 'Abrir datos del vehículo',
        onTap: () => _editVehicle(profile.vehiculo),
      ),
      (
        title: 'Licencia de conducción',
        icon: Icons.badge_rounded,
        complete: profile.licencia?.isComplete == true && issues[1].isEmpty,
        description: 'Ingresa los datos de tu licencia vigente y adjunta su archivo.',
        action: 'Abrir licencia',
        onTap: () => _editLicense(profile.licencia),
      ),
      (
        title: 'Documentos del vehículo',
        icon: Icons.folder_rounded,
        complete: profile.vehiculo?.isDocumentsComplete == true && issues[2].isEmpty,
        description: 'Revisa los números, vencimientos y archivos de SOAT, tecnomecánica y tarjeta de propiedad.',
        action: 'Abrir documentos',
        onTap: () => _editVehicle(profile.vehiculo, initialStep: 2),
      ),
    ];
    final completed = steps.where((step) => step.complete).length;
    final firstPending = steps.indexWhere((step) => !step.complete);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildVerificationStatusCard(profile, isDark),
        if (profile.motivoRechazo?.trim().isNotEmpty == true &&
            profile.estadoVerificacion != VerificationStatus.aprobado &&
            profile.estadoVerificacion != VerificationStatus.rechazado) ...[
          const SizedBox(height: 16),
          Text('Motivo de la última revisión: ' + profile.motivoRechazo!.trim()),
        ],
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Activación de cuenta',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Semantics(
                label: 'Pasos completados',
                value: '$completed de ${steps.length}',
                child: ExcludeSemantics(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        AppColors.primary.withValues(alpha: 0.12),
                        isDark ? AppColors.darkCard : AppColors.lightCard,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$completed de ${steps.length} completados',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: isDark ? AppColors.primaryLight : AppColors.primaryDark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Cada tramo representa una sección y refleja su estado real.
        ExcludeSemantics(
          child: Row(
            children: [
              for (var index = 0; index < steps.length; index++) ...[
                if (index > 0) const SizedBox(width: 6),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: steps[index].complete
                          ? (isDark ? AppColors.primaryLight : AppColors.primaryDark)
                          : (isDark ? AppColors.darkDivider : AppColors.lightDivider),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const SizedBox(height: 8),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Material(
          color: isDark ? AppColors.darkCard : AppColors.lightCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < steps.length; index++) ...[
                _buildVerificationStep(
                  title: steps[index].title,
                  icon: steps[index].icon,
                  isCompleted: steps[index].complete,
                  isDark: isDark,
                  initiallyExpanded: index == firstPending,
                  issues: issues[index],
                  description: steps[index].description,
                  action: steps[index].action,
                  onTap: steps[index].onTap,
                ),
                if (index < steps.length - 1)
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
                  ),
              ],
            ],
          ),
        ),
        if (profile.isProfileComplete &&
            !profile.hasPendingDocuments &&
            !profile.hasRejectedDocuments &&
            !profile.aprobado &&
            profile.estadoVerificacion != VerificationStatus.enRevision) ...[
          const SizedBox(height: 24),
          Text(
            'Cuando tus datos estén listos, envíalos para que tu empresa o un administrador los revise.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          _buildSubmitButton(profile, isDark),
        ],
      ],
    );
  }

  int _verificationGroup(String label) {
    final normalized = label.toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (normalized.contains('licencia')) return 1;
    if (normalized.contains('soat') ||
        normalized.contains('tecnomecanica') ||
        normalized.contains('tarjeta') ||
        normalized.contains('documentos del vehiculo')) {
      return 2;
    }
    // Los datos desconocidos siguen visibles en el formulario general.
    return 0;
  }

  Widget _buildSectionTitle(String title, bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildVehicleCard(ConductorProfileModel profile, bool isDark) {
    final vehicle = profile.vehiculo;
    if (vehicle == null) return const SizedBox.shrink();

    final vehiclePhotoUrl = vehicle.fotoVehiculo != null 
        ? UserService.getR2ImageUrl(vehicle.fotoVehiculo) 
        : null;

    final provider = Provider.of<ConductorProfileProvider>(context);
    final companyInfo = provider.companyInfo;
    
    final empresaName = companyInfo?['nombre'] ?? _conductorUser?['empresa_nombre'] ?? 'Empresa';
    final empresaLogo = companyInfo?['logo_url'] ?? companyInfo?['logo'];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            if (vehiclePhotoUrl != null)
              Positioned.fill(
                child: Opacity(
                  opacity: 0.1,
                  child: Image.network(
                    vehiclePhotoUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: FaIcon(
                            vehicle.tipo.icon,
                            color: AppColors.primary,
                            size: 32,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${vehicle.marca} ${vehicle.modelo}',
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey[200],
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isDark ? Colors.white24 : Colors.grey[300]!,
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                ColombianPlateUtils.formatForDisplay(
                                  vehicle.placa,
                                  fallback: vehicle.placa.toUpperCase(),
                                ),
                                style: TextStyle(
                                  color: isDark ? Colors.white70 : Colors.grey[800],
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tipo: ${vehicle.tipo.label}',
                              style: TextStyle(
                                color: isDark ? Colors.white70 : Colors.grey[700],
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _editVehicle(vehicle),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                          padding: const EdgeInsets.all(12),
                        ),
                        icon: const Icon(Icons.edit_rounded, color: AppColors.primary, size: 22),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.black26 : Colors.grey[50], // Contenedor interior
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        CompanyLogo(
                          logoKey: empresaLogo,
                          nombreEmpresa: empresaName,
                          size: 36,
                          fontSize: 16,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Empresa Vinculada',
                                style: TextStyle(
                                  color: isDark ? Colors.white54 : Colors.grey[600],
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                empresaName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black87,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentsList(ConductorProfileModel profile, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildListItem(
            title: 'Licencia de Conducción',
            subtitle: profile.licencia?.isValid == true ? 'Vigente' : 'Revisar',
            icon: Icons.badge_rounded,
            isDark: isDark,
            onTap: () => _editLicense(profile.licencia),
            showDivider: true,
            statusColor: profile.licencia?.isValid == true ? AppColors.success : AppColors.error,
          ),
          _buildListItem(
            title: 'SOAT',
            subtitle: profile.vehiculo?.fotoSoat != null ? 'Subido' : 'Pendiente',
            icon: Icons.description_rounded,
            isDark: isDark,
            onTap: () => _editVehicle(profile.vehiculo, initialStep: 2),
            showDivider: true,
            statusColor: profile.vehiculo?.fotoSoat != null ? AppColors.success : AppColors.warning,
          ),
          _buildListItem(
            title: 'Tarjeta de Propiedad',
            subtitle: profile.vehiculo?.fotoTarjetaPropiedad != null ? 'Subido' : 'Pendiente',
            icon: Icons.credit_card_rounded,
            isDark: isDark,
            onTap: () => _editVehicle(profile.vehiculo, initialStep: 2),
            showDivider: false,
            statusColor: profile.vehiculo?.fotoTarjetaPropiedad != null ? AppColors.success : AppColors.warning,
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsList_Old(bool isDark) { // Mantener compatibilidad con la sección anterior.
    return const SizedBox.shrink(); // La sección anterior ya no se muestra.
    // La información del vehículo se muestra en las secciones actuales.
  }

  Widget _buildListItem({
    required String title,
    String? subtitle,
    required IconData icon,
    required bool isDark,
    required VoidCallback onTap,
    bool showDivider = false,
    Color? statusColor,
    String? trailingText,
  }) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (statusColor ?? AppColors.primary).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: statusColor ?? AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: isDark ? Colors.white54 : Colors.grey[600],
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailingText != null)
                  Text(
                    trailingText,
                    style: TextStyle(
                      color: isDark ? Colors.white54 : Colors.grey[600],
                      fontSize: 14,
                    ),
                  ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: isDark ? Colors.white24 : Colors.grey[300],
                  size: 16,
                ),
              ],
            ),
          ),
          if (showDivider)
            Divider(
              height: 1,
              indent: 68,
              color: isDark ? Colors.white10 : Colors.grey[100],
            ),
        ],
      ),
    );
  }

  Widget _buildVerificationStatusCard(ConductorProfileModel profile, bool isDark) {
    final (color, icon, title, description) = switch (profile.estadoVerificacion) {
      VerificationStatus.pendiente => (
        AppColors.warning,
        Icons.assignment_outlined,
        'Verificación pendiente',
        profile.isProfileComplete && !profile.hasPendingDocuments && !profile.hasRejectedDocuments
            ? 'Tus datos están completos. Envía tu perfil para que lo revisen.'
            : 'Completa los pasos para enviar tu perfil a revisión.',
      ),
      VerificationStatus.enRevision => (
        AppColors.info,
        Icons.manage_search_rounded,
        'En revisión',
        'Tu empresa o un administrador está revisando tu perfil.',
      ),
      VerificationStatus.rechazado => (
        AppColors.error,
        Icons.error_outline_rounded,
        'Requiere correcciones',
        profile.motivoRechazo?.trim().isNotEmpty == true
            ? profile.motivoRechazo!.trim()
            : 'Revisa los pasos indicados y vuelve a enviar tu perfil.',
      ),
      VerificationStatus.aprobado => (
        AppColors.success,
        Icons.check_circle_outline_rounded,
        'Aprobado',
        'Tu cuenta está activa.',
      ),
    };
    final theme = Theme.of(context);
    final surface = isDark ? AppColors.darkCard : AppColors.lightCard;
    final statusColor = isDark
        ? color
        : Color.alphaBlend(Colors.black.withValues(alpha: 0.24), color);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Color.alphaBlend(color.withValues(alpha: 0.12), surface),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: statusColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationStep({
    required String title,
    required IconData icon,
    required bool isCompleted,
    required bool isDark,
    required bool initiallyExpanded,
    required List<String> issues,
    required String description,
    required String action,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final surface = isDark ? AppColors.darkCard : AppColors.lightCard;
    final accent = isCompleted
        ? (isDark ? AppColors.success : Color.alphaBlend(Colors.black.withValues(alpha: 0.30), AppColors.success))
        : (isDark ? AppColors.primaryLight : AppColors.primaryDark);
    final secondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final divider = isDark ? AppColors.darkDivider : AppColors.lightDivider;
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    return ExpansionTile(
      key: PageStorageKey(title),
      initiallyExpanded: initiallyExpanded,
      shape: const Border(),
      collapsedShape: const Border(),
      backgroundColor: surface,
      collapsedBackgroundColor: surface,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      iconColor: accent,
      collapsedIconColor: secondary,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Color.alphaBlend(accent.withValues(alpha: 0.10), surface),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          isCompleted ? Icons.check_rounded : icon,
          color: accent,
          size: 20,
        ),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        isCompleted ? 'Completado' : 'Pendiente',
        style: theme.textTheme.bodySmall?.copyWith(color: secondary),
      ),
      children: [
        Divider(height: 1, color: divider),
        const SizedBox(height: 12),
        Text(description, style: theme.textTheme.bodyMedium),
        if (issues.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Por completar o corregir',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Icon(Icons.circle_outlined, size: 12, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(issue, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
        const SizedBox(height: 14),
        if (isCompleted)
          OutlinedButton.icon(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              shape: buttonShape,
              foregroundColor: accent,
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(action),
          )
        else
          FilledButton.icon(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              shape: buttonShape,
              backgroundColor: isDark ? AppColors.primaryLight : AppColors.primaryDark,
              foregroundColor: isDark ? Colors.black : Colors.white,
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(action),
          ),
      ],
    );
  }

  Widget _buildSubmitButton(ConductorProfileModel profile, bool isDark) {
    final provider = Provider.of<ConductorProfileProvider>(context, listen: false);
    
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: provider.isLoading
            ? null
            : () async {
                final result = await provider.submitForVerification(
                  widget.conductorId,
                );
                if (!mounted) return;
                
                if (result) {
                  GlobalOverlayMessage.showSnackBar(
                    const SnackBar(
                      content: Text('¡Perfil enviado para verificación!'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                  await provider.loadProfile(widget.conductorId);
                } else {
                  GlobalOverlayMessage.showSnackBar(
                    SnackBar(
                      content: Text(provider.errorMessage ?? 'Error'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              },
        style: ElevatedButton.styleFrom(
          backgroundColor: isDark ? AppColors.primaryLight : AppColors.primaryDark,
          foregroundColor: isDark ? Colors.black : Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
        ),
        child: provider.isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark ? Colors.black : Colors.white,
                ),
              )
            : const Text('Enviar solicitud'),
      ),
    );
  }

  Widget _buildShimmerLoading(bool isDark) {
    return Shimmer.fromColors(
      baseColor: isDark ? Colors.grey[800]! : Colors.grey[300]!,
      highlightColor: isDark ? Colors.grey[700]! : Colors.grey[100]!,
      child: SingleChildScrollView(
        child: Column(
          children: [
            Container(height: 280, color: Colors.white),
            const SizedBox(height: 20),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              height: 100,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              height: 200,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(ConductorProfileProvider provider, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, size: 64, color: AppColors.error),
          const SizedBox(height: 16),
          Text(
            provider.errorMessage ?? 'Error al cargar perfil',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _isSigningOut
                ? null
                : () async {
                    if (!provider.sessionExpired) {
                      await provider.loadProfile(widget.conductorId);
                      return;
                    }
                    // Limpiar la sesión vencida permite volver a ingresar con una nueva.
                    setState(() => _isSigningOut = true);
                    try {
                      await UserService.clearSession();
                      if (!mounted) return;
                      Navigator.of(context).pushNamedAndRemoveUntil(
                        RouteNames.authWrapper,
                        (route) => false,
                      );
                    } catch (_) {
                      if (mounted) {
                        GlobalOverlayMessage.showSnackBar(
                          const SnackBar(content: Text('No se pudo cerrar la sesión. Intenta nuevamente.')),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _isSigningOut = false);
                    }
                  },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: Text(
              provider.sessionExpired ? 'Iniciar sesión' : 'Reintentar',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _editLicense(license) async {
    if (!mounted) return;
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VehicleOnlyRegistrationScreen(
          conductorId: widget.conductorId,
          existingVehicle: Provider.of<ConductorProfileProvider>(context, listen: false).profile?.vehiculo,
          existingLicense: license,
          conductorUser: widget.conductorUser,
          initialStep: 1, // El paso 1 corresponde a la licencia
        ),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      Provider.of<ConductorProfileProvider>(context, listen: false).loadProfile(widget.conductorId);
    }
  }

  void _editVehicle(vehicle, {int initialStep = 0}) async {
    if (!mounted) return;
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VehicleOnlyRegistrationScreen(
          conductorId: widget.conductorId,
          existingVehicle: vehicle,
          existingLicense: Provider.of<ConductorProfileProvider>(context, listen: false).profile?.licencia,
          conductorUser: widget.conductorUser,
          initialStep: initialStep,
        ),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      Provider.of<ConductorProfileProvider>(context, listen: false).loadProfile(widget.conductorId);
    }
  }

  void _showComingSoon(String feature) {
    if (!mounted) return;
    GlobalOverlayMessage.showSnackBar(
      SnackBar(
        content: Text('$feature próximamente'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
