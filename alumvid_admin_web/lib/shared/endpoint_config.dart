import 'package:flutter/foundation.dart';

class EndpointConfig {
  static String origin(String input, {bool requireTls = false}) {
    final u = Uri.tryParse(input.trim());
    if (u == null ||
        !['http', 'https'].contains(u.scheme) ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        u.hasQuery ||
        u.hasFragment ||
        !['', '/', '/api/v1', '/api/v1/'].contains(u.path)) {
      throw const FormatException(
        'Indica el dominio del API sin credenciales ni rutas adicionales.',
      );
    }
    if (requireTls && u.scheme != 'https') {
      throw const FormatException('Produccion requiere HTTPS.');
    }
    return u.replace(path: '').toString().replaceFirst(RegExp(r'/+$'), '');
  }

  /// Release configuration is evaluated before any saved development override.
  static String productionOrigin(String input) {
    if (input.trim().isEmpty) {
      throw StateError('Release requires HTTPS API_BASE_URL');
    }
    final result = origin(input, requireTls: true);
    final host = Uri.parse(result).host.toLowerCase();
    // Production uses a public DNS gateway, never a service name or literal IP.
    if (!host.contains('.') ||
        host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local') ||
        host.endsWith('.internal') ||
        host.endsWith('.test') ||
        host.contains(':') ||
        RegExp(r'^[0-9.]+$').hasMatch(host)) {
      throw const FormatException(
        'Produccion requiere el dominio publico del API Gateway.',
      );
    }
    return result;
  }

  static Uri websocket(String api, {bool sockJs = false}) {
    const configured = String.fromEnvironment('WS_BASE_URL');
    final originUri = Uri.parse(origin(api));
    const configuredApi = String.fromEnvironment('API_BASE_URL');
    final useConfigured =
        configured.isNotEmpty &&
        configuredApi.isNotEmpty &&
        origin(configuredApi) == origin(api);
    final u = !useConfigured
        ? originUri.replace(scheme: originUri.scheme == 'https' ? 'wss' : 'ws')
        : Uri.parse(configured);
    if (!['ws', 'wss'].contains(u.scheme) ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        u.hasQuery ||
        u.hasFragment ||
        !['', '/'].contains(u.path) ||
        (originUri.scheme == 'https' && u.scheme != 'wss') ||
        (kReleaseMode &&
            (u.host != originUri.host || u.port != originUri.port))) {
      throw const FormatException(
        'WS_BASE_URL requiere un origen WebSocket seguro.',
      );
    }
    return u.replace(
      path: sockJs ? '/ws-logistica/websocket' : '/ws-logistica',
    );
  }

  static const webBaseUrl = String.fromEnvironment(
    'WEB_BASE_URL',
    defaultValue: 'https://app.mateovghost.com',
  );
  static bool get production =>
      kReleaseMode && const String.fromEnvironment('APP_ENV') == 'production';
}
