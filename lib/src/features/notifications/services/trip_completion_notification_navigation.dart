import 'dart:convert';

import 'package:flutter/material.dart';

import '../../conductor/presentation/screens/conductor_trips_screen.dart';
import '../../user/presentation/screens/trip_history_screen.dart';

/// Abre el historial del participante que recibió el aviso de cierre.
class TripCompletionNotificationNavigation {
  static Map<String, dynamic>? decodePayload(String? payload) {
    if (payload == null || !payload.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static int? tripIdFrom(Map<String, dynamic> data) {
    final value =
        data['solicitud_id'] ?? data['referencia_id'] ?? data['trip_id'];
    final id = int.tryParse(value?.toString() ?? '');
    return id != null && id > 0 ? id : null;
  }

  static bool open(
    NavigatorState? navigator, {
    required int userId,
    required String? userType,
    Map<String, dynamic>? user,
    int? tripId,
  }) {
    if (navigator == null || userId <= 0) return false;
    final role = userType?.trim().toLowerCase();
    if (role != 'cliente' && role != 'conductor') return false;

    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => role == 'conductor'
            ? ConductorTripsScreen(
                conductorId: userId,
                conductorUser: user ?? {'id': userId},
                initialTripId: tripId,
              )
            : TripHistoryScreen(userId: userId, initialTripId: tripId),
      ),
    );
    return true;
  }
}
