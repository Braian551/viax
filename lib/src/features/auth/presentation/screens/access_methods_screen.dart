import 'package:flutter/material.dart';
import 'package:viax/src/features/auth/presentation/widgets/account_link_sheet.dart';
import 'package:viax/src/global/services/auth/account_link_service.dart';
import 'package:viax/src/global/services/auth/apple_auth_service.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/sensitive_action_guard.dart';
import 'package:viax/src/routes/route_names.dart';

class AccessMethodsScreen extends StatefulWidget {
  const AccessMethodsScreen({super.key});

  @override
  State<AccessMethodsScreen> createState() => _AccessMethodsScreenState();
}

class _AccessMethodsScreenState extends State<AccessMethodsScreen> {
  Map<String, dynamic>? _methods;
  Map<String, dynamic> _linked = {};
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted)
      setState(() {
        _busy = true;
        _error = null;
      });
    try {
      final result = await AccountLinkService.request(
        'list',
        authenticated: true,
      );
      if (!mounted) return;
      final methods = result['data']?['methods'];
      setState(() {
        if (result['success'] == true && methods is Map) {
          _methods = Map<String, dynamic>.from(methods);
          final linked = result['data']?['linked'];
          _linked = linked is Map ? Map<String, dynamic>.from(linked) : {};
        } else {
          _error = AccountLinkService.message(result);
        }
      });
    } catch (_) {
      if (mounted)
        setState(() => _error = 'No pudimos cargar tus métodos de acceso.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _ask(
    String title,
    String label, {
    bool secret = false,
  }) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          obscureText: secret,
          keyboardType: secret
              ? TextInputType.visiblePassword
              : TextInputType.number,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialog,
              secret ? controller.text : controller.text.trim(),
            ),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _change(String method, String operation) async {
    if (_busy) return;
    if (!await SensitiveActionGuard.authorize(context, SensitiveAction.accessMethods) ||
        !mounted) return;
    if (operation == 'unlink') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('Desvincular ${accessMethodName(method)}'),
          content: const Text(
            'Se cerrarán tus sesiones móviles por seguridad.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Continuar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? challenge;
    try {
      final begin = await AccountLinkService.request(
        'begin',
        authenticated: true,
      );
      final data = begin['data'];
      if (begin['success'] != true ||
          data is! Map ||
          data['challenge'] is! String ||
          data['methods'] is! Map) {
        throw FormatException(AccountLinkService.message(begin));
      }
      challenge = data['challenge'] as String;
      if (!mounted) return;
      final available = Map<String, dynamic>.from(data['methods'] as Map);
      if (operation == 'unlink') available[method] = false;
      final verified = await showAccountVerification(
        context,
        challenge: challenge,
        methods: available,
        authenticated: true,
      );
      if (verified == null || !mounted) return;
      Map<String, dynamic> proof = {};
      if (operation == 'link') {
        final credential = await AccountLinkService.proof(
          method,
          challenge: challenge,
          authenticated: true,
          purpose: 'link',
        );
        if (credential == null) return;
        proof = credential;
      } else if (operation == 'password') {
        final sent = await AccountLinkService.request(
          'email_code',
          authenticated: true,
          values: {'challenge': challenge},
        );
        if (sent['success'] != true)
          throw FormatException(AccountLinkService.message(sent));
        if (!mounted) return;
        final code = await _ask('Verifica tu correo', 'Código de 8 dígitos');
        if (code == null || !mounted) return;
        final checked = await AccountLinkService.request(
          'verify_email',
          authenticated: true,
          values: {'challenge': challenge, 'code': code},
        );
        if (checked['success'] != true)
          throw FormatException(AccountLinkService.message(checked));
        if (!mounted) return;
        final password = await _ask(
          'Configura tu contraseña',
          'Al menos 8 caracteres',
          secret: true,
        );
        if (password == null) return;
        proof = {'password': password};
      }
      final result = await AccountLinkService.request(
        'change',
        authenticated: true,
        values: {
          'challenge': challenge,
          'operation': operation,
          'method': method,
          'proof': proof,
        },
      );
      if (result['success'] != true)
        throw FormatException(AccountLinkService.message(result));
      challenge = null;
      if (!mounted) return;
      if (operation == 'unlink') {
        await UserService.clearSession();
        if (mounted)
          Navigator.pushNamedAndRemoveUntil(
            context,
            RouteNames.welcome,
            (_) => false,
          );
        return;
      }
      await _load();
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'No pudimos actualizar tus métodos de acceso.');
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
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final methods = _methods;
    return Scaffold(
      appBar: AppBar(title: const Text('Métodos de acceso')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Administra cómo ingresas a VIAX.',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Para cambiar un método tendrás que verificar tu identidad.',
          ),
          const SizedBox(height: 20),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: _busy ? null : _load,
              child: const Text('Reintentar'),
            ),
          ],
          if (methods != null)
            for (final method in ['email', 'google', 'apple'])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  method == 'apple'
                      ? Icons.apple
                      : method == 'google'
                      ? Icons.account_circle
                      : Icons.mail_outline,
                ),
                title: Text(accessMethodName(method)),
                subtitle: Text(
                  methods[method] == true ? 'Vinculado' : 'Sin vincular',
                ),
                trailing: TextButton(
                  onPressed:
                      _busy ||
                          (method == 'apple' &&
                              !AppleAuthService.isAvailable &&
                              _linked[method] != true)
                      ? null
                      : () => _change(
                          method,
                          _linked[method] == true
                              ? 'unlink'
                              : method == 'email'
                              ? 'password'
                              : 'link',
                        ),
                  child: Text(
                    _linked[method] == true ? 'Desvincular' : 'Vincular',
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

void openAccessMethods(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const AccessMethodsScreen()));
}
