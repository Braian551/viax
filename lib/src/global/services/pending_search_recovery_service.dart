import 'package:shared_preferences/shared_preferences.dart';

import '../../features/user/services/trip_request_service.dart';
import 'trip_status_navigation_service.dart';

/// Recuerda la búsqueda iniciada en este dispositivo para cerrar una búsqueda
/// abandonada cuando el sistema termina la aplicación sin avisar.
class PendingSearchRecoveryService {
  static const _key = 'viax_pending_search';
  static final Map<int, Future<bool>> _inFlight = {};

  static Future<void> mark(int solicitudId, int clienteId) async {
    if (solicitudId <= 0 || clienteId <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, '$clienteId:$solicitudId');
    } catch (_) {
      // El plazo del servidor sigue disponible si falla el almacenamiento.
    }
  }

  static Future<void> clear(int solicitudId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_key);
      if (value != null && value.endsWith(':$solicitudId')) {
        await prefs.remove(_key);
      }
    } catch (_) {}
  }

  static Future<bool> cancelIfAbandoned(
    Map<String, dynamic> trip,
    int clienteId,
  ) async {
    final id =
        int.tryParse((trip['id'] ?? trip['solicitud_id'])?.toString() ?? '') ??
        0;
    final status = TripStatusNavigationService.normalizeStatus(trip['estado']);
    if (id <= 0 ||
        clienteId <= 0 ||
        !(status == 'pendiente' ||
            status == 'buscando' ||
            status == 'buscando_conductor' ||
            TripStatusNavigationService.isNoDriverTerminalStatus(status))) {
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_key) != '$clienteId:$id') return false;
      final existing = _inFlight[id];
      if (existing != null) return await existing;
      final operation = _cancel(id);
      _inFlight[id] = operation;
      try {
        return await operation;
      } finally {
        _inFlight.remove(id);
      }
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _cancel(int id) async {
    try {
      final success = await TripRequestService.cancelTripRequest(
        id,
        soloBusqueda: true,
        motivo: 'Búsqueda abandonada al cerrar la aplicación',
      );
      if (success) await clear(id);
      return success;
    } catch (_) {
      // Conservar la marca para un nuevo intento y mantener la recuperación.
      return false;
    }
  }
}
