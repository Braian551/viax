import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/core/network/app_network_exception.dart';
import 'package:viax/src/core/network/connectivity_service.dart';

class NetworkRequestResult {
  final bool success;
  final Map<String, dynamic>? json;
  final AppNetworkException? error;
  final int? statusCode;

  const NetworkRequestResult._({
    required this.success,
    this.json,
    this.error,
    this.statusCode,
  });

  factory NetworkRequestResult.ok(Map<String, dynamic> json, int statusCode) {
    return NetworkRequestResult._(
      success: true,
      json: json,
      statusCode: statusCode,
    );
  }

  factory NetworkRequestResult.fail(
    AppNetworkException error, {
    int? statusCode,
    Map<String, dynamic>? json,
  }) {
    return NetworkRequestResult._(
      success: false,
      error: error,
      statusCode: statusCode,
      json: json,
    );
  }
}

/// Ejecuta requests HTTP con verificación de internet, timeout y parseo consistente.
class NetworkRequestExecutor {
  const NetworkRequestExecutor();

  Future<NetworkRequestResult> getJson({
    required Uri url,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 15),
    bool requireDataPayload = false,
  }) async {
    return _execute(
      url: url,
      request: (requestHeaders) => http.get(url, headers: requestHeaders),
      headers: headers,
      timeout: timeout,
      requireDataPayload: requireDataPayload,
    );
  }

  Future<NetworkRequestResult> postJson({
    required Uri url,
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 15),
    bool requireDataPayload = false,
  }) async {
    return _execute(
      url: url,
      request: (requestHeaders) =>
          http.post(url, headers: requestHeaders, body: body),
      headers: headers,
      timeout: timeout,
      requireDataPayload: requireDataPayload,
    );
  }

  Future<NetworkRequestResult> putJson({
    required Uri url,
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 15),
    bool requireDataPayload = false,
  }) async {
    return _execute(
      url: url,
      request: (requestHeaders) =>
          http.put(url, headers: requestHeaders, body: body),
      headers: headers,
      timeout: timeout,
      requireDataPayload: requireDataPayload,
    );
  }

  Future<NetworkRequestResult> deleteJson({
    required Uri url,
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 15),
    bool requireDataPayload = false,
  }) async {
    return _execute(
      url: url,
      request: (requestHeaders) =>
          http.delete(url, headers: requestHeaders, body: body),
      headers: headers,
      timeout: timeout,
      requireDataPayload: requireDataPayload,
    );
  }

  Future<NetworkRequestResult> _execute({
    required Uri url,
    required Future<http.Response> Function(Map<String, String> headers)
    request,
    Map<String, String>? headers,
    required Duration timeout,
    required bool requireDataPayload,
  }) async {
    try {
      final hasInternet = await ConnectivityService().hasInternetConnection();
      if (!hasInternet) {
        return NetworkRequestResult.fail(
          const AppNetworkException(
            type: AppNetworkErrorType.offline,
            technicalMessage: 'No internet connection before request',
          ),
        );
      }

      final requestHeaders = await _sessionHeaders(url, headers);
      var response = await request(requestHeaders).timeout(timeout);
      if (response.statusCode == 401 &&
          _isViaxHost(url) &&
          await UserService.refreshAuthorization(
            rejectedAuthorization: requestHeaders['Authorization'],
          )) {
        response = await request(
          await _sessionHeaders(url, headers),
        ).timeout(timeout);
      }

      Map<String, dynamic>? json;
      if (response.body.trim().isNotEmpty) {
        dynamic decoded;
        try {
          decoded = jsonDecode(response.body);
        } on FormatException catch (e) {
          return NetworkRequestResult.fail(
            AppNetworkException(
              type: AppNetworkErrorType.invalidResponse,
              technicalMessage: 'Response is not valid JSON: ${e.message}',
              statusCode: response.statusCode,
            ),
            statusCode: response.statusCode,
          );
        }
        if (decoded is Map<String, dynamic>) {
          json = decoded;
        } else {
          return NetworkRequestResult.fail(
            AppNetworkException(
              type: AppNetworkErrorType.invalidResponse,
              technicalMessage: 'Response is not a JSON object',
              statusCode: response.statusCode,
            ),
            statusCode: response.statusCode,
          );
        }
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final backendMessage = json?['message']?.toString();
        return NetworkRequestResult.fail(
          AppNetworkException.fromStatusCode(
            response.statusCode,
            backendMessage: backendMessage,
          ),
          statusCode: response.statusCode,
          json: json,
        );
      }

      if (json == null) {
        return NetworkRequestResult.fail(
          AppNetworkException(
            type: AppNetworkErrorType.noData,
            technicalMessage: 'Empty body with successful status',
            statusCode: response.statusCode,
          ),
          statusCode: response.statusCode,
        );
      }

      if (requireDataPayload &&
          (!json.containsKey('data') || json['data'] == null)) {
        return NetworkRequestResult.fail(
          AppNetworkException(
            type: AppNetworkErrorType.noData,
            technicalMessage: 'JSON response missing data payload',
            backendMessage: json['message']?.toString(),
            statusCode: response.statusCode,
          ),
          statusCode: response.statusCode,
        );
      }

      return NetworkRequestResult.ok(json, response.statusCode);
    } on TimeoutException catch (e) {
      return NetworkRequestResult.fail(AppNetworkException.fromError(e));
    } catch (e) {
      return NetworkRequestResult.fail(AppNetworkException.fromError(e));
    }
  }

  Future<Map<String, String>> _sessionHeaders(
    Uri url,
    Map<String, String>? headers,
  ) async {
    final merged = <String, String>{...?headers};
    if (_isViaxHost(url)) {
      merged.addAll(UserService.mobileSessionHeaders);
    }
    final hasAuthorization = merged.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (!hasAuthorization && _isViaxHost(url)) {
      merged.addAll(await UserService.sessionAuthorizationHeaders());
    }
    return merged;
  }

  bool _isViaxHost(Uri url) {
    final viaxHosts = AppConfig.baseUrlCandidates
        .map((candidate) => Uri.tryParse(candidate)?.host)
        .whereType<String>()
        .toSet();
    return viaxHosts.contains(url.host);
  }
}
