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

Map<String, dynamic> _section(String title, {bool alerts = false}) => {
  'title': title,
  'description': 'Descripcion de $title',
  'metrics': [
    {
      'key': 'low-stock',
      'label': 'Stock bajo QA',
      'value': 2,
      'unit': 'productos',
      'format': 'number',
      'better': 'low',
      'records': 'low-stock',
      'definition': 'Activos con stock menor o igual al minimo',
    },
    {
      'key': 'completion',
      'label': 'Completados QA',
      'value': 90.5,
      'unit': '%',
      'format': 'percent',
      'target': 95,
      'better': 'high',
      'definition': 'Entregados / cerrados',
    },
    {
      'key': 'pending',
      'label': 'Sin fuente QA',
      'value': null,
      'unit': 'compras',
      'format': 'number',
      'definition': 'Modulo pendiente',
    },
  ],
  if (alerts)
    'alerts': [
      {
        'key': 'empty',
        'label': 'Productos agotados',
        'count': 3,
        'severity': 'critical',
        'hint': 'Reponer',
        'records': 'empty',
      },
      {
        'key': 'expiring',
        'label': 'Reservas que vencen en 24 h',
        'count': 0,
        'severity': 'warning',
        'hint': 'Contactar',
        'records': 'expiring',
      },
    ],
  'panels': [
    {
      'title': 'Pedidos creados por dia',
      'type': 'columns',
      'unit': 'pedidos',
      'description': 'Tendencia',
      'rows': [
        {'label': '2026-12-01', 'value': 3},
      ],
    },
    {
      'title': 'Resultado QA',
      'type': 'donut',
      'unit': 'pedidos',
      'description': '',
      'rows': [
        {'label': 'Entregados', 'value': 8},
        {'label': 'Cancelados', 'value': 2},
      ],
    },
    {
      'title': 'Desempeno por chofer',
      'type': 'table',
      'unit': '',
      'description': 'Entregas y tiempos',
      'rows': [
        {
          'chofer': 'Chofer Largo De Prueba QA',
          'entregas': 12,
          'canceladas': 1,
          'minutos': 18.5,
          'alertas': 0,
          'evidencia': 100,
        },
      ],
      'columns': [
        {'key': 'chofer', 'label': 'Chofer', 'format': 'text'},
        {'key': 'entregas', 'label': 'Entregas', 'format': 'number'},
        {'key': 'canceladas', 'label': 'Canceladas', 'format': 'number'},
        {'key': 'minutos', 'label': 'Min. por entrega', 'format': 'number'},
        {'key': 'alertas', 'label': 'Alertas GPS', 'format': 'number'},
        {'key': 'evidencia', 'label': 'Evidencia %', 'format': 'percent'},
      ],
    },
    {
      'title': 'Vacio QA',
      'type': 'bars',
      'unit': 'piezas',
      'description': '',
      'rows': <Map<String, dynamic>>[],
    },
  ],
  'notes': ['Solo datos registrados'],
};

Map<String, dynamic> fixture() => {
  'generatedAt': '2026-12-09T12:00:00Z',
  'sections': {
    'resumen': _section('Resumen', alerts: true),
    'inventario': _section('Inventario y retazos'),
    'pedidos': _section('Pedidos y clientes'),
    'logistica': _section('Logistica y choferes'),
    'proveedores': _section('Proveedores y compras'),
  },
  'categories': [
    {'label': 'VIDRIO'},
  ],
  'suppliers': <Map<String, dynamic>>[],
  'spaces': <Map<String, dynamic>>[],
  'drivers': <Map<String, dynamic>>[],
};

Widget _app(DashboardLoader loader) => MaterialApp(
  home: Scaffold(
    body: DashboardsModulo(user: user('ADMINISTRADOR'), loader: loader),
  ),
);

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

  testWidgets('shows five dashboards, targets, alerts and honest gaps', (
    t,
  ) async {
    t.view.physicalSize = const Size(1440, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app((_) async => fixture()));
    await t.pumpAndSettle();
    expect(find.text('Centro de control'), findsOneWidget);
    for (final title in [
      'Resumen',
      'Inventario y retazos',
      'Pedidos y clientes',
      'Logística y choferes',
      'Proveedores y compras',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    // Null is shown as missing data, never as zero.
    expect(find.text('Sin datos'), findsOneWidget);
    expect(find.text('Aún no hay registros para calcularlo'), findsOneWidget);
    expect(find.text('Meta ≥ 95 %'), findsOneWidget);
    // Only alerts with pending items are listed.
    expect(find.text('Requiere atención (1)'), findsOneWidget);
    expect(find.text('Productos agotados'), findsOneWidget);
    expect(find.text('Reservas que vencen en 24 h'), findsNothing);
    // Every panel type renders.
    expect(find.text('Desempeno por chofer'), findsOneWidget);
    expect(find.text('Min. por entrega'), findsOneWidget);
    expect(find.text('Entregados'), findsOneWidget);
    expect(find.text('Sin datos para este período y filtros'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(find.text('Logística y choferes'));
    await t.pumpAndSettle();
    expect(find.text('Descripcion de Logistica y choferes'), findsOneWidget);
    expect(find.text('Requiere atención (1)'), findsNothing);
    expect(find.text('Chofer'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('adapts to narrow phone without overflow', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app((_) async => fixture()));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (var i = 0; i < 6; i++) {
      await t.drag(find.byType(ListView).first, const Offset(0, -500));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('today filter is sent to backend and errors have retry', (
    t,
  ) async {
    final calls = <Map<String, String>>[];
    await t.pumpWidget(
      _app((q) async {
        calls.add(q);
        if (calls.length > 1) throw StateError('QA unavailable');
        return fixture();
      }),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Hoy'));
    await t.pumpAndSettle();
    expect(calls.last['from'], calls.last['to']);
    expect(
      find.text('No se pudieron actualizar los indicadores'),
      findsOneWidget,
    );
    // The last good data stays visible while the error is reported.
    expect(find.text('Centro de control'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('filters of another section do not leak silently', (t) async {
    t.view.physicalSize = const Size(1440, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <Map<String, String>>[];
    await t.pumpWidget(
      _app((q) async {
        calls.add(q);
        return fixture();
      }),
    );
    await t.pumpAndSettle();
    expect(find.text('Categoría'), findsNothing, reason: 'Resumen sin filtros');
    await t.tap(find.text('Inventario y retazos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Todos').first);
    await t.pumpAndSettle();
    await t.tap(find.text('VIDRIO').last);
    await t.pumpAndSettle();
    expect(calls.last['category'], 'VIDRIO');
    expect(find.text('Limpiar filtros (1)'), findsOneWidget);
    await t.tap(find.text('Logística y choferes'));
    await t.pumpAndSettle();
    expect(calls.last['category'], '');
    expect(find.text('Limpiar filtros (1)'), findsNothing);
  });
}
