import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../firebase_options.dart';
import '../../../global/services/auth/user_service.dart';
import '../../../global/services/local_notification_service.dart';
import '../../../global/services/app_user_settings_service.dart';
import 'notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final title = _resolveNotificationTitle(message);
  final body = _resolveNotificationBody(message);

  // Para mensajes con payload "notification", Android suele mostrarlos
  // automáticamente en background/terminada. Solo forzamos local cuando
  // viene data-only para asegurar entrega fuera de la app.
  if (message.notification != null) {
    return;
  }

  if ((title ?? '').isEmpty && (body ?? '').isEmpty) {
    return;
  }

  await LocalNotificationService.initialize();
  await LocalNotificationService.showNotification(
    title: title ?? 'Nueva notificación',
    body: body ?? '',
    payload: _resolveNotificationPayload(message),
    channelId: _resolveChannelId(message),
    channelName: _resolveChannelName(message),
    channelDescription: _resolveChannelDescription(message),
    notificationId: _resolveNotificationId(message),
  );
}

String? _resolveNotificationTitle(RemoteMessage message) {
  return message.notification?.title ??
      message.data['title']?.toString() ??
      message.data['notification_title']?.toString();
}

String? _resolveNotificationBody(RemoteMessage message) {
  return message.notification?.body ??
      message.data['body']?.toString() ??
      message.data['message']?.toString() ??
      message.data['notification_body']?.toString();
}

String _resolveNotificationPayload(RemoteMessage message) {
  return jsonEncode(message.data);
}

int _resolveNotificationId(RemoteMessage message) {
  final notificationId = int.tryParse(message.data['notification_id']?.toString() ?? '');
  if (notificationId != null && notificationId > 0) return notificationId % 0x7fffffff;
  final messageIdNum = int.tryParse(message.messageId ?? '');
  if (messageIdNum != null) return messageIdNum % 0x7fffffff;

  final dataMessageId = int.tryParse(message.data['message_id']?.toString() ?? '');
  if (dataMessageId != null) return dataMessageId % 0x7fffffff;

  return DateTime.now().millisecondsSinceEpoch ~/ 1000;
}

String _resolveChannelId(RemoteMessage message) {
  final type = (message.data['tipo'] ?? message.data['type'])?.toString().toLowerCase();
  if (type == 'chat' || type == 'chat_message') {
    return 'chat_messages';
  }
  if (type == 'trip_request') return 'trip_requests';
  return 'viax_events';
}

String _resolveChannelName(RemoteMessage message) {
  final channelId = _resolveChannelId(message);
  if (channelId == 'chat_messages') {
    return 'Mensajes de Chat';
  }
  if (channelId == 'trip_requests') return 'Solicitudes de Viaje';
  return 'Eventos Viax';
}

String _resolveChannelDescription(RemoteMessage message) {
  final channelId = _resolveChannelId(message);
  if (channelId == 'chat_messages') {
    return 'Notificaciones de nuevos mensajes durante viajes';
  }
  if (channelId == 'trip_requests') return 'Alertas de nuevas solicitudes para conductores';
  return 'Eventos de viajes, pagos y documentos';
}

class PushNotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final StreamController<RemoteMessage> _onMessageController =
      StreamController<RemoteMessage>.broadcast();
  static final StreamController<RemoteMessage> _onNotificationTapController =
      StreamController<RemoteMessage>.broadcast();

  static bool _initialized = false;
  static StreamSubscription<void>? _sessionSubscription;
  static int? _currentUserId;
  static bool _isSyncingToken = false;
  static Timer? _retryTimer;
  static String? _lastRegisteredToken;
  static int? _lastRegisteredUserId;
  static String? _lastUnregisteredToken;
  static int? _lastUnregisteredUserId;
  static int _registrationGeneration = 0;
  static int _retryAttempts = 0;
  static Timer? _unregisterRetryTimer;
  static int _unregisterRetryAttempts = 0;

  static Stream<RemoteMessage> get onMessage => _onMessageController.stream;
  static Stream<RemoteMessage> get onNotificationTap =>
      _onNotificationTapController.stream;

  static Future<void> initialize() async {
    if (_initialized) return;

    // La sesión puede activarse después del arranque, para cualquier rol.
    _sessionSubscription ??= UserService.onSessionActivated.listen((_) {
      unawaited(syncForCurrentSession().catchError((Object _) {
        debugPrint('No se pudo sincronizar el push al iniciar sesión.');
      }));
    });
    UserService.beforeSessionClear = (userId) => unregisterCurrentDevice(userId: userId);

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
    } catch (_) {
      debugPrint('No se pudo solicitar el permiso de notificaciones.');
    }

    try {
      await _messaging.setAutoInitEnabled(true);
    } catch (_) {
      debugPrint('No se pudo activar la inicialización automática de FCM.');
    }

    // En iOS la notificación local muestra los mensajes en primer plano.
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    try {
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: !isIOS,
        badge: !isIOS,
        sound: !isIOS,
      );
    } catch (_) {
      debugPrint('No se pudo configurar la presentación de notificaciones.');
    }

    FirebaseMessaging.onMessage.listen((message) async {
      _onMessageController.add(message);

      final title = _resolveNotificationTitle(message);
      final body = _resolveNotificationBody(message);

      if ((title ?? '').isNotEmpty || (body ?? '').isNotEmpty) {
        await LocalNotificationService.showNotification(
          title: title ?? 'Nueva notificación',
          body: body ?? '',
          payload: _resolveNotificationPayload(message),
          channelId: _resolveChannelId(message),
          channelName: _resolveChannelName(message),
          channelDescription: _resolveChannelDescription(message),
          notificationId: _resolveNotificationId(message),
        );
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _onMessageController.add(message);
      _onNotificationTapController.add(message);
    });

    RemoteMessage? initialMessage;
    try {
      initialMessage = await _messaging.getInitialMessage();
    } catch (_) {
      debugPrint('No se pudo recuperar la notificación inicial.');
    }
    if (initialMessage != null) {
      final message = initialMessage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _onMessageController.add(message);
        _onNotificationTapController.add(message);
      });
    }

    _messaging.onTokenRefresh.listen((token) async {
      try {
        final generation = _registrationGeneration;
        final session = await UserService.getActiveSession();
        final rawId = session?['id'];
        final userId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
        if (userId == null || userId <= 0) return;
        if (!await AppUserSettingsService.isNotificationsEnabled()) {
          await unregisterCurrentDevice(userId: userId, token: token);
          return;
        }
        if (generation != _registrationGeneration) return;
        final activeGeneration = _activateRegistration(userId);
        await _registerTokenWithRetry(
          userId: userId,
          token: token,
          generation: activeGeneration,
        );
      } catch (_) {
        debugPrint('No se pudo sincronizar el token push actualizado.');
      }
    });

    _initialized = true;
  }

  static Future<void> syncForCurrentSession() async {
    final session = await UserService.getActiveSession();
    final rawUserId = session?['id'];
    final userId = rawUserId is int
        ? rawUserId
        : int.tryParse(rawUserId?.toString() ?? '');

    if (userId == null || userId <= 0) {
      return;
    }

    if (!await AppUserSettingsService.isNotificationsEnabled()) {
      await unregisterCurrentDevice(userId: userId);
      return;
    }

    await registerCurrentDeviceForUser(userId);
  }

  static Future<String?> _getAvailableToken() async {
    final isApple = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);
    try {
      // Firebase requiere el token APNs antes de solicitar el token FCM en Apple.
      if (isApple && await _messaging.getAPNSToken() == null) return null;
      return await _messaging.getToken();
    } on FirebaseException catch (e) {
      if (e.code == 'apns-token-not-set') return null;
      rethrow;
    }
  }

  static Future<void> registerCurrentDeviceForUser(int userId) async {
    if (userId <= 0 || UserService.isClearingSession) return;
    final previousGeneration = _registrationGeneration;
    if (!await AppUserSettingsService.isNotificationsEnabled() || UserService.isClearingSession ||
        previousGeneration != _registrationGeneration) {
      return;
    }
    final generation = _activateRegistration(userId);

    if (_isSyncingToken) {
      _scheduleRetry(userId);
      return;
    }

    _isSyncingToken = true;
    try {
      final token = await _getAvailableToken();
      if (generation != _registrationGeneration || _currentUserId != userId) return;
      if (token == null || token.isEmpty) {
        _scheduleRetry(userId);
        return;
      }

      await _registerTokenWithRetry(
        userId: userId,
        token: token,
        generation: generation,
      );
    } catch (_) {
      debugPrint('No se pudo obtener el token FCM.');
      _scheduleRetry(userId);
    } finally {
      _isSyncingToken = false;
    }
  }

  static int _activateRegistration(int userId) {
    _unregisterRetryTimer?.cancel();
    _unregisterRetryTimer = null;
    _unregisterRetryAttempts = 0;
    if (_currentUserId != userId) {
      _registrationGeneration++;
      _currentUserId = userId;
      _lastRegisteredUserId = null;
      _lastRegisteredToken = null;
    }
    return _registrationGeneration;
  }

  static Future<void> _registerTokenWithRetry({
    required int userId,
    required String token,
    required int generation,
  }) async {
    if (generation != _registrationGeneration || _currentUserId != userId) return;
    if (_lastRegisteredUserId == userId && _lastRegisteredToken == token) {
      return;
    }

    Map<String, dynamic>? lastResult;
    for (var attempt = 1; attempt <= 3; attempt++) {
      if (generation != _registrationGeneration || _currentUserId != userId) return;
      final result = await NotificationService.registerPushToken(
        userId: userId,
        token: token,
        plataforma: _platformName(),
        deviceName: 'Flutter App',
      );

      if (result['success'] == true) {
        if (generation != _registrationGeneration || _currentUserId != userId) {
          if (_currentUserId != userId) await _unregisterTokenForUser(userId, token);
          return;
        }
        _lastUnregisteredUserId = null;
        _lastUnregisteredToken = null;
        _retryAttempts = 0;
        _lastRegisteredUserId = userId;
        _lastRegisteredToken = token;
        _retryTimer?.cancel();
        _retryTimer = null;
        debugPrint('✅ [PushNotificationService] Token push sincronizado correctamente');
        return;
      }

      lastResult = result;
      if (attempt < 3) {
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }

    final error = lastResult?['error']?.toString() ?? 'Error desconocido';
    final errorType = lastResult?['error_type']?.toString() ?? 'unknown';
    debugPrint(
      '⚠️ [PushNotificationService] No se pudo registrar token push '
      '(tipo=$errorType): $error',
    );
    _scheduleRetry(userId);
  }

  static void _scheduleRetry(int userId) {
    if (_currentUserId != userId) return;
    _retryTimer?.cancel();
    const delays = [20, 40, 80, 160, 300];
    final index = _retryAttempts < delays.length ? _retryAttempts : delays.length - 1;
    _retryAttempts++;
    _retryTimer = Timer(Duration(seconds: delays[index]), () {
      registerCurrentDeviceForUser(userId);
    });
  }

  static Future<void> unregisterCurrentDevice({int? userId, String? token}) async {
    final resolvedUserId = userId ?? _currentUserId ?? _lastRegisteredUserId;
    if (resolvedUserId == null || resolvedUserId <= 0) return;

    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempts = 0;
    final generation = ++_registrationGeneration;
    _unregisterRetryTimer?.cancel();
    if (_currentUserId == resolvedUserId) _currentUserId = null;

    try {
      final registeredToken = _lastRegisteredUserId == resolvedUserId
          ? _lastRegisteredToken
          : null;
      final availableToken = token ?? registeredToken ?? await _getAvailableToken();
      if (generation != _registrationGeneration) return;
      if (availableToken == null || availableToken.isEmpty) {
        _scheduleUnregisterRetry(resolvedUserId);
        return;
      }
      final success = await _unregisterTokenForUser(resolvedUserId, availableToken);
      if (generation != _registrationGeneration) {
        if (success && _currentUserId == resolvedUserId) {
          await registerCurrentDeviceForUser(resolvedUserId);
        }
        return;
      }
      if (!success) _scheduleUnregisterRetry(resolvedUserId);
    } catch (_) {
      debugPrint('No se pudo desactivar el token push de este dispositivo.');
      if (generation == _registrationGeneration) _scheduleUnregisterRetry(resolvedUserId);
    }
  }

  static void _scheduleUnregisterRetry(int userId) {
    _unregisterRetryTimer?.cancel();
    const delays = [20, 40, 80, 160, 300];
    final index = _unregisterRetryAttempts < delays.length
        ? _unregisterRetryAttempts
        : delays.length - 1;
    _unregisterRetryAttempts++;
    _unregisterRetryTimer = Timer(Duration(seconds: delays[index]), () async {
      try {
        final session = await UserService.getActiveSession();
        final rawId = session?['id'];
        final activeId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
        if (activeId == userId && !await AppUserSettingsService.isNotificationsEnabled()) {
          await unregisterCurrentDevice(userId: userId);
        }
      } catch (_) {
        debugPrint('No se pudo reintentar la desactivación del token push.');
      }
    });
  }

  static Future<bool> _unregisterTokenForUser(int userId, String token) async {
    if (_lastUnregisteredUserId == userId && _lastUnregisteredToken == token) return true;
    final result = await NotificationService.unregisterPushToken(
      userId: userId,
      token: token,
    );
    if (result['success'] != true) {
      debugPrint('No se pudo desactivar el token push en el servidor.');
      return false;
    }
    _lastUnregisteredUserId = userId;
    _lastUnregisteredToken = token;
    if (_lastRegisteredUserId == userId && _lastRegisteredToken == token) {
      _lastRegisteredUserId = null;
      _lastRegisteredToken = null;
    }
    _unregisterRetryAttempts = 0;
    return true;
  }

  static String _platformName() {
    if (kIsWeb) {
      return 'web';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      default:
        return 'android';
    }
  }
}
