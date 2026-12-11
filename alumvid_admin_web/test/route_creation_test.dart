import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alumvid_admin_web/modulos/rutas/crear_ruta.dart';
import 'package:alumvid_admin_web/modulos/rutas/rutas_modulo.dart';
import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_admin_web/shared/permisos.dart';

void main() {
  testWidgets(
    'vehicle is required and assignment retry never duplicates a created route',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'admin_auth_token': 'qa',
        'server_host_custom': 'http://api.test',
      });
      var creates = 0, assigns = 0;
      final requestIds = <String>[];
      final backend = MockClient((r) async {
        Object data = {};
        var status = 200;
        if (r.url.path.endsWith('/vehicles')) {
          data = {
            'items': [
              {
                'id': 'free',
                'plate': 'PAA1234',
                'model': 'Libre',
                'active': true,
                'state': 'DISPONIBLE',
                'route_id': null,
              },
              {
                'id': 'busy',
                'plate': 'PBB2345',
                'model': 'Ocupado',
                'active': true,
                'state': 'DISPONIBLE',
                'route_id': 'other',
              },
            ],
            'total': 2,
          };
        }
        if (r.url.path.endsWith('/choferes')) {
          data = [
            {
              'id': 'driver',
              'nombre': 'Chofer QA',
              'estadoDisponibilidad': 'DISPONIBLE',
            },
          ];
        }
        if (r.method == 'POST' && r.url.path.endsWith('/rutas')) {
          creates++;
          data = {'id': 'route', 'codigoRuta': 'QA-R', 'estado': 'PENDIENTE'};
        }
        if (r.url.path.endsWith('/assign')) {
          assigns++;
          requestIds.add(jsonDecode(r.body)['requestId']);
          if (assigns == 1) {
            status = 409;
            data = {'message': 'Vehiculo ocupado durante la asignacion'};
          }
        }
        return http.Response(
          jsonEncode(data),
          status,
          headers: {'content-type': 'application/json'},
        );
      });
      await http.runWithClient(() async {
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.push(
                    ctx,
                    MaterialPageRoute(builder: (_) => const CrearRuta()),
                  ),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Abrir'));
        await t.pumpAndSettle();
        await t.tap(find.text('Elegir chofer disponible'));
        await t.pumpAndSettle();
        await t.tap(find.text('Chofer QA'));
        await t.pumpAndSettle();
        await t.tap(find.text('Crear ruta vacía'));
        await t.pumpAndSettle();
        expect(creates, 0);
        await t.tap(find.text('Elegir vehículo disponible'));
        await t.pumpAndSettle();
        final occupied = find.ancestor(
          of: find.text('PBB2345 · Ocupado'),
          matching: find.byType(ListTile),
        );
        expect(t.widget<ListTile>(occupied).enabled, isFalse);
        await t.tap(find.text('PAA1234 · Libre'));
        await t.pumpAndSettle();
        await t.tap(find.text('Crear ruta vacía'));
        await t.pumpAndSettle();
        expect(creates, 1);
        expect(assigns, 1);
        await t.tap(find.text('Crear ruta vacía'));
        await t.pumpAndSettle();
        expect(creates, 1);
        expect(assigns, 2);
        expect(requestIds.toSet().length, 1);
        expect(t.takeException(), isNull);
      }, () => backend);
    },
  );
  testWidgets('pending orders failure never hides a persisted route', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'admin_auth_token': 'qa',
      'server_host_custom': 'http://api.test',
    });
    final backend = MockClient((r) async {
      if (r.url.path.endsWith('/deliveries/pending')) {
        return http.Response('{"message":"Unavailable"}', 503);
      }
      return http.Response(
        jsonEncode([
          {
            'id': 'route',
            'codigoRuta': 'QA-R-PERSISTED',
            'estado': 'PENDIENTE',
            'choferId': 'qa',
            'choferNombre': 'QA',
            'paradas': [],
            'fechaCreacion': '2026-11-01T10:00:00',
          },
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    await http.runWithClient(() async {
      final user = AppUser(
        id: 'qa',
        identification: 'QA',
        fullName: 'QA',
        email: '',
        roles: ['ADMINISTRADOR'],
        master: true,
        active: true,
      );
      await t.pumpWidget(
        MaterialApp(home: RutasModulo(permisos: Permisos(user))),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Pendientes'));
      await t.pumpAndSettle();
      expect(find.text('QA-R-PERSISTED'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => backend);
  });

  testWidgets('route load explicitly selects part of prepared material', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'admin_auth_token': 'qa',
      'server_host_custom': 'http://api.test',
    });
    var mutations = 0;
    List<Map<String, dynamic>>? selected;
    final backend = MockClient((r) async {
      if (r.method != 'GET') mutations++;
      return http.Response(
        jsonEncode({
          'order': {},
          'lines': [
            {
              'id': 'line',
              'product_name': 'Vidrio QA',
              'quantity': 10,
              'prepared_quantity': 5,
            },
          ],
          'fulfillments': [
            {
              'line_id': 'line',
              'quantity': 5,
              'delivered_quantity': 0,
              'returned_quantity': 0,
              'dispatched_quantity': 0,
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    await http.runWithClient(() async {
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await completarUbicaciones(ctx, [
                    {
                      'id': 'order',
                      'number': 1,
                      'delivery_latitude': -0.1,
                      'delivery_longitude': -78.5,
                    },
                  ]);
                },
                child: const Text('Cargar'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Cargar'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '2');
      await t.tap(find.text('Confirmar carga de esta ruta'));
      await t.pumpAndSettle();
      expect(selected!.single['lineas'], [
        {'lineId': 'line', 'quantity': 2.0},
      ]);
      expect(mutations, 0);
      expect(t.takeException(), isNull);
    }, () => backend);
  });
}
