import 'dart:convert';

import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_admin_web/services/api_service.dart' as adm;
import 'package:alumvid_admin_web/shared/permisos.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';

/// Claves con las que el paquete del administrador guarda su sesión.
/// La app móvil las rellena al iniciar sesión para reutilizar su API.
const _kAdminUser = 'admin_user_data';

/// Módulos de la app. Los roles permitidos replican las reglas del backend
/// (PedidosSecurity, InventorySecurity, RetazosSecurity, UbicacionesSecurity)
/// y las del panel web del administrador (logística y usuarios: solo ADMINISTRADOR).
enum Modulo {
  inicio('Inicio', Icons.space_dashboard_outlined, Icons.space_dashboard, {
    'ADMINISTRADOR',
    'VENDEDOR',
    'BODEGUERO',
    'CHOFER',
  }),
  misRutas('Mis rutas', Icons.local_shipping_outlined, Icons.local_shipping, {
    'CHOFER',
  }),
  monitoreo('Monitoreo', Icons.radar_outlined, Icons.radar, {'ADMINISTRADOR'}),
  rutas('Crear rutas', Icons.alt_route_outlined, Icons.alt_route, {
    'ADMINISTRADOR',
    'BODEGUERO',
    'CHOFER',
  }),
  pedidos('Pedidos', Icons.receipt_long_outlined, Icons.receipt_long, {
    'ADMINISTRADOR',
    'VENDEDOR',
    'BODEGUERO',
  }),
  inventario('Inventario', Icons.inventory_2_outlined, Icons.inventory_2, {
    'ADMINISTRADOR',
    'VENDEDOR',
    'BODEGUERO',
    'CHOFER',
  }),
  retazos('Piezas', Icons.content_cut_outlined, Icons.content_cut, {
    'ADMINISTRADOR',
    'VENDEDOR',
    'BODEGUERO',
  }),
  bodega('Bodega', Icons.grid_view_outlined, Icons.grid_view_rounded, {
    'ADMINISTRADOR',
    'VENDEDOR',
    'BODEGUERO',
  }),
  catalogo('Catalogo', Icons.category_outlined, Icons.category, {'ADMINISTRADOR','VENDEDOR','BODEGUERO','CHOFER'}),
  compras('Compras', Icons.shopping_cart_outlined, Icons.shopping_cart, {'ADMINISTRADOR','VENDEDOR','BODEGUERO'}),
  flota('Flota', Icons.airport_shuttle_outlined, Icons.airport_shuttle, {'ADMINISTRADOR','BODEGUERO','CHOFER'}),
  ajustes('Ajustes', Icons.fact_check_outlined, Icons.fact_check, {
    'ADMINISTRADOR',
    'BODEGUERO',
  }),
  notificaciones(
    'Notificaciones',
    Icons.notifications_outlined,
    Icons.notifications,
    {'ADMINISTRADOR', 'VENDEDOR', 'BODEGUERO', 'CHOFER'},
  ),
  proveedores('Proveedores', Icons.storefront_outlined, Icons.storefront, {
    'ADMINISTRADOR',
    'VENDEDOR',
  }),
  usuarios('Usuarios', Icons.people_alt_outlined, Icons.people_alt, {
    'ADMINISTRADOR',
  });

  const Modulo(this.etiqueta, this.icono, this.iconoActivo, this.roles);
  final String etiqueta;
  final IconData icono;
  final IconData iconoActivo;
  final Set<String> roles;
}

class Sesion {
  Sesion._(this.usuario, this.datos);

  final AppUser usuario;

  /// Respuesta cruda del login (la usa el flujo del chofer).
  final Map<String, dynamic> datos;

  static Sesion? actual;

  @visibleForTesting
  factory Sesion.paraPruebas(AppUser usuario, [Map<String, dynamic>? datos]) =>
      Sesion._(
        usuario,
        datos ?? {'id': usuario.id, 'nombre': usuario.fullName},
      );

  List<String> get roles => usuario.roles;

  /// Reglas de cada módulo (compartidas con el panel web).
  Permisos get permisos => Permisos(usuario);
  bool tiene(String rol) => roles.contains(rol);
  bool get esAdmin => tiene('ADMINISTRADOR');

  /// Movimientos de stock, cortes y traslados: ADMINISTRADOR o BODEGUERO.
  bool get puedeMoverStock => esAdmin || tiene('BODEGUERO');

  /// Alta y edición del catálogo: solo ADMINISTRADOR.
  bool get puedeEditarCatalogo => permisos.editaCatalogo;

