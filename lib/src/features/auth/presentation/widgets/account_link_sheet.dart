import 'package:flutter/material.dart';
import 'package:viax/src/global/services/auth/account_link_service.dart';
import 'package:viax/src/global/services/auth/apple_auth_service.dart';

String accessMethodName(String method) => switch (method) {
  'google' => 'Google',
  'apple' => 'Apple',
  _ => 'Correo y contraseña',
};

/// Devuelve los datos de sesión al vincular durante el inicio de sesión.
Future<Map<String, dynamic>?> showAccountVerification(
  BuildContext context, {
  required String challenge,
  required Map<String, dynamic> methods,
  required bool authenticated,
  String? provider,
  String? deviceUuid,
  String? newPassword,
}) async {
  final result = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _VerificationSheet(
      challenge: challenge,
      methods: methods,
      authenticated: authenticated,
      provider: provider,
      deviceUuid: deviceUuid,
      newPassword: newPassword,
    ),
  );
  if (result == null) {
    // El servidor también invalida el desafío al vencer.
    try {
      await AccountLinkService.request(
        'cancel',
        authenticated: authenticated,
        values: {'challenge': challenge},
      );
    } catch (_) {}
  }
  return result;
}

class _VerificationSheet extends StatefulWidget {
  final String challenge;
  final Map<String, dynamic> methods;
  final bool authenticated;
  final String? provider;
  final String? deviceUuid;
  final String? newPassword;

  const _VerificationSheet({
    required this.challenge,
    required this.methods,
    required this.authenticated,
    this.provider,
    this.deviceUuid,
    this.newPassword,
  });

  @override
  State<_VerificationSheet> createState() => _VerificationSheetState();
}

class _VerificationSheetState extends State<_VerificationSheet> {
  final _password = TextEditingController();
  String? _method;
  String? _error;
  bool _busy = false;
  bool _visible = false;

  // La vinculación de correo tiene un paso de creación de contraseña propio.
  bool get _isLoginCollision =>
      !widget.authenticated && widget.provider != null && widget.newPassword == null;

  List<String> get _available => ['email', 'google', 'apple']
      .where(
        (m) =>
            widget.methods[m] == true &&
            (m != 'apple' || AppleAuthService.isAvailable),
      )
      .toList();

  @override
  void initState() {
    super.initState();
    if (_available.isNotEmpty) _method = _available.first;
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final method = _method;
    if (method == null || _busy) return;
    if (method == 'email' && _password.text.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final proof = method == 'email'
          ? {'password': _password.text}
          : await AccountLinkService.proof(
              method,
              challenge: widget.challenge,
              authenticated: widget.authenticated,
            );
      if (proof == null) return;
      final response = await AccountLinkService.request(
        'authorize',
        authenticated: widget.authenticated,
        values: {
          'challenge': widget.challenge,
          'method': method,
          'proof': {
            ...proof,
            if (widget.newPassword != null) 'new_password': widget.newPassword,
          },
          if (widget.deviceUuid != null) 'device_uuid': widget.deviceUuid,
        },
      );
      if (!mounted) return;
      if (response['success'] == true) {
        Navigator.pop(context, response);
      } else {
        setState(() => _error = AccountLinkService.message(response));
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'No pudimos verificar tu identidad. Inténtalo nuevamente.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _isLoginCollision
                  ? 'Tu cuenta está vinculada con otro método de acceso'
                  : widget.provider == null
                  ? 'Verifica tu identidad'
                  : 'Vincula tu cuenta',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              _isLoginCollision
                  ? 'Este correo ya está asociado a VIAX. Elige uno de tus métodos de acceso para continuar y vincular ${accessMethodName(widget.provider!)}.'
                  : widget.provider == null
                  ? 'Confirma un método de acceso vinculado para realizar este cambio.'
                  : 'Ya tienes una cuenta en VIAX. Verifica tu identidad para vincular ${accessMethodName(widget.provider!)} y conservar tu información.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            if (_available.isEmpty)
              const Text(
                'Usa un dispositivo compatible con uno de tus métodos vinculados.',
              ),
            for (final method in _available)
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                title: Text(accessMethodName(method)),
                value: method,
                groupValue: _method,
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _method = value;
                        _error = null;
                      }),
              ),
            if (_method == 'email') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _password,
                obscureText: !_visible,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _visible = !_visible),
                    icon: Icon(
                      _visible ? Icons.visibility_off : Icons.visibility,
                    ),
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy || _method == null ? null : _verify,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      widget.provider == null
                          ? 'Verificar identidad'
                          : 'Verificar y vincular',
                    ),
            ),
            TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}
