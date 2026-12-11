import 'package:alumvid_admin_web/shared/tema.dart';
import 'dart:convert';

import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_admin_web/modulos/inventario/ficha_pieza.dart';
import 'package:alumvid_admin_web/modulos/inventario/inventario_modulo.dart';
import 'package:alumvid_admin_web/modulos/inventario/medidas_pieza.dart';
import 'package:alumvid_admin_web/modulos/inventario/producto_detalle.dart';
import 'package:alumvid_admin_web/screens/admin_dashboard_screen.dart';
import 'package:alumvid_admin_web/shared/permisos.dart';
import 'package:alumvid_admin_web/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Vidrio de 244 × 183 cm: área de referencia 44 652 cm².
const _formato = {
  'kind': 'VIDRIO',
  'fullLengthM': null,
  'fullWidthCm': 244,
  'fullHeightCm': 183,
};

Map<String, dynamic> _pieza(String id, num ancho, String ubicacion) {
  final area = ancho * 183;
  return {
    'id': id,
    'productId': 'p-vid',
    'parentId': null,
    'lengthM': null,
    'widthCm': ancho,
    'heightCm': 183,
    'areaCm2': area,
    'equivalentUnits': area / 44652,
    'percentage': area * 100 / 44652,
    'fullPiece': ancho == 244,
    'state': 'DISPONIBLE',
    'location': ubicacion,
    'createdAt': '2026-11-01T10:00:00Z',
  };
}

final _piezas = [
  _pieza('pz-full-1', 244, 'A1'),
  _pieza('pz-full-2', 244, 'A1'),
  _pieza('pz-ret-120', 120, 'R1'),
  _pieza('pz-ret-40', 40, 'R2'),
];

const _producto = {
  'id': 'p-vid',
  'code': 'VID-6MM',
  'name': 'Vidrio claro 6 mm',
  'category': 'VIDRIO',
  'unit': 'UNIDAD',
  'stock': 3.48,
  'minStock': 1,
  'active': true,
  'piecesManaged': true,
};

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json'},
);

/// Backend simulado: datos reales para inventario/retazos, vacío para el resto.
final _backend = MockClient((req) async {
  final p = req.url.path;
  if (p == '/api/inventario/masters') {
    return _json({
      'items': [
        {
          ..._producto,
          'sku': _producto['code'],
          'variants': 1,
          'has_photo': false,
        },
      ],
      'total': 1,
    });
  }
  if (p == '/api/inventario/masters/p-vid') {
    return _json({
      ..._producto,
      'sku': _producto['code'],
      'variants': [_producto],
    });
  }
  if (p == '/api/products/p-vid') return _json(_producto);
  if (p == '/api/products') {
    return _json({
      'items': [_producto],
      'total': 1,
    });
  }
  if (p == '/api/retazos/products/p-vid/summary') {
    return _json({
      ..._formato,
      'product': _producto,
      'referenceMeasure': 44652,
      'availablePieces': 4,
      'fullPieces': 2,
      'remnantPieces': 2,
      'calculatedStock': 3.48,
      'breakdown': [],
    });
  }
  if (p == '/api/retazos/products/p-vid/pieces') {
    return _json({'items': _piezas, 'total': _piezas.length});
  }
  if (p.startsWith('/api/retazos/pieces/')) {
    final id = p.split('/').last;
    final pz = _piezas.firstWhere((x) => x['id'] == id);
    return _json({
      'piece': pz,
      'product': _producto,
      'format': _formato,
      'parent': id == 'pz-ret-40' ? _piezas[2] : null,
      'children': const [],
      'order': null,
      'history': const [],
    });
  }
  if (p == '/api/retazos/pieces') {
    return _json({'items': _piezas.sublist(2), 'total': 2});
  }
  if (p.startsWith('/api/v1/logistica/')) return _json(const []);
  return _json({'items': const [], 'total': 0, 'content': const []});
});

final _admin = AppUser(
  id: 'u1',
  identification: '1700000000',
  fullName: 'Admin Pruebas',
  email: 'admin@alumvid.test',
  roles: ['ADMINISTRADOR', 'BODEGA'],
  master: true,
  active: true,
);

