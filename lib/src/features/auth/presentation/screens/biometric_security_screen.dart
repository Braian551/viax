import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:viax/src/features/auth/presentation/widgets/account_link_sheet.dart';
import 'package:viax/src/global/services/auth/account_link_service.dart';
import 'package:viax/src/global/services/biometric_auth_service.dart';
import 'package:viax/src/global/services/biometric_enrollment_service.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';

class BiometricSecurityScreen extends StatefulWidget {
  const BiometricSecurityScreen({super.key});

  @override
  State<BiometricSecurityScreen> createState() =>
      _BiometricSecurityScreenState();
}

class _BiometricSecurityScreenState extends State<BiometricSecurityScreen> {
  BiometricPreferences? _preferences;
  String _method = 'Autenticación biométrica';
  bool _busy = false;
  bool _recovering = false;
  String? _error;
  String? _account;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await BiometricPreferencesService.currentAccountKey();
      final preferences = await BiometricPreferencesService.load();
      final method = await BiometricAuthService.description();
      if (mounted) {
        setState(() {
          _preferences = preferences;
          _account = account;
          _method = method;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No pudimos cargar la seguridad de tu cuenta.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change(
    BiometricPreferences next, {
    bool authenticate = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final account = await BiometricPreferencesService.currentAccountKey();
      if (account != _account) throw StateError('La sesión cambió.');
      var updated = next;
      if (_preferences!.enabled &&
          !await BiometricEnrollmentService.matches(_preferences!)) {
        if (mounted) {
          GlobalOverlayMessage.showSnackBar(
            const SnackBar(
              content: Text(
                'Verifica tu cuenta para registrar la biometría actual.',
              ),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      if (next.enabled && !_preferences!.enabled) {
        final consent = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog.adaptive(
            title: const Text('Activar autenticación biométrica'),
            content: const Text(
              'Si aceptas, VIAX pedirá la verificación del dispositivo para proteger '
              'acciones sensibles. VIAX no recibe tus huellas ni tus datos faciales para este acceso. '
              'Puedes desactivar la función desde estos ajustes.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Aceptar y activar'),
              ),
            ],
          ),
        );
        if (consent != true || !mounted) return;
      }
      if (authenticate) {
        final result = await BiometricAuthService.authenticate(
          reason: next.enabled
              ? 'Confirma tu identidad para configurar la seguridad biométrica'
              : 'Confirma tu identidad para desactivar la biometría',
        );
        if (!mounted) return;
        if (result != BiometricAuthResult.authenticated) {
          await _showFailure(result);
          return;
        }
        if (next.enabled && !_preferences!.enabled) {
          if (account !=
              await BiometricPreferencesService.currentAccountKey()) {
            throw StateError('La sesión cambió.');
          }
          updated = next.copyWith(
            enrollment: await BiometricEnrollmentService.bind(),
          );
        }
      }
      await BiometricPreferencesService.save(updated, accountKey: account);
      if (mounted) {
        setState(() => _preferences = updated);
        GlobalOverlayMessage.showSnackBar(
          const SnackBar(content: Text('Configuración de seguridad guardada.')),
        );
      }
    } catch (_) {
      if (mounted) {
        GlobalOverlayMessage.showSnackBar(
          const SnackBar(
            content: Text(
              'No pudimos guardar la configuración. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recover() async {
    if (_recovering || !mounted) return;
    _recovering = true;
    setState(() => _busy = true);
    String? challenge;
    try {
      final account = await BiometricPreferencesService.currentAccountKey();
      if (account != _account) throw StateError('La sesión cambió.');
      final response = await AccountLinkService.request(
        'begin',
        authenticated: true,
      );
      final data = response['data'];
      if (response['success'] != true ||
          data is! Map ||
          data['challenge'] is! String ||
          data['methods'] is! Map) {
        throw StateError('No se pudo verificar la cuenta.');
      }
      challenge = data['challenge'] as String;
      if (!mounted) return;
      final verified = await showAccountVerification(
        context,
        challenge: challenge,
        methods: Map<String, dynamic>.from(data['methods'] as Map),
        authenticated: true,
      );
      if (verified == null || !mounted) return;
      final result = await BiometricAuthService.authenticate(
        reason: 'Confirma la biometría registrada en tu dispositivo',
      );
      if (!mounted) return;
      if (result != BiometricAuthResult.authenticated) {
        await _showFailure(result);
        return;
      }
      if (account != await BiometricPreferencesService.currentAccountKey()) {
        throw StateError('La sesión cambió.');
      }
      final updated = _preferences!.copyWith(
        enrollment: await BiometricEnrollmentService.bind(),
      );
      await BiometricPreferencesService.save(updated, accountKey: account);
      if (mounted) setState(() => _preferences = updated);
    } catch (_) {
      if (mounted) {
        GlobalOverlayMessage.showSnackBar(
          const SnackBar(
            content: Text(
              'No pudimos verificar la cuenta. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    } finally {
      if (challenge != null) {
        try {
          await AccountLinkService.request(
            'cancel',
            authenticated: true,
            values: {'challenge': challenge},
          );
        } catch (_) {}
      }
      _recovering = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showFailure(BiometricAuthResult result) async {
    final settingsAvailable =
        result == BiometricAuthResult.notEnrolled ||
        result == BiometricAuthResult.unavailable ||
        result == BiometricAuthResult.lockedOut;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog.adaptive(
        title: const Text('Seguridad biométrica'),
        content: Text(
          settingsAvailable
              ? '${result.message} Revisa la seguridad del dispositivo para configurar la biometría.'
              : result.message,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cerrar'),
          ),
          if (settingsAvailable)
            TextButton(
              onPressed: () {
                Navigator.pop(dialog);
                openAppSettings();
              },
              child: const Text('Abrir ajustes de la app'),
            ),
        ],
      ),
    );
  }

  Future<void> _chooseTimeout() async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Bloquear después de'),
        children: [
          for (final minutes in [1, 5, 15, 30])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, minutes),
              child: Text('$minutes min'),
            ),
        ],
      ),
    );
    if (minutes != null && mounted && _preferences != null) {
      await _change(
        _preferences!.copyWith(idleMinutes: minutes),
        authenticate: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = _preferences;
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Seguridad biométrica')),
        body: preferences == null
            ? Center(
                child: _busy
                    ? const CircularProgressIndicator.adaptive()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error ?? 'No disponible'),
                          TextButton(
                            onPressed: _load,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
              )
            : ListView(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  SwitchListTile.adaptive(
                    title: const Text('Autenticación biométrica'),
                    subtitle: Text('Usar $_method para proteger tu cuenta'),
                    value: preferences.enabled,
                    onChanged: _busy || !BiometricAuthService.isMobile
                        ? null
                        : (value) => _change(
                            preferences.copyWith(
                              enabled: value,
                              appLock: value ? preferences.appLock : false,
                              confirmPayments: value
                                  ? preferences.confirmPayments
                                  : true,
                            ),
                            authenticate: true,
                          ),
                  ),
                  const Divider(),
                  SwitchListTile.adaptive(
                    title: const Text('Bloquear aplicación'),
                    subtitle: const Text(
                      'Solicitar biometría al abrir o volver tras un periodo de inactividad.',
                    ),
                    value: preferences.appLock,
                    onChanged: _busy || !preferences.enabled
                        ? null
                        : (value) => _change(
                            preferences.copyWith(appLock: value),
                            authenticate: true,
                          ),
                  ),
                  if (preferences.enabled && preferences.appLock)
                    ListTile(
                      title: const Text('Tiempo de inactividad'),
                      subtitle: Text('${preferences.idleMinutes} min'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy ? null : _chooseTimeout,
                    ),
                  SwitchListTile.adaptive(
                    title: const Text('Confirmar pagos'),
                    subtitle: const Text(
                      'Solicitar biometría para pagos manuales.',
                    ),
                    value: preferences.confirmPayments,
                    onChanged: _busy || !preferences.enabled
                        ? null
                        : (value) => _change(
                            preferences.copyWith(confirmPayments: value),
                            authenticate: true,
                          ),
                  ),
                  const ListTile(
                    leading: Icon(Icons.shield_outlined),
                    title: Text('Acciones sensibles'),
                    subtitle: Text(
                      'Se protegen automáticamente mientras la biometría esté activa.',
                    ),
                  ),
                  if (preferences.enabled)
                    ListTile(
                      leading: const Icon(Icons.manage_accounts_outlined),
                      title: const Text(
                        'Verificar cuenta y registrar biometría',
                      ),
                      subtitle: const Text(
                        'Usar si cambiaste las huellas o el rostro del dispositivo.',
                      ),
                      onTap: _busy ? null : _recover,
                    ),
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Tus datos biométricos permanecen protegidos en el dispositivo. '
                      'Para este acceso VIAX no almacena huellas ni información facial.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
