import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:viax/src/features/legal/providers/legal_provider.dart';
import 'package:viax/src/routes/route_names.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

/// Valida el estado legal antes de montar la pantalla protegida.
class LegalGuard extends StatefulWidget {
  final Widget child;

  const LegalGuard({super.key, required this.child});

  @override
  State<LegalGuard> createState() => _LegalGuardState();
}

class _LegalGuardState extends State<LegalGuard> {
  bool _gateOpen = false;
  bool _isRedirecting = false;
  String? _validationError;
  bool _canReturnToAccess = false;

  @override
  void initState() {
    super.initState();
    // Ejecutamos la validación después del primer frame para evitar conflictos de BuildContext
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _validateLegalRequirement(),
    );
  }

  Future<void> _validateLegalRequirement() async {
    if (!mounted) return;
    setState(() {
      _validationError = null;
      _canReturnToAccess = false;
    });
    final legalProvider = context.read<LegalProvider>();
    final session = await UserService.getSavedSession();
    if (!mounted) return;

    final userId = int.tryParse(session?['id']?.toString() ?? '');
    if (userId == null || userId <= 0) {
      setState(() {
        _validationError = 'No hay una sesión guardada.';
        _canReturnToAccess = true;
      });
      return;
    }
    final role = (session?['tipo_usuario'] ?? 'cliente')
        .toString()
        .toLowerCase();
    final status = await legalProvider.checkLegalStatus(
      role: role,
      userId: userId,
    );
    if (!mounted) return;

    if (status == LegalStatus.accepted) {
      setState(() => _gateOpen = true);
      return;
    }
    if (status == LegalStatus.errorFallback) {
      setState(() {
        _validationError = legalProvider.lastError ??
            'No se pudo validar la sesión. Intenta nuevamente.';
        _canReturnToAccess = legalProvider.sessionExpired;
      });
      return;
    }
    await _redirectToLegalAcceptance(
      role: role,
      userId: userId,
      version: legalProvider.currentRequiredVersion ?? '',
    );
  }

  Future<void> _redirectToLegalAcceptance({
    required String role,
    required int userId,
    required String version,
  }) async {
    if (!mounted || _isRedirecting) return;
    _isRedirecting = true;

    final accepted = await Navigator.of(context).pushNamed(
      RouteNames.legalAcceptance,
      arguments: {
        'role': role,
        'userId': userId,
        'version': version,
        'returnResultOnAccept': true,
      },
    );

    if (!mounted) return;

    if (accepted == true) {
      setState(() => _gateOpen = true);
    } else {
      setState(() => _validationError = 'Debes revisar los términos para continuar.');
    }

    _isRedirecting = false;
  }

  Future<void> _closeSession() async {
    await UserService.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(RouteNames.welcome, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_gateOpen) {
      if (_validationError != null) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_validationError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _validateLegalRequirement, child: const Text('Reintentar')),
                    if (_canReturnToAccess)
                      TextButton(onPressed: _closeSession, child: const Text('Cerrar sesión y volver al inicio')),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      // Montar la pantalla después de validar evita repetir sus efectos de inicio.
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return widget.child;
  }
}
