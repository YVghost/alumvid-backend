import 'push_service.dart';
import 'dart:async';
import '../shared/gateway_client.dart';
import '../shared/endpoint_config.dart';
import '../shared/token_storage.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/audit_event.dart';
import '../models/chofer.dart';
import '../models/despacho.dart';
import '../models/movimiento.dart';
import '../models/producto.dart';
import '../models/ruta.dart';
import '../models/telemetria.dart';
import '../models/user.dart';
import '../models/pedido_comercial.dart';
import '../models/retazo_pieza.dart';
import '../models/espacio_ubicacion.dart';

class ApiService {
  static final currentIdentity = ValueNotifier<AppUser?>(null);
  static final _clients = Expando<http.Client>();
  static http.Client get client => _clients[Zone.current] ??= GatewayClient(
    origin: getBaseHost,
    token: getToken,
    unauthorized: clearLocalSession,
  );
  static const String _prefHostKey = 'server_host_custom';
  static const String _prefTokenKey = 'admin_auth_token';
  static const String _prefUserKey = 'admin_user_data';

  // Obtiene el host base (configurable en settings o automatico)
  static Future<String> getBaseHost() async {
    if (kReleaseMode && !kIsWeb) {
      return EndpointConfig.productionOrigin(
        const String.fromEnvironment('API_BASE_URL'),
      );
    }
    final prefs = await SharedPreferences.getInstance();
    final customHost = prefs.getString(_prefHostKey);
    if (customHost != null &&
        customHost.trim().isNotEmpty &&
        !(kIsWeb && EndpointConfig.production)) {
      return EndpointConfig.origin(
        customHost,
        requireTls: EndpointConfig.production,
      );
    }
    const explicit = String.fromEnvironment('API_BASE_URL');
    const legacy = String.fromEnvironment('API_HOST');
    const configured = explicit != '' ? explicit : legacy;
    if (configured.isNotEmpty) {
      return EndpointConfig.origin(
        configured,
        requireTls: EndpointConfig.production,
      );
    }

    // Panel web: se sirve detras del proxy que expone el gateway en el mismo
    // origen (/api, /ws-logistica), asi que basta con el origen de la pagina.
    if (kIsWeb) {
      final base = Uri.base;
      if (base.scheme == 'http' || base.scheme == 'https') {
        return base.origin;
      }
      return 'http://localhost:8080';
    }

    // Fuera del navegador (pruebas en la VM de Dart): gateway local.
    return 'http://localhost:8080';
  }

  static Future<void> setBaseHost(String host) async {
    final prefs = await SharedPreferences.getInstance();
    if (host.trim().isEmpty) {
      await prefs.remove(_prefHostKey);
      return;
    }
    await prefs.setString(
      _prefHostKey,
      EndpointConfig.origin(host, requireTls: EndpointConfig.production),
    );
  }

  static Future<String> getApiBase() async {
    final host = await getBaseHost();
    return '$host/api/v1';
  }

  static Future<void> setToken(String token) =>
      TokenStorage.write(_prefTokenKey, token);

