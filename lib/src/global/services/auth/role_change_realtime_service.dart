import 'dart:async';

import 'package:flutter/material.dart';

import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/realtime/realtime_service.dart';
import 'package:viax/src/global/services/active_trip_navigation_service.dart';
import 'package:viax/src/routes/route_names.dart';

import 'user_service.dart';

/// Escucha cambios administrativos de rol y redirige la app en caliente.
class RoleChangeRealtimeService {
  static final RoleChangeRealtimeService _instance =
      RoleChangeRealtimeService._internal();
  factory RoleChangeRealtimeService() => _instance;
  static RoleChangeRealtimeService get instance => _instance;
  RoleChangeRealtimeService._internal();

  RealtimeSubscription? _userChannelSubscription;
  StreamSubscription<RealtimeEvent>? _roleEventsSubscription;
  int? _currentUserId;
  bool _handlingRoleChange = false;

  Future<void> initializeForCurrentSession() async {
    final session =
        await UserService.getActiveSession() ?? await UserService.getSavedSession();
    final userId = int.tryParse(session?['id']?.toString() ?? '');

    if (userId == null || userId <= 0) {
      await shutdown();
      return;
    }

    if (_currentUserId == userId && _roleEventsSubscription != null) {
      return;
    }

    await shutdown();
    await RealtimeService.instance.initialize();

    _currentUserId = userId;
    _userChannelSubscription = RealtimeService.instance.subscribeToUser(userId);
    _roleEventsSubscription = _userChannelSubscription!.stream.listen(
      _handleRealtimeEvent,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[RoleChangeRealtimeService] Error escuchando eventos: $error');
      },
    );

    debugPrint(
      '[RoleChangeRealtimeService] Escuchando cambios de rol para user:$userId',
    );
  }

  Future<void> shutdown() async {
    await _roleEventsSubscription?.cancel();
    _roleEventsSubscription = null;
    _userChannelSubscription?.cancel();
    _userChannelSubscription = null;
    _currentUserId = null;
    _handlingRoleChange = false;
  }

  void _handleRealtimeEvent(RealtimeEvent event) {
    if (event.type != 'user.role_changed') {
      return;
    }

    unawaited(_applyRoleChange(event));
  }

  Future<void> _applyRoleChange(RealtimeEvent event) async {
    if (_handlingRoleChange) {
      return;
    }

    _handlingRoleChange = true;
    try {
      final session =
          await UserService.getActiveSession() ?? await UserService.getSavedSession();
      if (session == null) {
        return;
      }

      final savedUserId = int.tryParse(session['id']?.toString() ?? '');
      final payloadUserId = int.tryParse(
        event.payload['user_id']?.toString() ?? event.entityId ?? '',
      );

      if (savedUserId == null ||
          payloadUserId == null ||
          savedUserId != payloadUserId) {
        return;
      }

      // Aplicar primero el payload realtime evita esperar el refresh HTTP para redirigir.
      final updatedSession = _mergeRolePayload(session, event.payload);
      final updatedRole =
          UserService.normalizeUserRole(updatedSession['tipo_usuario']) ??
              UserService.normalizeUserRole(event.payload['new_role']) ??
              'cliente';

      await UserService.saveActiveSession(updatedSession);

      // Limpiar contexto operativo anterior evita overlays o pantallas stale.
      ActiveTripNavigationService().clearActiveTrip();

      _showRoleChangedMessage(updatedRole);
      _navigateForRole(updatedSession, updatedRole);

      // Reconciliar despues mantiene los datos finos sincronizados sin frenar la UI.
      unawaited(_refreshSessionInBackground(updatedSession, updatedRole));
    } catch (e) {
      debugPrint('[RoleChangeRealtimeService] Error aplicando cambio de rol: $e');
    } finally {
      _handlingRoleChange = false;
    }
  }

  Future<void> _refreshSessionInBackground(
    Map<String, dynamic> session,
    String expectedRole,
  ) async {
    try {
      final profile = await UserService.getProfile(
        userId: session['id'] as int?,
        email: session['email'] as String?,
      );

      if (profile == null || profile['success'] != true || profile['user'] is! Map) {
        return;
      }

      final refreshedSession = Map<String, dynamic>.from(session)
        ..addAll(Map<String, dynamic>.from(profile['user'] as Map));
      final refreshedRole =
          UserService.normalizeUserRole(refreshedSession['tipo_usuario']) ??
              expectedRole;

      await UserService.saveActiveSession(refreshedSession);

      if (refreshedRole != expectedRole) {
        _navigateForRole(refreshedSession, refreshedRole);
      }
    } catch (e) {
      debugPrint(
        '[RoleChangeRealtimeService] Error reconciliando sesion tras cambio de rol: $e',
      );
    }
  }

  Map<String, dynamic> _mergeRolePayload(
    Map<String, dynamic> session,
    Map<String, dynamic> payload,
  ) {
    final merged = Map<String, dynamic>.from(session);
    final resolvedRole = UserService.normalizeUserRole(
      payload['new_role'] ?? payload['tipo_usuario'],
    );

    if (resolvedRole != null) {
      merged['tipo_usuario'] = resolvedRole;
      if (resolvedRole != 'conductor' && resolvedRole != 'empresa') {
        merged['empresa_id'] = null;
      }
    }

    if (payload.containsKey('empresa_id')) {
      merged['empresa_id'] = payload['empresa_id'];
    }

    return merged;
  }

  void _showRoleChangedMessage(String role) {
    final messenger = AppConfig.scaffoldMessengerKey.currentState;
    if (messenger == null) {
      return;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Tu rol fue actualizado a ${_roleLabel(role)}. Redirigiendo...',
          ),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  void _navigateForRole(Map<String, dynamic> session, String role) {
    final navigator = ActiveTripNavigationService.navigatorKey.currentState;
    if (navigator == null) {
      return;
    }

    if (role == 'soporte_tecnico') {
      navigator.pushNamedAndRemoveUntil(
        RouteNames.supportHome,
        (route) => false,
        arguments: {'support_user': session},
      );
      return;
    }

    if (role == 'administrador' || role == 'admin') {
      navigator.pushNamedAndRemoveUntil(
        RouteNames.adminHome,
        (route) => false,
        arguments: {'admin_user': session},
      );
      return;
    }

    if (role == 'conductor') {
      navigator.pushNamedAndRemoveUntil(
        RouteNames.conductorHome,
        (route) => false,
        arguments: {'conductor_user': session},
      );
      return;
    }

    if (role == 'empresa') {
      navigator.pushNamedAndRemoveUntil(
        RouteNames.companyHome,
        (route) => false,
        arguments: {'user': session},
      );
      return;
    }

    navigator.pushNamedAndRemoveUntil(
      RouteNames.home,
      (route) => false,
      arguments: {'email': session['email'], 'user': session},
    );
  }

  String _roleLabel(String role) {
    return switch (role) {
      'administrador' || 'admin' => 'Administrador',
      'conductor' => 'Conductor',
      'empresa' => 'Empresa',
      'soporte_tecnico' => 'Soporte técnico',
      _ => 'Cliente',
    };
  }
}
