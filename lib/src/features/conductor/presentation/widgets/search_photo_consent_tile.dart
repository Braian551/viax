import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

/// Control voluntario de la foto durante la revisión de una solicitud.
class SearchPhotoConsentTile extends StatefulWidget {
  const SearchPhotoConsentTile({super.key});

  @override
  State<SearchPhotoConsentTile> createState() => _SearchPhotoConsentTileState();
}

class _SearchPhotoConsentTileState extends State<SearchPhotoConsentTile> {
  bool? _allowed;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _request();
  }

  Future<void> _request([bool? allowed]) async {
    if (mounted) setState(() => _busy = true);
    try {
      final uri = Uri.parse('${AppConfig.conductorServiceUrl}/search_photo_consent.php');
      final response = await UserService.authorizedRequest((headers) {
        final requestHeaders = {'Accept': 'application/json', ...headers};
        if (allowed == null) return http.get(uri, headers: requestHeaders);
        return http.post(
          uri,
          headers: {...requestHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode({'compartir': allowed}),
        );
      }).timeout(AppConfig.connectionTimeout);
      final data = jsonDecode(response.body);
      if (response.statusCode != 200 ||
          data is! Map ||
          data['success'] != true ||
          data['data'] is! Map ||
          data['data']['compartir'] is! bool) {
        throw const FormatException();
      }
      if (mounted) setState(() => _allowed = data['data']['compartir'] as bool);
    } catch (_) {
      if (mounted && allowed != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la preferencia. Intenta de nuevo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change(bool value) async {
    if (value) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Compartir foto durante la búsqueda'),
          content: const Text(
            'Tu foto de perfil se mostrará al pasajero mientras revisas su solicitud. '
            'Puedes desactivar esta opción cuando quieras.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Autorizar')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _request(value);
  }

  @override
  Widget build(BuildContext context) {
    if (!_busy && _allowed == null) {
      return ListTile(
        title: const Text('Foto durante la búsqueda'),
        subtitle: const Text('No se pudo consultar la preferencia.'),
        trailing: IconButton(onPressed: () => _request(), icon: const Icon(Icons.refresh)),
      );
    }
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Mostrar mi foto durante la búsqueda'),
      subtitle: const Text('Visible para el pasajero mientras revisas su solicitud.'),
      value: _allowed ?? false,
      onChanged: _busy ? null : _change,
    );
  }
}
