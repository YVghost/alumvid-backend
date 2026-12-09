import '../models/user.dart';

/// Qué puede hacer el usuario en cada módulo. Replica las reglas del backend
/// (que es quien las hace cumplir); la app solo oculta lo que no corresponde.
class Permisos {
  const Permisos(this.usuario);
  final AppUser usuario;

  bool tiene(String rol) => usuario.roles.contains(rol);
  bool get esAdmin => tiene('ADMINISTRADOR');
  bool get verCostos => usuario.can('COST_READ');
  bool get esMaestro => usuario.master;

  /// Crear pedidos, clientes, confirmar, reintentar y cancelar.
  bool get vende => usuario.can('ORDERS_CREATE');

  /// Preparar, entregar en local, recibir devoluciones, recepción de compras y traslados.
  bool get bodega => usuario.can('ORDERS_PREPARE');

  /// Retrasar / reanudar un pedido.
  bool get gestionaPedidos => vende || bodega;

  /// Conteo físico (ajuste) y catálogo de productos.
  bool get ajustaInventario => usuario.can('STOCK_ADJUST');
  bool get editaCatalogo =>
      usuario.can('CATALOG_CREATE') || usuario.can('CATALOG_UPDATE');

  /// Planificar rutas, monitoreo y usuarios.
  bool get creaRutas => usuario.can('ROUTE_CREATE');
  bool get planificaRutas => usuario.can('ROUTE_PLAN');
  bool get gestionaUsuarios => usuario.can('USERS_MANAGE');

  /// Gestionar a otro usuario: los administradores solo los gestiona la cuenta maestra.
  bool puedeGestionar(AppUser otro) =>
      gestionaUsuarios && (!otro.master || otro.id == usuario.id);
}