  bool puede(Modulo m) => switch (m) {
    Modulo.inicio => true,
    Modulo.inventario => usuario.can('INVENTORY_READ'),
    Modulo.pedidos => usuario.can('ORDERS_READ'),
    Modulo.misRutas => usuario.can('ROUTE_OWN_READ'),
    Modulo.monitoreo => usuario.can('GPS_READ_ALL'),
    Modulo.rutas => usuario.can('ROUTE_CREATE'),
    Modulo.retazos => usuario.can('REMNANTS_READ'),
    Modulo.bodega => usuario.can('LOCATIONS_MANAGE'),
    Modulo.catalogo => usuario.can('INVENTORY_READ'),
    Modulo.compras => usuario.can('PURCHASES_CREATE') || usuario.can('STOCK_RECEIVE'),
    Modulo.flota => usuario.permissions?.any((p)=>p.startsWith('ROUTE_')) ?? false,
    Modulo.ajustes =>
      usuario.can('STOCK_ADJUST') || usuario.can('STOCK_ADJUST_REQUEST'),
    Modulo.notificaciones => true,
    Modulo.proveedores => usuario.can('SUPPLIERS_MANAGE'),
    Modulo.usuarios => usuario.can('USERS_MANAGE'),
  };

  Sesion actualizar(AppUser user) => Sesion._(user, datos);

  List<Modulo> get modulos => const [
    Modulo.inicio,
    Modulo.inventario,
    Modulo.pedidos,
    Modulo.misRutas,
    Modulo.retazos,
    Modulo.bodega,
    Modulo.rutas,
    Modulo.monitoreo,
    Modulo.catalogo,
    Modulo.compras,
    Modulo.flota,
    Modulo.ajustes,
    Modulo.notificaciones,
    Modulo.proveedores,
    Modulo.usuarios,
  ].where(puede).toList();

  /// A work view can narrow assigned roles, but can never grant an unassigned role.
  Sesion vista(String? rol) {
    if (rol == null) return this;
    if (!roles.contains(rol)) {
      throw ArgumentError.value(rol, 'rol', 'Rol no asignado');
    }
    return Sesion._(
      AppUser(
        id: usuario.id,
        identification: usuario.identification,
        fullName: usuario.fullName,
        email: usuario.email,
        telefono: usuario.telefono,
        roles: [rol],
        master: usuario.master,
        active: usuario.active,
        mustChangePassword: usuario.mustChangePassword,
      ),
      datos,
    );
  }

  /// Un chofer sin otros roles ve directamente su lista de rutas.
  bool get soloChofer => roles.length == 1 && tiene('CHOFER');

  String get rolPrincipal {
    for (final r in const [
      'ADMINISTRADOR',
      'BODEGUERO',
      'VENDEDOR',
      'CHOFER',
    ]) {
      if (tiene(r)) return r;
    }
    return roles.isEmpty ? 'SIN ROL' : roles.first;
  }

  static String _hostDesdeBaseUrl() =>
      ApiService.baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');

  /// Registra la sesión a partir de la respuesta del login.
  static Future<Sesion> establecer(Map<String, dynamic> datos) async {
    final token = (datos['token'] ?? datos['accessToken'] ?? '').toString();
    final prefs = await SharedPreferences.getInstance();
    await adm.ApiService.setToken(token);
    await prefs.setString(
      _kAdminUser,
      jsonEncode(
        Map<String, dynamic>.from(datos)
          ..remove('token')
          ..remove('accessToken'),
      ),
    );
    await adm.ApiService.setBaseHost(_hostDesdeBaseUrl());
    final user = AppUser.fromJson(
      datos['roles'] == null && datos['user'] is Map
          ? Map<String, dynamic>.from(datos['user'] as Map)
          : datos,
    );
    return actual = Sesion._(user, datos);
  }

  /// Recupera una sesión guardada si el token sigue siendo válido.
  static Future<Sesion?> restaurar() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAdminUser);
    if (raw == null || await ApiService.getToken() == null) return null;
    await adm.ApiService.setBaseHost(_hostDesdeBaseUrl());
    final user = await adm.ApiService.getCurrentUser();
    if (user == null || user.mustChangePassword || !user.active) return null;
    final datos = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    return actual = Sesion._(user, datos);
  }

  /// ApiService.logout también borra las claves compartidas con el admin.
  static Future<void> cerrar() async {
    actual = null;
    await ApiService.logout();
  }
}