Future<void> _tamano(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

ThemeMode _testMode = ThemeMode.light;
Widget _app(Widget home) => MaterialApp(
  theme: AppTheme.lightTheme,
  darkTheme: TemaAlumVid.oscuro,
  themeMode: _testMode,
  home: home,
);

Future<void> _esperar(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'admin_auth_token': 't',
      'server_host_custom': 'http://api.test',
    }),
  );

  test('El área y el porcentaje siguen la fórmula del servicio de retazos', () {
    final f = FormatoMaterial.desde(_formato);
    expect(f.referencia, 244 * 183);
    final retazo = _piezas[2];
    expect(f.medidaDe(retazo), 120 * 183);
    expect(f.porcentajeDe(retazo), closeTo(49.18, 0.01));
    expect(fmtArea(21960), '2,20 m² (21960 cm²)');
  });

  for (final mode in ThemeMode.values) {
    for (final (nombre, size) in [
      ('teléfono pequeño', const Size(360, 740)),
      ('teléfono', const Size(390, 844)),
      ('tableta', const Size(820, 1180)),
      ('computador', const Size(1440, 900)),
    ]) {
      testWidgets('Dashboard sin desbordes en $nombre / ${mode.name}', (
        tester,
      ) async {
        _testMode = mode;
        await Apariencia.instancia.cambiar(mode);
        await _tamano(tester, size);
        await http.runWithClient(() async {
          await tester.pumpWidget(_app(AdminDashboardScreen(user: _admin)));
          await _esperar(tester);
          expect(tester.takeException(), isNull);

          final movil = size.width < 700;
          // En teléfono el menú lateral es un menú desplegable.
          expect(find.byTooltip('Menú'), movil ? findsOneWidget : findsNothing);
          expect(find.text('Piezas y retazos'), findsNothing);

          for (final modulo in [
            'Pedidos',
            'Bodega',
            'Rutas y entregas',
            'Despachos',
            'Usuarios',
            'Inventario',
          ]) {
            if (movil) {
              await tester.tap(find.byTooltip('Menú'));
              await _esperar(tester);
            }
            // The module list can scroll as independent domains are added.
            final nav = find
                .descendant(
                  of: find.byKey(const ValueKey('admin-navigation')),
                  matching: find.byType(Scrollable),
                )
                .first;
            tester.state<ScrollableState>(nav).position.jumpTo(0);
            await tester.pump();
            final target = find.byKey(ValueKey('nav-$modulo'));
            final position = tester.state<ScrollableState>(nav).position;
            for (
              double offset = 0;
              target.evaluate().isEmpty &&
                  offset <= position.maxScrollExtent + 80;
              offset += 80
            ) {
              position.jumpTo(offset.clamp(0, position.maxScrollExtent));
              await tester.pump();
            }
            expect(target, findsOneWidget, reason: 'Navigation item: $modulo');
            await tester.ensureVisible(target);
            await tester.pump();
            await tester.tap(target);
            await _esperar(tester);
            expect(tester.takeException(), isNull, reason: modulo);
          }

          if (size.width >= 1440) {
            expect(
              tester.getSize(find.byType(InventarioModulo).first).width,
              greaterThan(1100),
              reason: 'Inventario aprovecha el area de escritorio',
            );
          }
          // Retazos dentro de inventario.
          expect(find.text('Retazos y piezas'), findsOneWidget);
          await tester.tap(find.text('Retazos y piezas'));
          await _esperar(tester);
          expect(find.textContaining('120 × 183 cm'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(const SizedBox.shrink());
          await _esperar(tester);
        }, () => _backend);
      });

      testWidgets(
        'Producto con retazos: desglose y ficha en $nombre / ${mode.name}',
        (tester) async {
          _testMode = mode;
          await Apariencia.instancia.cambiar(mode);
          await _tamano(tester, size);
          await http.runWithClient(() async {
            await tester.pumpWidget(
              _app(
                InventarioModulo(permisos: Permisos(_admin), conRetazos: true),
              ),
            );
            await _esperar(tester);
            await tester.tap(find.text('Vidrio claro 6 mm'));
            await _esperar(tester);
            expect(find.byType(ProductoDetalle), findsOneWidget);
            expect(tester.takeException(), isNull);

            // Completas agrupadas y retazos con área y porcentaje.
            Future<void> ver(Finder f) => tester.scrollUntilVisible(
              f,
              150,
              scrollable: find
                  .byWidgetPredicate(
                    (w) =>
                        w is Scrollable &&
                        w.axisDirection == AxisDirection.down,
                  )
                  .last,
            );
            await ver(find.textContaining('PLANCHAS COMPLETAS (2)'));
            await ver(find.textContaining('244 × 183 cm  × 2'));
            await ver(find.textContaining('RETAZOS (2)'));
            await ver(find.textContaining('2,20 m² (21960 cm²) · R1'));
            expect(find.text('49,18 %'), findsOneWidget);
            expect(tester.takeException(), isNull);

            // Entrar al retazo seleccionado.
            await tester.scrollUntilVisible(
              find.text('40 × 183 cm'),
              200,
              scrollable: find
                  .byWidgetPredicate(
                    (w) =>
                        w is Scrollable &&
                        w.axisDirection == AxisDirection.down,
                  )
                  .last,
            );
            await tester.tap(find.text('40 × 183 cm'));
            await _esperar(tester);
            expect(find.byType(FichaPieza), findsOneWidget);
            expect(
              find.textContaining('40 cm × 183 cm = 7320 cm²'),
              findsOneWidget,
            );
            expect(find.text('Retazo'), findsOneWidget);
            expect(tester.takeException(), isNull);

            // Y del retazo a la pieza de la que salió.
            final origen = find.descendant(
              of: find.byType(FichaPieza),
              matching: find.text('120 × 183 cm'),
            );
            await tester.scrollUntilVisible(
              origen,
              120,
              scrollable: find
                  .descendant(
                    of: find.byType(FichaPieza),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
            await tester.ensureVisible(origen);
            await _esperar(tester);
            await tester.tap(origen);
            await _esperar(tester);
            expect(
              find.textContaining('120 cm × 183 cm = 21960 cm²'),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);

            await tester.pumpWidget(const SizedBox.shrink());
            await _esperar(tester);
          }, () => _backend);
        },
      );
    }
  }
}