  static Future<void> clearLocalSession() async {
    await TokenStorage.delete(_prefTokenKey);
    await TokenStorage.delete('auth_token');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefUserKey);
  }

  static Future<String?> getToken() async {
    return TokenStorage.read(_prefTokenKey);
  }

  static Future<AppUser?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefUserKey);
    final token = await getToken();
    if (raw != null && token != null && token.isNotEmpty) {
      try {
        final host = await getBaseHost();
        final url = Uri.parse('$host/api/auth/me');
        final res = await client
            .get(
              url,
              headers: {
                'Authorization': 'Bearer $token',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final user = AppUser.fromJson(data);
          currentIdentity.value = user;
          return user;
        } else {
          // Token expirado o revocado en el backend: limpiar sesión automáticamente
          if (res.statusCode == 401) await clearLocalSession();
          return null;
        }
      } catch (_) {
        // En caso de fallo o timeout de red con token dudoso
        return null;
      }
    }
    return null;
  }

  static Future<Map<String, String>> _headers() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // =========================================================================
  // 1. AUTENTICACION
  // =========================================================================

  static Future<AppUser> login(
    String identificationOrEmail,
    String password,
  ) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/auth/login');

    final response = await client
        .post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'identification': identificationOrEmail,
            'email': identificationOrEmail,
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 10));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final token = data['token'] ?? data['accessToken'] ?? '';
      final user = AppUser.fromJson(data);

      if (!user.isAdmin) {
        throw Exception(
          'Acceso restringido: Esta aplicación es exclusiva para usuarios con rol ADMINISTRADOR.',
        );
      }

      final prefs = await SharedPreferences.getInstance();
      await TokenStorage.write(_prefTokenKey, token.toString());
      await prefs.setString(
        _prefUserKey,
        jsonEncode(
          Map<String, dynamic>.from(data)
            ..remove('token')
            ..remove('accessToken'),
        ),
      );

      return user;
    } else {
      String mensaje = 'Credenciales inválidas.';
      try {
        final err = jsonDecode(response.body);
        mensaje = err['message'] ?? err['error'] ?? mensaje;
      } catch (_) {}
      throw Exception(mensaje);
    }
  }

  static Future<void> cambiarPassword(
    String currentPassword,
    String newPassword,
  ) async {
    final apiBase = await getApiBase();
    final res = await client
        .post(
          Uri.parse('$apiBase/auth/password'),
          headers: await _headers(),
          body: jsonEncode({
            'currentPassword': currentPassword,
            'newPassword': newPassword,
          }),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 204) {
      throw Exception(
        'No se pudo cambiar la contraseña (HTTP ${res.statusCode}).',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage.delete(_prefTokenKey);
    await prefs.remove(_prefUserKey);
  }

  static Future<void> logout() async {
    await PushService.disable();
    try {
      final apiBase = await getApiBase();
      final url = Uri.parse('$apiBase/auth/logout');
      final headers = await _headers();
      await client
          .post(url, headers: headers)
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage.delete(_prefTokenKey);
    await prefs.remove(_prefUserKey);
  }

  // =========================================================================
  // 2. LOGISTICA: RUTAS, PEDIDOS Y CHOFERES
  // =========================================================================

  static Future<List<Ruta>> obtenerRutas() async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas');
    final headers = await _headers();

    final response = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) {
      final List<dynamic> list = jsonDecode(response.body);
      return list.map((r) => Ruta.fromJson(r)).toList();
    }
    throw Exception('Error al obtener rutas: ${response.statusCode}');
  }

  static Future<Ruta> obtenerRutaPorId(String id) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas/$id');
    final headers = await _headers();

    final response = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    throw Exception('Error al obtener detalle de ruta: ${response.statusCode}');
  }

  static Future<List<Chofer>> obtenerChoferes() async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/choferes');
    final headers = await _headers();

    final response = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      final List<dynamic> list = jsonDecode(response.body);
      return list.map((c) => Chofer.fromJson(c)).toList();
    }
    throw Exception('Error al listar choferes');
  }

  static Future<Ruta> eliminarDestinoRuta(
    String rutaId,
    String despachoId,
  ) async {
    final apiBase = await getApiBase();
    final url = Uri.parse(
      '$apiBase/logistica/rutas/$rutaId/destinos/$despachoId',
    );
    final headers = await _headers();

    final response = await client
        .delete(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(err['message'] ?? 'Error al eliminar destino');
  }

  static Future<Ruta> optimizarRutaChofer(
    String rutaId, {
    required double latitud,
    required double longitud,
  }) async {
    final apiBase = await getApiBase();
    final url = Uri.parse(
      '$apiBase/logistica/rutas/$rutaId/optimizar-chofer?latitud=$latitud&longitud=$longitud',
    );
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(err['message'] ?? 'Error al optimizar ruta del chofer');
  }

  static Future<Ruta> asignarChoferRuta(String rutaId, String? choferId) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas/$rutaId/chofer');
    final headers = await _headers();

    final response = await client
        .put(url, headers: headers, body: jsonEncode({'choferId': choferId}))
        .timeout(const Duration(seconds: 8));

    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(err['message'] ?? 'Error al reasignar chofer');
  }

  static Future<Ruta> iniciarRuta(String rutaId) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas/$rutaId/iniciar');
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(err['message'] ?? 'Error al iniciar ruta');
  }

  static Future<Ruta> completarRuta(String rutaId) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas/$rutaId/completar');
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(
      err['message'] ?? err['error'] ?? 'Error al completar ruta',
    );
  }

  static Future<Ruta> cancelarRuta(String rutaId, String motivo) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas/$rutaId/cancelar');
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers, body: jsonEncode({'motivo': motivo}))
        .timeout(const Duration(seconds: 8));

    if (response.statusCode == 200) {
      return Ruta.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(err['message'] ?? 'Error al cancelar ruta');
  }

  static Future<void> eliminarRuta(String rutaId) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/rutas/$rutaId');
    final headers = await _headers();

    final response = await client
        .delete(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200 && response.statusCode != 204) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Error al eliminar la hoja de ruta');
    }
  }

  static Future<void> aceptarInicioRuta(String despachoId) async {
    final apiBase = await getApiBase();
    final url = Uri.parse(
      '$apiBase/logistica/despachos/$despachoId/aceptar-inicio',
    );
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Error al aceptar e iniciar ruta');
    }
  }

  static Future<void> cancelarDespacho(String despachoId, String motivo) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/despachos/$despachoId/cancelar');
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers, body: jsonEncode({'motivo': motivo}))
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Error al cancelar despacho');
    }
  }

  static Future<void> reintentarParada(String despachoId) async {
    final apiBase = await getApiBase();
    final url = Uri.parse(
      '$apiBase/logistica/despachos/$despachoId/reintentar',
    );
    final headers = await _headers();

    final response = await client
        .post(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200 && response.statusCode != 201) {
      final err = jsonDecode(response.body);
      throw Exception(err['message'] ?? 'Error al reactivar la parada');
    }
  }

  static Future<Despacho> cerrarEntrega({
    required String despachoId,
    required String fotoPodUrl,
    required String firmaUrl,
    required double latitud,
    required double longitud,
    String? comentarios,
  }) async {
    final apiBase = await getApiBase();
    final url = Uri.parse(
      '$apiBase/logistica/despachos/$despachoId/cerrar-entrega',
    );
    final headers = await _headers();

    final response = await client
        .post(
          url,
          headers: headers,
          body: jsonEncode({
            'fotoPodUrl': fotoPodUrl,
            'firmaUrl': firmaUrl,
            'latitud': latitud,
            'longitud': longitud,
            'comentarios': comentarios,
          }),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode == 200) {
      return Despacho.fromJson(jsonDecode(response.body));
    }
    final err = jsonDecode(response.body);
    throw Exception(err['message'] ?? 'Error al cerrar entrega e-PoD');
  }

  static Future<Map<String, dynamic>> obtenerEvidenciaPod(
    String despachoId,
  ) async {
    final apiBase = await getApiBase();
    final url = Uri.parse('$apiBase/logistica/despachos/$despachoId/evidencia');
    final headers = await _headers();

    final response = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    throw Exception('Error al consultar evidencia e-PoD');
  }

  static Future<List<TelemetriaGps>> obtenerTelemetriaActiva() async {
    try {
      final apiBase = await getApiBase();
      final url = Uri.parse('$apiBase/logistica/telemetria/activa');
      final headers = await _headers();
      final response = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list
            .map((item) => TelemetriaGps.fromJson(item as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  // Trazar ruta real con OSRM
  static Future<List<List<double>>> trazarRutaVial(
    double origLat,
    double origLon,
    double destLat,
    double destLon,
  ) async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$origLon,$origLat;$destLon,$destLat?overview=full&geometries=geojson',
      );
      final res = await client.get(url).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final coords = routes[0]['geometry']['coordinates'] as List<dynamic>;
          return coords
              .map((c) => [(c[1] as num).toDouble(), (c[0] as num).toDouble()])
              .toList();
        }
      }
    } catch (_) {}
    return [
      [origLat, origLon],
      [destLat, destLon],
    ];
  }

  // =========================================================================
  // 3. INVENTARIO & BODEGA (/api/products)
  // =========================================================================

  static Future<Map<String, dynamic>> obtenerProductos({
    String q = '',
    String category = '',
    bool lowStock = false,
    bool includeInactive = false,
    int page = 0,
    int size = 20,
  }) async {
    final host = await getBaseHost();
    final params = URLSearchParams({
      'q': q,
      'category': category,
      'lowStock': lowStock.toString(),
      'includeInactive': includeInactive.toString(),
      'page': page.toString(),
      'size': size.toString(),
    });

    final url = Uri.parse('$host/api/products?$params');
    final headers = await _headers();

    final res = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final List<dynamic> itemsRaw = data['items'] ?? [];
      final productos = itemsRaw.map((p) => Producto.fromJson(p)).toList();
      return {
        'items': productos,
        'total':
            int.tryParse(data['total']?.toString() ?? '') ?? productos.length,
      };
    }
    throw Exception('Error al consultar inventario');
  }

  static Future<Producto> crearProducto(Map<String, dynamic> datos) async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/products');
    final headers = await _headers();

    final res = await client
        .post(url, headers: headers, body: jsonEncode(datos))
        .timeout(const Duration(seconds: 10));

    if (res.statusCode == 200 || res.statusCode == 201) {
      return Producto.fromJson(jsonDecode(res.body));
    }
    final err = jsonDecode(res.body);
    throw Exception(err['message'] ?? 'Error al crear producto');
  }

  static Future<Producto> actualizarProducto(
    String id,
    Map<String, dynamic> datos,
  ) async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/products/$id');
    final headers = await _headers();

    final res = await client
        .put(url, headers: headers, body: jsonEncode(datos))
        .timeout(const Duration(seconds: 10));

    if (res.statusCode == 200) {
      return Producto.fromJson(jsonDecode(res.body));
    }
    final err = jsonDecode(res.body);
    throw Exception(err['message'] ?? 'Error al actualizar producto');
  }

  static Future<MovimientoInventario> registrarMovimiento(
    String productoId, {
    required String type,
    required double quantity,
    required String reason,
    String reference = '',
  }) async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/products/$productoId/movements');
    final headers = await _headers();

    final body = {
      'requestId': 'req-${DateTime.now().microsecondsSinceEpoch}',
      'type': type,
      'quantity': quantity,
      'reason': reason,
      'reference': reference,
    };

    final res = await client
        .post(url, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));

    if (res.statusCode == 200 || res.statusCode == 201) {
      return MovimientoInventario.fromJson(jsonDecode(res.body));
    }
    final err = jsonDecode(res.body);
    throw Exception(err['message'] ?? 'Error al registrar movimiento');
  }

  static Future<List<MovimientoInventario>> obtenerMovimientos(
    String productoId, {
    int page = 0,
    int size = 20,
  }) async {
    final host = await getBaseHost();
    final url = Uri.parse(
      '$host/api/products/$productoId/movements?page=$page&size=$size',
    );
    final headers = await _headers();

    final res = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final List<dynamic> items = data['items'] ?? [];
      return items.map((m) => MovimientoInventario.fromJson(m)).toList();
    }
    throw Exception('Error al obtener movimientos del producto');
  }

  static Future<List<MovimientoInventario>> obtenerMovimientosInventarioGlobal({
    DateTime? from,
    DateTime? to,
    String type = '',
    String q = '',
    int page = 0,
    int size = 150,
  }) async {
    final host = await getBaseHost();
    final queryParams = <String, String>{
      'page': page.toString(),
      'size': size.toString(),
    };
    if (from != null) queryParams['from'] = from.toIso8601String();
    if (to != null) queryParams['to'] = to.toIso8601String();
    if (type.isNotEmpty && type != 'TODOS') queryParams['type'] = type;
    if (q.isNotEmpty) queryParams['q'] = q;

    final uri = Uri.parse(
      '$host/api/products/movements',
    ).replace(queryParameters: queryParams);
    final headers = await _headers();

    final res = await client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final List<dynamic> items = data['items'] ?? [];
      return items.map((m) => MovimientoInventario.fromJson(m)).toList();
    }
    throw Exception('Error al obtener auditoría de movimientos de inventario');
  }

  // =========================================================================
  // 4. USUARIOS & CÉDULAS RBAC (/api/admin/users y /api/admin/audit)
  // =========================================================================

  static Future<List<AppUser>> obtenerUsuariosAdmin() async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/admin/users');
    final headers = await _headers();

    final res = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final List<dynamic> list = jsonDecode(res.body);
      return list.map((u) => AppUser.fromJson(u)).toList();
    }
    throw Exception('Error al obtener lista de usuarios');
  }

  static Future<AppUser> crearUsuario({
    required String identification,
    required String fullName,
    required String email,
    String? telefono,
    required List<String> roles,
    List<String>? additionalPermissions,
    required String temporaryPassword,
  }) async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/admin/users');
    final headers = await _headers();

    final body = {
      'identification': identification,
      'fullName': fullName,
      'email': email,
      'telefono': telefono ?? '',
      'roles': roles,
      'additionalPermissions': ?additionalPermissions,
      'temporaryPassword': temporaryPassword,
    };

    final res = await client
        .post(url, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200 || res.statusCode == 201) {
      return AppUser.fromJson(jsonDecode(res.body));
    }
    final err = jsonDecode(res.body);
    throw Exception(err['message'] ?? 'Error al crear usuario');
  }

  static Future<AppUser> actualizarUsuario(
    String id, {
    required String fullName,
    String? telefono,
    required List<String> roles,
    List<String>? additionalPermissions,
    required bool active,
  }) async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/admin/users/$id');
    final headers = await _headers();

    final body = {
      'fullName': fullName,
      'telefono': telefono ?? '',
      'roles': roles,
      'additionalPermissions': ?additionalPermissions,
      'active': active,
    };

    final res = await client
        .put(url, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      return AppUser.fromJson(jsonDecode(res.body));
    }
    final err = jsonDecode(res.body);
    throw Exception(err['message'] ?? 'Error al actualizar usuario');
  }

  static Future<void> restablecerContrasenaUsuario(
    String id,
    String temporaryPassword,
  ) async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/admin/users/$id/password');
    final headers = await _headers();

    final res = await client
        .post(
          url,
          headers: headers,
          body: jsonEncode({'temporaryPassword': temporaryPassword}),
        )
        .timeout(const Duration(seconds: 10));

    if (res.statusCode != 200 && res.statusCode != 204) {
      final err = jsonDecode(res.body);
      throw Exception(err['message'] ?? 'Error al restablecer contraseña');
    }
  }

  static Future<void> notificarSesionRevocada(String userId) async {
    try {
      final apiBase = await getApiBase();
      final url = Uri.parse(
        '$apiBase/logistica/notificaciones/sesion-revocada',
      );
      final headers = await _headers();
      await client
          .post(url, headers: headers, body: jsonEncode({'userId': userId}))
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  static Future<void> eliminarUsuario(
    String id, {
    bool esChofer = false,
  }) async {
    final host = await getBaseHost();
    final headers = await _headers();

    final url = Uri.parse('$host/api/admin/users/$id');
    final res = await client
        .delete(url, headers: headers)
        .timeout(const Duration(seconds: 10));

    if (res.statusCode != 200 && res.statusCode != 204) {
      try {
        final err = jsonDecode(res.body);
        throw Exception(err['message'] ?? 'Error al eliminar usuario');
      } catch (e) {
        if (e is Exception) rethrow;
        throw Exception('Error al eliminar usuario');
      }
    }
  }

  static Future<List<EventoAuditoria>> obtenerAuditoriaSeguridad() async {
    final host = await getBaseHost();
    final url = Uri.parse('$host/api/admin/audit');
    final headers = await _headers();

    final res = await client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200) {
      final List<dynamic> list = jsonDecode(res.body);
      return list.map((a) => EventoAuditoria.fromJson(a)).toList();
    }
    throw Exception('Error al obtener bitácora de auditoría');
  }

  // =========================================================================
  // INTEGRACIÓN MICROSERVICIOS WILSON: PEDIDOS, RETAZOS Y UBICACIONES
  // =========================================================================

  static Future<List<PedidoComercial>> obtenerPedidosComerciales({
    String state = '',
    String q = '',
    int page = 0,
    int size = 50,
  }) async {
    try {
      final host = await getBaseHost();
      final query = URLSearchParams({
        if (state.isNotEmpty) 'state': state,
        if (q.isNotEmpty) 'q': q,
        'page': page.toString(),
        'size': size.toString(),
      }).toString();
      final url = Uri.parse('$host/api/pedidos/orders?$query');
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final List<dynamic> items = data['items'] ?? [];
        return items.map((i) => PedidoComercial.fromJson(i)).toList();
      }
      throw Exception(
        'No se pudo consultar el servicio (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      throw Exception('Consulta no disponible: $e');
    }
  }

  static Future<List<ClienteComercial>> obtenerClientesComerciales({
    String q = '',
    int size = 100,
  }) async {
    try {
      final host = await getBaseHost();
      final url = Uri.parse(
        '$host/api/pedidos/clients?q=${Uri.encodeComponent(q)}&size=$size',
      );
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final List<dynamic> items = data['items'] ?? [];
        return items.map((i) => ClienteComercial.fromJson(i)).toList();
      }
      throw Exception(
        'No se pudo consultar el servicio (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      throw Exception('Consulta no disponible: $e');
    }
  }

  static Future<List<ProductoRetazo>> obtenerProductosRetazos({
    String q = '',
    int page = 0,
    int size = 50,
  }) async {
    try {
      final host = await getBaseHost();
      final url = Uri.parse(
        '$host/api/retazos/products?q=${Uri.encodeComponent(q)}&page=$page&size=$size',
      );
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final List<dynamic> items = data['items'] ?? [];
        return items.map((i) => ProductoRetazo.fromJson(i)).toList();
      }
      throw Exception(
        'No se pudo consultar el servicio (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      throw Exception('Consulta no disponible: $e');
    }
  }

  static Future<List<PiezaRetazo>> obtenerPiezasRetazo(
    String productoId, {
    String state = 'DISPONIBLE',
  }) async {
    try {
      final host = await getBaseHost();
      final url = Uri.parse(
        '$host/api/retazos/products/$productoId/pieces?state=$state&size=50',
      );
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final List<dynamic> items = data['items'] ?? [];
        return items.map((i) => PiezaRetazo.fromJson(i)).toList();
      }
      throw Exception(
        'No se pudo consultar el servicio (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      throw Exception('Consulta no disponible: $e');
    }
  }

  static Future<List<PiezaRetazo>> obtenerSugerenciasCorte(
    String productoId,
    double extent,
  ) async {
    try {
      final host = await getBaseHost();
      final url = Uri.parse(
        '$host/api/retazos/products/$productoId/suggestions?extent=$extent',
      );
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List<dynamic> items = jsonDecode(res.body);
        return items.map((i) => PiezaRetazo.fromJson(i)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>> cortarPiezaRetazo({
    required String productoId,
    required String pieceId,
    double? usedLengthM,
    double? usedWidthCm,
    double? wasteLengthM,
    double? wasteWidthCm,
    required String reason,
  }) async {
    final host = await getBaseHost();
    final url = Uri.parse(
      '$host/api/retazos/products/$productoId/pieces/$pieceId/cut',
    );
    final headers = await _headers();
    headers['Content-Type'] = 'application/json';

    final random = math.Random();
    String hex(int len) =>
        List.generate(len, (_) => random.nextInt(16).toRadixString(16)).join();
    final reqId =
        '${hex(8)}-${hex(4)}-4${hex(3)}-${(random.nextInt(4) + 8).toRadixString(16)}${hex(3)}-${hex(12)}';

    final Map<String, dynamic> body = {
      'requestId': reqId,
      'reason': reason.trim(),
    };
    if (usedLengthM != null && usedLengthM > 0) {
      body['usedLengthM'] = usedLengthM;
      body['wasteLengthM'] = wasteLengthM ?? 0.0;
    }
    if (usedWidthCm != null && usedWidthCm > 0) {
      body['usedWidthCm'] = usedWidthCm;
      body['wasteWidthCm'] = wasteWidthCm ?? 0.0;
    }

    final res = await client
        .post(url, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 200 || res.statusCode == 201) {
      return jsonDecode(res.body);
    } else {
      try {
        final err = jsonDecode(res.body);
        throw Exception(
          err['message'] ?? 'Error al cortar retazo (${res.statusCode})',
        );
      } catch (e) {
        if (e is Exception && !e.toString().contains('FormatException')) {
          rethrow;
        }
        throw Exception(
          'Error al cortar retazo en retazos-service (${res.statusCode})',
        );
      }
    }
  }

  static Future<List<EspacioUbicacion>> obtenerEspaciosUbicacion({
    String q = '',
    int page = 0,
    int size = 50,
  }) async {
    try {
      final host = await getBaseHost();
      final url = Uri.parse(
        '$host/api/ubicaciones/spaces?q=${Uri.encodeComponent(q)}&page=$page&size=$size',
      );
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final List<dynamic> items = data['items'] ?? [];
        return items.map((i) => EspacioUbicacion.fromJson(i)).toList();
      }
      throw Exception(
        'No se pudo consultar el servicio (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      throw Exception('Consulta no disponible: $e');
    }
  }

  static Future<Map<String, dynamic>> obtenerContenidoEspacio(
    String spaceId,
  ) async {
    try {
      final host = await getBaseHost();
      final url = Uri.parse('$host/api/ubicaciones/spaces/$spaceId/contents');
      final headers = await _headers();
      final res = await client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return jsonDecode(res.body);
      }
      throw Exception(
        'No se pudo consultar ubicaciones (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      throw Exception('Consulta no disponible: $e');
    }
  }
}

// Helper para armar query params
class URLSearchParams {
  final Map<String, String> _params;
  URLSearchParams(this._params);

  @override
  String toString() {
    return _params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');
  }
}
