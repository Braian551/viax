import 'dart:async';

import 'package:flutter/material.dart';
import 'package:viax/src/global/services/app_user_settings_service.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/biometric_auth_service.dart';
import 'package:viax/src/routes/route_names.dart';

/// Protege la sesión guardada al abrir la app o volver del segundo plano.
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
  bool _checking = BiometricAuthService.isMobile;
  bool _locked = BiometricAuthService.isMobile;
  bool _inactive = false;
  bool _backgrounded = false;
  bool _prompting = false;
  bool _signingOut = false;
  bool _sessionCheckFailed = false;
  int _revision = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (BiometricAuthService.isMobile) {
      WidgetsBinding.instance.addObserver(this);
      unawaited(_checkSession());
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
    if (state == AppLifecycleState.inactive) {
      if (!_inactive) setState(() => _inactive = true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _revision++;
      setState(() {
        _backgrounded = true;
        _inactive = true;
        _checking = true;
        _locked = true;
        _message = null;
      });
    } else if (state == AppLifecycleState.resumed) {
      final needsCheck = _backgrounded;
      setState(() {
        _inactive = false;
        _backgrounded = false;
      });
      if (needsCheck) unawaited(_checkSession());
    }
  }

  Future<void> _checkSession() async {
    final revision = ++_revision;
    try {
      await BiometricAuthService.waitForIdle();
      final session = await UserService.getActiveSession();
      final id = int.tryParse(session?['id']?.toString() ?? '');
      final role = session?['tipo_usuario']?.toString() ?? 'cliente';
      final settings = id != null && id > 0
          ? await AppUserSettingsService.loadForUser(userId: id, role: role)
          : null;
      if (!mounted || revision != _revision || _backgrounded) return;
      final requiresBiometrics = settings?.biometricEnabled == true;
      setState(() {
        _checking = false;
        _locked = requiresBiometrics;
        _sessionCheckFailed = false;
        _message = null;
      });
      if (requiresBiometrics) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && revision == _revision && !_inactive) {
            unawaited(_unlock());
          }
        });
      }
    } catch (_) {
      if (!mounted || revision != _revision || _backgrounded) return;
      setState(() {
        _checking = false;
        _locked = true;
        _sessionCheckFailed = true;
        _message = 'No se pudo comprobar la sesión. Inténtalo de nuevo.';
      });
    }
  }

  Future<void> _unlock() async {
    if (_checking ||
        _prompting ||
        _signingOut ||
        _backgrounded ||
        _sessionCheckFailed ||
        !_locked) {
      return;
    }
    final revision = _revision;
    setState(() {
      _prompting = true;
      _message = null;
    });
    final result = await BiometricAuthService.authenticate(
      reason: 'Confirma tu identidad para abrir Viax',
    );
    if (!mounted) return;
    setState(() {
      _prompting = false;
      if (revision == _revision && !_backgrounded) {
        if (result == BiometricAuthResult.authenticated) {
          _locked = false;
        } else {
          _message = result.message;
        }
      }
    });
  }

  Future<void> _retry() async {
    if (_checking || _prompting || _signingOut) return;
    setState(() {
      _checking = true;
      _message = null;
    });
    await _checkSession();
  }

  Future<void> _signOut() async {
    if (_signingOut || _prompting) return;
    setState(() => _signingOut = true);
    try {
      final session = await UserService.getActiveSession();
      await UserService.clearSession();
      // Permitir recuperar el acceso si la biometría dejó de estar disponible.
      final id = int.tryParse(session?['id']?.toString() ?? '');
      final role = session?['tipo_usuario']?.toString() ?? 'cliente';
      if (id != null && id > 0) {
        try {
          final settings = await AppUserSettingsService.loadForUser(
            userId: id,
            role: role,
          );
          await AppUserSettingsService.saveForUser(
            userId: id,
            role: role,
            settings: settings.copyWith(biometricEnabled: false),
          );
        } catch (_) {}
      }
      if (!mounted) return;
      widget.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        RouteNames.welcome,
        (_) => false,
      );
      _revision++;
      setState(() {
        _checking = false;
        _locked = false;
        _message = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'No se pudo cerrar la sesión. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!BiometricAuthService.isMobile) return widget.child;
    final covered = _locked || _checking || _inactive;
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
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _checking || (_inactive && !_locked)
                        ? const SizedBox.shrink()
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.fingerprint_rounded, size: 56),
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
                              const SizedBox(height: 20),
                              if (!_sessionCheckFailed)
                                FilledButton(
                                  onPressed: _prompting || _signingOut
                                      ? null
                                      : _unlock,
                                  child: const Text('Usar biometría'),
                                ),
                              TextButton(
                                onPressed: _prompting || _signingOut
                                    ? null
                                    : _retry,
                                child: const Text('Revisar sesión'),
                              ),
                              TextButton(
                                onPressed: _prompting || _signingOut
                                    ? null
                                    : _signOut,
                                child: const Text(
                                  'Cerrar sesión y desactivar biometría',
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
