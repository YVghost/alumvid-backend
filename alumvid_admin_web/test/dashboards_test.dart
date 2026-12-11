import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_admin_web/modulos/dashboards/dashboards_modulo.dart';

AppUser user(String role) => AppUser(
  id: 'qa',
  identification: 'QA',
  fullName: 'QA',
  email: '',
  roles: [role],
  master: false,
  active: true,
  permissions: role == 'ADMINISTRADOR' ? {'DASHBOARD_READ'} : {},
);
Map<String, dynamic> fixture() => {
  'generatedAt': '2026-12-09T12:00:00Z',
  'sections': {
    for (final key in [
      'general',
      'inventario',
      'retazos',
      'clientes',
      'proveedores',
      'pedidos',
      'logistica',
    ])
      key: {
        'metrics': [
          {
            'key': 'low-stock',
            'label': 'Stock bajo QA',
            'value': 2,
            'unit': 'productos',
            'definition': 'Activos con stock menor o igual al minimo',
          },
          {
            'key': 'pending',
            'label': 'Compras pendientes QA',
            'value': null,
            'unit': 'compras',
            'definition': 'Modulo pendiente',
          },
        ],
        'charts': {'Por categoria': <Map<String, dynamic>>[]},
        'notes': ['Solo datos registrados'],
      },
  },
  'categories': <Map<String, dynamic>>[],
  'suppliers': <Map<String, dynamic>>[],
  'spaces': <Map<String, dynamic>>[],
  'drivers': <Map<String, dynamic>>[],
};
void main() {
  testWidgets('denies employees before requesting statistics', (t) async {
    int calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardsModulo(
            user: user('VENDEDOR'),
            loader: (_) async {
              calls++;
              return fixture();
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.text('Dashboards exclusivos de administradores'),
      findsOneWidget,
    );
    expect(calls, 0);
  });
  testWidgets('shows seven dashboards and unavailable values honestly', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardsModulo(
            user: user('ADMINISTRADOR'),
            loader: (_) async => fixture(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Centro de control'), findsOneWidget);
    expect(find.text('Proveedores'), findsOneWidget);
    expect(find.text('Logistica'), findsOneWidget);
    expect(find.text('Sin datos'), findsOneWidget);
    expect(find.text('Informacion insuficiente'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('adapts to narrow phone without overflow', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardsModulo(
            user: user('ADMINISTRADOR'),
            loader: (_) async => fixture(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -700),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets('today filter is sent to backend and errors have retry', (
    t,
  ) async {
    final calls = <Map<String, String>>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardsModulo(
            user: user('ADMINISTRADOR'),
            loader: (q) async {
              calls.add(q);
              if (calls.length > 1) throw StateError('QA unavailable');
              return fixture();
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Filtros y período'));
    await t.tap(find.text('Filtros y período'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Hoy'));
    await t.tap(find.text('Hoy'));
    await t.pumpAndSettle();
    expect(calls.last['from'], calls.last['to']);
    expect(
      find.text('No se pudieron actualizar los indicadores'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
