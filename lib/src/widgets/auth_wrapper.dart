// lib/src/widgets/auth_wrapper.dart
import 'package:flutter/material.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/auth/role_change_realtime_service.dart';
import 'package:viax/src/routes/route_names.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/theme/app_colors.dart';
import 'package:viax/src/core/realtime/realtime_service.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _pulseAnim;
  bool _validationFailed = false;

  @override
  void initState() {
    super.initState();

    // Configurar animaciones
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _scaleAnim = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeIn),
      ),
    );

    _pulseAnim = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    // Iniciar animación
    _controller.repeat(reverse: true);

    _checkSession();
  }

  Future<void> _checkSession() async {
    try {
      // Primero verificar si es la primera vez que abre la app
      final prefs = await SharedPreferences.getInstance();
      final onboardingCompleted = prefs.getBool('onboarding_completed') ?? false;

      if (!mounted) return;

      // Si no ha completado el onboarding, mostrar pantalla introductoria
      if (!onboardingCompleted) {
        Navigator.of(context).pushReplacementNamed(RouteNames.onboarding);
        return;
      }

      // Confirmar el rol real al terminar la carga evita abrir una vista desactualizada.
      final session = await UserService.reconcileActiveSession();

      if (!mounted) return;

      if (session != null) {
        // Inicializar conexión WebSocket para recibir eventos en tiempo real.
        RealtimeService.instance.initialize();
        await RoleChangeRealtimeService.instance.initializeForCurrentSession();

        final tipoUsuarioGuardado = UserService.normalizeUserRole(
          session['tipo_usuario'],
        );

        if (tipoUsuarioGuardado != null) {
          _navigateForRole(session, tipoUsuarioGuardado);
        } else {
          // No hay tipo guardado, obtener perfil completo
          final profile = await UserService.getProfile(
            userId: session['id'] as int?,
            email: session['email'] as String?,
          );

          if (!mounted) return;

          if (profile != null && profile['success'] == true && profile['user'] is Map) {
            final user = Map<String, dynamic>.from(profile['user'] as Map);
            final tipoUsuario =
                UserService.normalizeUserRole(user['tipo_usuario']) ?? 'cliente';

            await UserService.saveActiveSession(user);

            if (!mounted) return;

            _navigateForRole(user, tipoUsuario);
          } else {
            // Un fallo de red no debe borrar la sesión guardada.
            setState(() => _validationFailed = true);
          }
        }
      } else {
        // No hay sesiÃ³n, mostrar welcome
        Navigator.of(context).pushReplacementNamed(RouteNames.welcome);
      }
    } catch (e) {
      debugPrint('Error en _checkSession: $e');
      if (mounted) setState(() => _validationFailed = true);
    }
  }

  void _navigateForRole(Map<String, dynamic> session, String role) {
    if (!mounted) return;

    if (role == 'soporte_tecnico') {
      Navigator.of(context).pushReplacementNamed(
        RouteNames.supportHome,
        arguments: {'support_user': session},
      );
      return;
    }

    if (role == 'administrador' || role == 'admin') {
      debugPrint('AuthWrapper: Admin ID resuelto: ${session['id']}');
      Navigator.of(context).pushReplacementNamed(
        RouteNames.adminHome,
        arguments: {'admin_user': session},
      );
      return;
    }

    if (role == 'conductor') {
      Navigator.of(context).pushReplacementNamed(
        RouteNames.conductorHome,
        arguments: {'conductor_user': session},
      );
      return;
    }

    if (role == 'empresa') {
      Navigator.of(context).pushReplacementNamed(
        RouteNames.companyHome,
        arguments: {'user': session},
      );
      return;
    }

    Navigator.of(context).pushReplacementNamed(
      RouteNames.home,
      arguments: {'email': session['email'], 'user': session},
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _retrySession() async {
    setState(() => _validationFailed = false);
    await _checkSession();
  }

  @override
  Widget build(BuildContext context) {
    if (_validationFailed) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No se pudo recuperar tu sesión.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _retrySession, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor, // Usar color del tema
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return FadeTransition(
              opacity: _fadeAnim,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Logo con efecto de pulso y glow
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        // Glow exterior pulsante
                        ScaleTransition(
                          scale: _pulseAnim,
                          child: Container(
                            width: size.width * 0.32,
                            height: size.width * 0.32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AppColors.primary.withValues(alpha: 0.3),
                                  AppColors.primary.withValues(alpha: 0.1),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.5, 1.0],
                              ),
                            ),
                          ),
                        ),
                        // Círculo de fondo con sombra
                        Container(
                          width: size.width * 0.28,
                          height: size.width * 0.28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                AppColors.primary.withValues(alpha: 0.15),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.85],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.2),
                                blurRadius: 40,
                                spreadRadius: 10,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 80,
                              height: 80,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    // Indicador de carga con diseño moderno
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Círculo exterior
                          SizedBox(
                            width: 40,
                            height: 40,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                AppColors.primary.withValues(alpha: 0.3),
                              ),
                              value: null,
                            ),
                          ),
                          // Círculo interior
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                AppColors.primary,
                              ),
                              value: null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
