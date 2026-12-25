import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:viax/src/global/services/app_lock_controller.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/biometric_auth_service.dart';
import 'package:viax/src/global/services/biometric_enrollment_service.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';
import 'package:viax/src/routes/route_names.dart';

class BiometricSessionGate extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  const BiometricSessionGate({
    super.key,
    required this.child,
    required this.navigatorKey,
  });

  @override
  State<BiometricSessionGate> createState() => _BiometricSessionGateState();
}

class _BiometricSessionGateState extends State<BiometricSessionGate>
    with WidgetsBindingObserver {
  final _controller = AppLockController();
  bool _checking = BiometricAuthService.isMobile;
  bool _locked = false;
  bool _prompting = false;
  bool _failed = false;
  bool _background = false;
  bool _emergencyOptions = false;
  int _revision = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (BiometricAuthService.isMobile) {
      WidgetsBinding.instance.addObserver(this);
      unawaited(_check(coldStart: true));
    }
  }

  @override
  void dispose() {
    if (BiometricAuthService.isMobile) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // El diálogo del sistema también puede producir estados inactivos.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _controller.onBackground();
      _background = true;
    } else if (state == AppLifecycleState.resumed && _background) {
      _background = false;
      if (_prompting) {
        _controller.discardBackground();
      } else {
        unawaited(_check(coldStart: false));
      }
    }
  }

  Future<void> _check({required bool coldStart}) async {
    final revision = ++_revision;
    if (mounted) setState(() => _checking = true);
    try {
      await BiometricAuthService.waitForIdle();
      final lock = await _controller.shouldLock(coldStart: coldStart);
      if (!mounted || revision != _revision || _background) return;
      setState(() {
        _checking = false;
        _locked = _locked || lock;
        _failed = false;
        _message = null;
      });
      if (_locked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_background && revision == _revision) {
            unawaited(_unlock());
          }
        });
      }
    } catch (_) {
      if (!mounted || revision != _revision || _background) return;
      setState(() {
        _checking = false;
        _locked = true;
        _failed = true;
        _message = 'No se pudo comprobar la seguridad de la sesión.';
      });
    }
  }

  Future<void> _unlock() async {
    if (_prompting || _checking || _failed || _background || !_locked) return;
    setState(() {
      _prompting = true;
      _message = null;
    });
    BiometricAuthResult result = BiometricAuthResult.error;
    bool enrollmentMatches = false;
    try {
      final preferences = await BiometricPreferencesService.load();
      enrollmentMatches = await BiometricEnrollmentService.matches(preferences);
      if (enrollmentMatches) {
        result = await BiometricAuthService.authenticate(
          reason: 'Confirma tu identidad para abrir Viax',
        );
        enrollmentMatches = await BiometricEnrollmentService.matches(
          preferences,
        );
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _prompting = false;
      if (result == BiometricAuthResult.authenticated &&
          enrollmentMatches &&
          !_background) {
        _locked = false;
      } else {
        _message = enrollmentMatches
            ? result.message
            : 'La biometría cambió o no está disponible. Cierra sesión y verifica tu cuenta.';
      }
    });
  }

  Future<void> _signOut() async {
    if (_prompting || _checking) return;
    setState(() => _checking = true);
    try {
      await UserService.clearSession();
      if (!mounted) return;
      widget.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        RouteNames.welcome,
        (_) => false,
      );
      setState(() {
        _checking = false;
        _locked = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _message = 'No pudimos cerrar la sesión. Inténtalo de nuevo.';
        });
      }
    }
  }

  Future<void> _callEmergency(String number) async {
    bool launched = false;
    try {
      launched = await launchUrl(Uri(scheme: 'tel', path: number));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _emergencyOptions = false;
      if (!launched) {
        _message =
            'No se pudo abrir el teléfono. Marca $number desde tu dispositivo.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!BiometricAuthService.isMobile) return widget.child;
    final covered = _checking || _locked;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: covered,
          child: IgnorePointer(ignoring: covered, child: widget.child),
        ),
        if (covered)
          Positioned.fill(
            child: Scaffold(
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: _checking
                        ? const Center(
                            child: CircularProgressIndicator.adaptive(),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.fingerprint_rounded, size: 48),
                              const SizedBox(height: 16),
                              Text(
                                'Viax está bloqueado',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _message ??
                                    'Confirma tu identidad para continuar.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              if (!_failed)
                                FilledButton(
                                  onPressed: _prompting ? null : _unlock,
                                  child: const Text('Usar biometría'),
                                ),
                              if (_failed)
                                TextButton(
                                  onPressed: () => _check(coldStart: true),
                                  child: const Text('Reintentar'),
                                ),
                              TextButton(
                                onPressed: _prompting ? null : _signOut,
                                child: const Text(
                                  'Cerrar sesión y volver a ingresar',
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    setState(() => _emergencyOptions = true),
                                icon: const Icon(Icons.emergency_outlined),
                                label: const Text('Emergencias'),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        if (covered && _emergencyOptions) ...[
          const ModalBarrier(dismissible: false, color: Colors.black54),
          Center(
            child: AlertDialog.adaptive(
              title: const Text('Llamar a emergencias'),
              content: const Text(
                'Elige el número de emergencia del país donde estás.',
              ),
              actions: [
                TextButton(
                  onPressed: () => _callEmergency('123'),
                  child: const Text('Colombia · 123'),
                ),
                TextButton(
                  onPressed: () => _callEmergency('911'),
                  child: const Text('EE. UU. · 911'),
                ),
                TextButton(
                  onPressed: () => setState(() => _emergencyOptions = false),
                  child: const Text('Cerrar'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
