import 'package:flutter/material.dart';

import '../models/producto.dart';
import '../modulos/ajustes/ajustes_modulo.dart';
import '../modulos/bodega/bodega_modulo.dart';
import '../modulos/compras/compras_modulo.dart';
import '../modulos/inventario/inventario_modulo.dart';
import '../modulos/inventario/producto_detalle.dart';
import '../modulos/notificaciones/notificaciones_modulo.dart';
import '../modulos/pedidos/pedido_detalle.dart';
import '../modulos/pedidos/pedidos_modulo.dart';
import '../modulos/rutas/ruta_detalle.dart';
import '../modulos/rutas/rutas_modulo.dart';
import '../services/api_negocio.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import 'adaptable.dart';
import 'permisos.dart';

/// Lo que puede responder una app (web o móvil) ante un aviso:
/// - `true`: ya lo abrió ella (por ejemplo, cambió de pestaña).
/// - `false`: el usuario no tiene acceso a esa sección; se abre la bandeja.
/// - `null`: usar la navegación común (detalle o módulo).
typedef AbrirDestinoPropio =
    Future<bool?> Function(BuildContext context, AvisoPush aviso);

/// Abre el lugar al que apunta un aviso: el pedido, la ruta, la compra, el producto...
class DestinoAviso {
  /// Cada pantalla principal registra aquí cómo navegar a sus secciones.
  static AbrirDestinoPropio? propio;

  /// Texto corto del lugar al que lleva el aviso (para botones "Ver ...").
  static String etiqueta(AvisoPush a) => switch (a.seccion) {
    'pedidos' => a.registro == null ? 'Ver pedidos' : 'Ver pedido',
    'rutas' => a.registro == null ? 'Ver rutas' : 'Ver ruta',
    'compras' => 'Ver compra',
    'inventario' => a.registro == null ? 'Ver inventario' : 'Ver producto',
    'ajustes' => 'Ver ajustes',
    'bodega' => 'Ver bodega',
    _ => 'Ver aviso',
  };

  static IconData icono(AvisoPush a) => switch (a.seccion) {
    'pedidos' => Icons.receipt_long_outlined,
    'rutas' => Icons.local_shipping_outlined,
    'compras' => Icons.move_to_inbox_outlined,
    'inventario' => Icons.inventory_2_outlined,
    'ajustes' => Icons.fact_check_outlined,
    'bodega' => Icons.warehouse_outlined,
    _ => Icons.notifications_outlined,
  };

  /// Marca el aviso como leído (sin bloquear la navegación) y abre su destino.
  static Future<void> abrir(BuildContext context, AvisoPush aviso) async {
    if (aviso.id != null) _marcarLeido(aviso.id!);
    if (await ApiService.getToken() == null || !context.mounted) return;
    final propio = DestinoAviso.propio;
    if (propio != null) {
      final r = await propio(context, aviso);
      if (r == true || !context.mounted) return;
      if (r == false) return _bandeja(context);
    }
    final usuario = ApiService.currentIdentity.value;
    if (usuario == null) return _bandeja(context);
    final permisos = Permisos(usuario);
    final pagina = await _pagina(context, aviso, permisos);
    if (!context.mounted) return;
    if (pagina == null) return _bandeja(context);
    await abrirPanel(context, (_) => pagina, ancho: 720);
  }

  static Future<void> _marcarLeido(String id) async {
    try {
      await Api.post('/api/notificaciones/$id/read', {});
      PushService.leidos.value++;
    } catch (_) {
      /* La bandeja lo seguirá mostrando como pendiente; no bloquea la navegación. */
    }
  }

  static Future<Widget?> _pagina(
    BuildContext context,
    AvisoPush a,
    Permisos p,
  ) async {
    final id = a.registro;
    switch (a.seccion) {
      case 'pedidos':
        return id == null
            ? PedidosModulo(permisos: p)
            : PedidoDetalle(pedidoId: id, permisos: p);
      case 'rutas':
        return id == null
            ? RutasModulo(permisos: p)
            : RutaDetalle(rutaId: id, permisos: p);
      case 'compras':
        return id == null ? null : CompraDetalle(id: id, permisos: p);
      case 'inventario':
        if (id == null) return InventarioModulo(permisos: p);
        try {
          final producto = Producto.fromJson(
            Map<String, dynamic>.from(await Api.get('/api/products/$id')),
          );
          return ProductoDetalle(producto: producto, permisos: p);
        } catch (_) {
          // Producto eliminado o sin acceso: mostrar el inventario general.
          return InventarioModulo(permisos: p);
        }
      case 'ajustes':
        return AjustesModulo(permisos: p);
      case 'bodega':
        return BodegaModulo(permisos: p);
      default:
        return null;
    }
  }

  static Future<void> _bandeja(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const NotificacionesModulo()));
}
