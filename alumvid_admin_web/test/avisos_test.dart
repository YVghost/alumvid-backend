import 'package:flutter_test/flutter_test.dart';
import 'package:alumvid_admin_web/modulos/notificaciones/notificaciones_modulo.dart';
import 'package:alumvid_admin_web/services/push_service.dart';
import 'package:alumvid_admin_web/shared/acciones_aviso.dart';
import 'package:alumvid_admin_web/shared/destino_aviso.dart';

void main() {
  test('un push trae su contenido y el registro que debe abrirse', () {
    final a = AvisoPush.desdeDatos({
      'notificationId': 'n-1',
      'title': 'Pedido con retraso · Pedido #42',
      'body': 'Cliente: Vidrios del Sur.',
      'link': '/pedidos/abc-123',
    });
    expect(a.id, 'n-1');
    expect(a.titulo, contains('#42'));
    expect(a.seccion, 'pedidos');
    expect(a.registro, 'abc-123');
    expect(DestinoAviso.etiqueta(a), 'Ver pedido');
  });

  test('avisos antiguos sin link usan la pantalla o la bandeja', () {
    final viejo = AvisoPush.desdeDatos(
      {'screen': 'notificaciones'},
      titulo: 'AlumVid',
      cuerpo: 'Tienes un nuevo aviso.',
    );
    expect(viejo.seccion, 'notificaciones');
    expect(viejo.registro, isNull);
    expect(viejo.cuerpo, 'Tienes un nuevo aviso.');
    final seccion = AvisoPush.desdeFila({
      'id': 'x',
      'title': 'Stock bajo',
      'body': '',
      'link': '/inventario',
    });
    expect(seccion.seccion, 'inventario');
    expect(seccion.registro, isNull);
    expect(DestinoAviso.etiqueta(seccion), 'Ver inventario');
  });

  test('la bandeja muestra cuándo llegó cada aviso', () {
    final ahora = DateTime(2026, 12, 15, 18, 0);
    expect(haceCuanto(ahora, ahora: ahora), 'ahora');
    expect(
      haceCuanto(ahora.subtract(const Duration(minutes: 7)), ahora: ahora),
      'hace 7 min',
    );
    expect(
      haceCuanto(ahora.subtract(const Duration(hours: 3)), ahora: ahora),
      'hace 3 h',
    );
    expect(
      haceCuanto(DateTime(2026, 12, 14, 9, 5), ahora: ahora),
      'ayer 09:05',
    );
    expect(haceCuanto(null), '');
  });

  test(
    'autorizaciones: botones con motivo obligatorio y misma etiqueta que el servidor',
    () async {
      final a = AvisoPush.desdeFila({
        'id': 'n-9',
        'title': 'Nuevo ajuste por revisar: Vidrio 6mm',
        'body': 'Conteo de inventario',
        'link': '/ajustes/r-1',
        'kind': 'ACCION',
        'action': 'AJUSTE_DECIDIR',
        'subject': 'ajuste:r-1',
      });
      expect(a.requiereAccion, isTrue);
      expect(a.idSujeto, 'r-1');
      expect(a.tag, 'AJUSTE_DECIDIR:ajuste:r-1');
      final opciones = AccionesAviso.opciones(a);
      expect(opciones.map((o) => o.id), ['aprobar', 'rechazar']);
      expect(opciones.every((o) => o.pideMotivo), isTrue);
      await expectLater(
        AccionesAviso.ejecutar(a, 'aprobar', motivo: '  '),
        throwsA(isA<StateError>()),
      );
      // Se conserva al pasar por una notificación local.
      final copia = AvisoPush.desdeDatos(a.aDatos());
      expect(copia.tag, a.tag);
      expect(copia.accion, 'AJUSTE_DECIDIR');
    },
  );

  test('seguimiento y stock: tarjeta por registro, sin botones', () {
    final pedido = AvisoPush.desdeFila({
      'id': 'n-2',
      'title': 'Entrega en camino · Pedido #42',
      'body': '',
      'link': '/pedidos/p-1',
      'kind': 'SEGUIMIENTO',
      'subject': 'pedido:p-1',
      'resolved': false,
    });
    expect(pedido.enSeguimiento, isTrue);
    expect(pedido.tag, 'pedido:p-1');
    expect(AccionesAviso.opciones(pedido), isEmpty);
    final stock = AvisoPush.desdeFila({
      'id': 'n-3',
      'title': 'Stock bajo',
      'body': '',
      'link': '/inventario/x',
      'kind': 'ACCION',
      'action': 'STOCK_REPONER',
      'subject': 'stock:x',
    });
    expect(AccionesAviso.opciones(stock), isEmpty);
  });
}
