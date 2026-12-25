import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:viax/src/widgets/shared/app_version.dart';
import 'package:viax/src/features/company/presentation/providers/company_provider.dart';
import 'package:viax/src/theme/app_colors.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/legal/legal_links_service.dart';
import 'package:viax/src/widgets/dialogs/logout_dialog.dart';
import 'package:viax/src/routes/route_names.dart';
import 'package:viax/src/features/company/presentation/screens/company_data_screen.dart';
import 'package:viax/src/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:viax/src/features/company/presentation/screens/company_security_screen.dart';
import 'package:viax/src/features/profile/presentation/utils/account_deletion_flow.dart';

class CompanyProfileTab extends StatefulWidget {
  final Map<String, dynamic> user;

  const CompanyProfileTab({super.key, required this.user});

  @override
  State<CompanyProfileTab> createState() => _CompanyProfileTabState();
}

class _CompanyProfileTabState extends State<CompanyProfileTab> {
  bool _isLoggingOut = false;

  Future<void> _openTerms() async {
    final opened = await LegalLinksService.openTerms(role: LegalRole.empresa);
    if (!opened && mounted) {
      GlobalOverlayMessage.showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir Términos y Condiciones'),
        ),
      );
    }
  }

  Future<void> _openPrivacy() async {
    final opened = await LegalLinksService.openPrivacy(role: LegalRole.empresa);
    if (!opened && mounted) {
      GlobalOverlayMessage.showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir Política de Privacidad'),
        ),
      );
    }
  }

  Future<void> _performLogout() async {
    if (_isLoggingOut) return;
    setState(() => _isLoggingOut = true);
    try {
      await UserService.clearSession();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        RouteNames.welcome,
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoggingOut = false);
    }
  }

  Future<void> _confirmLogout() async {
    if (_isLoggingOut) return;
    final confirmed = await LogoutDialog.show(context);

    if (confirmed == true) await _performLogout();
  }

  Future<void> _handleDeleteAccount() async {
    final rawUserId = widget.user['id'];
    final userId = rawUserId is int ? rawUserId : int.tryParse(rawUserId?.toString() ?? '');
    final email = widget.user['email']?.toString();

    if (userId == null || email == null || email.isEmpty) {
      GlobalOverlayMessage.showSnackBar(
        const SnackBar(content: Text('No fue posible identificar esta cuenta.')),
      );
      return;
    }

    await AccountDeletionFlow.start(
      context: context,
      userId: userId,
      email: email,
      userName: widget.user['nombre']?.toString() ?? 'Empresa',
      userType: 'empresa',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final userName = widget.user['nombre']?.toString() ?? 'Usuario';
    final userEmail = widget.user['email']?.toString() ?? 'empresa@viax.com';

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildUserCard(userName, userEmail, isDark),
                const SizedBox(height: 24),
                _buildSectionTitle('Configuración', isDark),
                const SizedBox(height: 16),
                _buildOptionTile(
                  icon: Icons.business_rounded,
                  title: 'Datos de Empresa',
                  subtitle: 'NIT, Dirección, Teléfono y cuenta bancaria',
                  isDark: isDark,
                  onTap: () {
                    final provider = context.read<CompanyProvider>();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChangeNotifierProvider.value(
                          value: provider,
                          child: const CompanyDataScreen(),
                        ),
                      ),
                    );
                  },
                ),
                _buildOptionTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'Notificaciones',
                  subtitle: 'Ver alertas y actividad',
                  isDark: isDark,
                  onTap: () {
                    final rawUserId = widget.user['id'];
                    final userId = rawUserId is int
                        ? rawUserId
                        : int.tryParse(rawUserId?.toString() ?? '');
                    if (userId == null) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NotificationsScreen(
                          userId: userId,
                          currentUser: widget.user,
                          userType: 'empresa',
                        ),
                      ),
                    );
                  },
                ),
                _buildOptionTile(
                  icon: Icons.lock_outline_rounded,
                  title: 'Seguridad',
                  subtitle: 'Contraseña y accesos',
                  isDark: isDark,
                  onTap: () {
                    final provider = context.read<CompanyProvider>();
                    final userId = widget.user['id'];
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChangeNotifierProvider.value(
                          value: provider,
                          child: CompanySecurityScreen(userId: userId),
                        ),
                      ),
                    );
                  },
                ),
                _buildOptionTile(
                  icon: Icons.help_outline_rounded,
                  title: 'Soporte',
                  subtitle: 'Contactar ayuda',
                  isDark: isDark,
                  onTap: () {
                    final rawUserId = widget.user['id'];
                    final userId = rawUserId is int
                        ? rawUserId
                        : int.tryParse(rawUserId?.toString() ?? '');
                    Navigator.pushNamed(
                      context,
                      RouteNames.help,
                      arguments: {
                        'userType': 'company',
                        'userId': userId,
                      },
                    );
                  },
                ),
                _buildOptionTile(
                  icon: Icons.description_outlined,
                  title: 'Términos y Condiciones',
                  subtitle: 'Uso de plataforma para empresa',
                  isDark: isDark,
                  onTap: _openTerms,
                ),
                _buildOptionTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Política de Privacidad',
                  subtitle: 'Tratamiento de datos corporativos',
                  isDark: isDark,
                  onTap: _openPrivacy,
                ),
                _buildOptionTile(
                  icon: Icons.delete_forever_rounded,
                  title: 'Eliminar cuenta',
                  subtitle: 'Programar eliminación segura de la cuenta',
                  isDark: isDark,
                  onTap: _handleDeleteAccount,
                ),
                const SizedBox(height: 12),
                const SizedBox(height: 20),
                _buildLogoutButton(isDark),
                const SizedBox(height: 20),
                Center(
                  child: AppVersionText(
                    prefix: 'Versión de la App ',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, bool isDark) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: isDark ? Colors.white : Colors.black,
      ),
    );
  }

  Widget _buildUserCard(String name, String email, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.1 : 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.1),
            ),
            child: const Icon(
              Icons.person_rounded,
              size: 40,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  email,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.grey.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: isDark ? Colors.white70 : Colors.black54),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(color: isDark ? Colors.white54 : Colors.black45),
          ),
          trailing: Icon(
            Icons.arrow_forward_ios_rounded,
            size: 16,
            color: isDark ? Colors.white30 : Colors.black26,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  Widget _buildLogoutButton(bool isDark) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: _isLoggingOut ? null : _confirmLogout,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: AppColors.error.withValues(alpha: 0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoggingOut
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.error,
                ),
              )
            : const Text(
                'Cerrar Sesión',
                style: TextStyle(
                  color: AppColors.error,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}
