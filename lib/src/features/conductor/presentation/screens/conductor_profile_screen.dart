
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../theme/app_colors.dart';
import '../../providers/conductor_profile_provider.dart';
import '../../models/conductor_profile_model.dart';
// import 'license_registration_screen.dart';
import 'vehicle_only_registration_screen.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/routes/route_names.dart';
import '../../../profile/presentation/screens/edit_profile_screen.dart';
import 'package:viax/src/features/company/presentation/widgets/company_logo.dart';
import 'package:viax/src/core/utils/colombian_plate_utils.dart';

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
        ScaffoldMessenger.of(context).showSnackBar(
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
            // Degradado de fondo
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.primary,
                    AppColors.primaryDark,
                  ],
                ),
              ),
            ),
            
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
    return Column(
      children: [
        _buildVerificationStatusCard(profile, isDark),
        if (profile.motivoRechazo?.trim().isNotEmpty == true &&
            profile.estadoVerificacion != VerificationStatus.aprobado) ...[
          const SizedBox(height: 16),
          Text('Motivo de la última revisión: ${profile.motivoRechazo}'),
        ],
        if (profile.documentosPendientes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Completa o actualiza estos datos y documentos:\n'
              '${profile.documentosPendientes.map((item) => '• $item').join('\n')}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
        const SizedBox(height: 24),
        _buildSectionTitle('Pasos para activar tu cuenta', isDark),
        const SizedBox(height: 16),
        _buildVerificationStep(
          title: 'Licencia de Conducción',
          subtitle: profile.licencia?.isComplete == true 
              ? 'Verificado' 
              : 'Sube tu licencia vigente',
          icon: Icons.badge_rounded,
          isCompleted: profile.licencia?.isComplete == true,
          isDark: isDark,
          onTap: () => _editLicense(profile.licencia),
        ),
        const SizedBox(height: 12),
        _buildVerificationStep(
          title: 'Información del Vehículo',
          subtitle: profile.vehiculo?.isBasicComplete == true 
              ? 'Registrado' 
              : 'Marca, modelo y placa',
          icon: Icons.directions_car_rounded,
          isCompleted: profile.vehiculo?.isBasicComplete == true,
          isDark: isDark,
          onTap: () => _editVehicle(profile.vehiculo),
        ),
        const SizedBox(height: 12),
        _buildVerificationStep(
          title: 'Documentos del Vehículo',
          subtitle: profile.vehiculo?.isDocumentsComplete == true 
              ? 'Subidos' 
              : 'SOAT y Tarjeta de Propiedad',
          icon: Icons.folder_rounded,
          isCompleted: profile.vehiculo?.isDocumentsComplete == true,
          isDark: isDark,
          onTap: () => _editVehicle(profile.vehiculo, initialStep: 2),
        ),
        
        const SizedBox(height: 32),
        if (profile.isProfileComplete &&
            !profile.hasPendingDocuments &&
            !profile.aprobado &&
            profile.estadoVerificacion != VerificationStatus.enRevision)
          _buildSubmitButton(profile, isDark),
      ],
    );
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
    Color color;
    String title;
    String desc;
    IconData icon;

    switch (profile.estadoVerificacion) {
      case VerificationStatus.pendiente:
        color = AppColors.warning;
        title = 'Verificación Pendiente';
        desc = 'Completa los pasos para activar tu cuenta';
        icon = Icons.hourglass_empty_rounded;
        break;
      case VerificationStatus.enRevision:
        color = AppColors.info;
        title = 'En Revisión';
        desc = 'Estamos revisando tus documentos';
        icon = Icons.search_rounded;
        break;
      case VerificationStatus.rechazado:
        color = AppColors.error;
        title = 'Documentos Rechazados';
        desc = profile.motivoRechazo?.trim().isNotEmpty == true
            ? profile.motivoRechazo!.trim()
            : 'Revisa y actualiza los documentos indicados.';
        icon = Icons.error_outline_rounded;
        break;
      default:
        color = AppColors.success;
        title = 'Aprobado';
        desc = 'Tu cuenta está activa';
        icon = Icons.check_circle_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 14,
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
    required String subtitle,
    required IconData icon,
    required bool isCompleted,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isCompleted 
              ? AppColors.success.withValues(alpha: 0.3) 
              : (isDark ? Colors.white10 : Colors.grey[200]!),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (isCompleted ? AppColors.success : AppColors.primary).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isCompleted ? Icons.check_rounded : icon,
                color: isCompleted ? AppColors.success : AppColors.primary,
                size: 24,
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
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
            Icon(
              Icons.arrow_forward_ios_rounded,
              color: isDark ? Colors.white24 : Colors.grey[300],
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmitButton(ConductorProfileModel profile, bool isDark) {
    final provider = Provider.of<ConductorProfileProvider>(context, listen: false);
    
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: provider.isLoading
            ? null
            : () async {
                final result = await provider.submitForVerification(
                  widget.conductorId,
                );
                if (!mounted) return;
                
                if (result) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('¡Perfil enviado para verificación!'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                  await provider.loadProfile(widget.conductorId);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(provider.errorMessage ?? 'Error'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              },
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 8,
          shadowColor: AppColors.primary.withValues(alpha: 0.4),
        ),
        child: provider.isLoading
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'Enviar Solicitud',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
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
                        ScaffoldMessenger.of(context).showSnackBar(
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feature próximamente'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
