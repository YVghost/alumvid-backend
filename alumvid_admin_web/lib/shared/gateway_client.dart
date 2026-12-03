import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:http/http.dart' as http;

/// Reusable transport. Credentials are attached only to the configured gateway.
/// No automatic mutation retries: a lost response does not imply a lost write.
class GatewayClient extends http.BaseClient {
  static final sessionExpired = ValueNotifier<int>(0);
  GatewayClient({
    required this.origin,
    required this.token,
    required this.unauthorized,
    http.Client? inner,
    this.timeout = const Duration(seconds: 20),
  }) : _inner = inner ?? http.Client();
  final FutureOr<String> Function() origin;
  final Future<String?> Function() token;
  final Future<void> Function() unauthorized;
  final http.Client _inner;
  final Duration timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final gateway = Uri.parse(await origin());
    final own = request.url.origin == gateway.origin;
    final login = request.url.path.endsWith('/auth/login');
    final jwt = own && !login ? await token() : null;
    if ((!own || login) && request.headers.containsKey('Authorization')) {
      request.headers.remove('Authorization');
    }
    if (jwt != null && jwt.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $jwt';
    }
    request.headers.putIfAbsent('Accept', () => 'application/json');
    // Do not forward a bearer token through a redirect, even within the gateway.
    if (own) request.followRedirects = false;
    final response = await _inner.send(request).timeout(timeout);
    final bytes = await response.stream.toBytes().timeout(timeout);
    if (own &&
        !login &&
        response.statusCode == 401 &&
        jwt != null &&
        jwt == await token()) {
      await unauthorized();
      sessionExpired.value++;
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
      request: response.request,
      isRedirect: response.isRedirect,
    );
  }

  @override
  void close() => _inner.close();
}

String httpMessage(int status) => switch (status) {
  400 => 'Revisa los datos enviados.',
  401 => 'Tu sesion vencio. Vuelve a iniciar sesion.',
  403 => 'No tienes permisos para esta operacion.',
  404 => 'No se encontro el registro solicitado.',
  409 => 'La informacion cambio. Actualiza antes de continuar.',
  422 => 'Los datos no cumplen los requisitos de la operacion.',
  429 => 'Demasiadas solicitudes. Espera un momento.',
  500 => 'El servidor no pudo completar la operacion.',
  502 || 503 || 504 => 'El servicio no esta disponible. Intentalo mas tarde.',
  _ => 'No se pudo completar la operacion (HTTP $status).',
};
