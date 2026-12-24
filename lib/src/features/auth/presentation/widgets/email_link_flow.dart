import 'package:flutter/material.dart';
import 'package:viax/src/features/auth/presentation/widgets/account_link_sheet.dart';
import 'package:viax/src/global/services/auth/password_recovery_service.dart';

Future<String?> _prompt(
  BuildContext context, {
  required String title,
  required String label,
  bool password = false,
}) async {
  final controller = TextEditingController();
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          obscureText: password,
          keyboardType: password
              ? TextInputType.visiblePassword
              : TextInputType.number,
          decoration: InputDecoration(labelText: label, errorText: error),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text;
              if (password
                  ? value.length < 8
                  : !RegExp(r'^[0-9]{6}$').hasMatch(value.trim())) {
                setState(
                  () => error = password
                      ? 'Usa al menos 8 caracteres.'
                      : 'Escribe los 6 dígitos.',
                );
                return;
              }
              Navigator.pop(dialog, password ? value : value.trim());
            },
            child: const Text('Continuar'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
}

/// El correo se verifica antes de solicitar la identidad del proveedor vinculado.
Future<String?> linkEmailFromLogin(BuildContext context, String email) async {
  final requested = await PasswordRecoveryService.request('request', {
    'email': email,
    'intent': 'link',
  });
  if (!context.mounted) return null;
  final token = requested['data']?['challenge'];
  if (requested['success'] != true || token is! String) {
    throw FormatException(
      requested['message']?.toString() ?? 'No pudimos enviar el código.',
    );
  }
  final code = await _prompt(
    context,
    title: 'Verifica tu correo',
    label: 'Código de 6 dígitos',
  );
  if (code == null || !context.mounted) return null;
  final checked = await PasswordRecoveryService.request('verify', {
    'challenge': token,
    'code': code,
  });
  if (!context.mounted) return null;
  final data = checked['data'];
  if (checked['success'] != true ||
      data is! Map ||
      data['challenge'] is! String ||
      data['methods'] is! Map) {
    throw FormatException(
      checked['message']?.toString() ?? 'Código inválido o vencido.',
    );
  }
  final password = await _prompt(
    context,
    title: 'Crea tu contraseña',
    label: 'Contraseña',
    password: true,
  );
  if (!context.mounted) return null;
  if (password == null) {
    // El desafío temporal vence aunque se cierre la pantalla.
    return null;
  }
  final result = await showAccountVerification(
    context,
    challenge: data['challenge'] as String,
    methods: Map<String, dynamic>.from(data['methods'] as Map),
    authenticated: false,
    provider: 'email',
    newPassword: password,
  );
  return result == null ? null : password;
}
