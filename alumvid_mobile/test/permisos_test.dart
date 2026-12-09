import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_mobile/core/sesion.dart';
import 'package:alumvid_mobile/screens/home_shell.dart';
import 'package:alumvid_mobile/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Sesion sesionCon(List<String> roles) => Sesion.paraPruebas(
  AppUser(
    id: 'u1',
    identification: 'TEST',
    fullName: 'Usuario Prueba',
    email: 'test@example.test',
    roles: roles,
    master: false,
    active: true,
  ),
);

void main() {
  group('Matriz de permisos (igual que el backend)', () {
    test('ADMINISTRADOR ve todos los módulos administrativos', () {
      final s = sesionCon(['ADMINISTRADOR']);
      expect(s.modulos, [
        Modulo.inicio,
        Modulo.inventario,
        Modulo.pedidos,
        Modulo.retazos,
        Modulo.bodega,
        Modulo.rutas,
        Modulo.monitoreo,
        Modulo.usuarios,
      ]);
      expect(s.puedeMoverStock, isTrue);
      expect(s.puedeEditarCatalogo, isTrue);
      expect(s.soloChofer, isFalse);
    });

    test(
      'VENDEDOR consulta, pero no mueve stock ni ve logística ni usuarios',
      () {
        final s = sesionCon(['VENDEDOR']);
        expect(s.modulos, [
          Modulo.inicio,
          Modulo.inventario,
          Modulo.pedidos,
          Modulo.retazos,
          Modulo.bodega,
        ]);
        expect(s.puedeMoverStock, isFalse);
        expect(s.puedeEditarCatalogo, isFalse);
      },
    );

    test('BODEGUERO mueve stock pero no edita el catálogo', () {
      final s = sesionCon(['BODEGUERO']);
      expect(s.puede(Modulo.inventario), isTrue);
      expect(s.puede(Modulo.usuarios), isFalse);
      expect(s.puede(Modulo.rutas), isTrue);
      expect(s.puedeMoverStock, isTrue);
      expect(s.puedeEditarCatalogo, isFalse);
    });

    test('CHOFER tiene inventario y sus rutas en la misma navegación', () {
      final s = sesionCon(['CHOFER']);
      expect(s.soloChofer, isTrue);
      expect(s.puede(Modulo.pedidos), isFalse);
      expect(s.puede(Modulo.inventario), isTrue);
      expect(pantallaInicial(s), isA<HomeShell>());
    });

    test('Varios roles suman sus módulos', () {
      final s = sesionCon(['VENDEDOR', 'BODEGUERO', 'CHOFER']);
      expect(s.puede(Modulo.misRutas), isTrue);
      expect(s.puede(Modulo.pedidos), isTrue);
      expect(s.puede(Modulo.usuarios), isFalse);
      expect(s.soloChofer, isFalse);
      expect(pantallaInicial(s), isA<HomeShell>());
    });
  });

  test('Una vista no puede conceder un rol ajeno', () {
    final s = sesionCon(['VENDEDOR', 'CHOFER']);
    expect(() => s.vista('ADMINISTRADOR'), throwsArgumentError);
    expect(s.vista('CHOFER').modulos, [
      Modulo.inicio,
      Modulo.inventario,
      Modulo.misRutas,
      Modulo.rutas,
    ]);
    expect(s.vista('VENDEDOR').puede(Modulo.misRutas), isFalse);
    expect(s.roles, ['VENDEDOR', 'CHOFER']);
  });

  group('Navegacion unificada', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    Future<void> abrir(WidgetTester t, List<String> roles) async {
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HomeShell(sesion: sesionCon(roles)),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
    }

    List<String> etiquetas(WidgetTester t) => t
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((d) => d.label)
        .toList();

    testWidgets('Ventas tiene principales y Mas separado del perfil', (
      t,
    ) async {
      await abrir(t, ['VENDEDOR']);
      expect(etiquetas(t), ['Inicio', 'Pedidos', 'Inventario', 'Más']);
      expect(find.byType(SelectorTema), findsNothing);
      await t.tap(find.text('Más'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Piezas'), findsOneWidget);
      expect(find.text('Bodega'), findsOneWidget);
      expect(find.byType(SelectorTema), findsNothing);
      expect(find.text('Cerrar sesión'), findsNothing);
    });
    testWidgets('Funciones adicionales no requieren selector ni otra sesion', (
      t,
    ) async {
      await abrir(t, ['VENDEDOR', 'CHOFER']);
      expect(find.byKey(const Key('selector-rol')), findsNothing);
      expect(etiquetas(t), ['Inicio', 'Pedidos', 'Inventario', 'Más']);
      await t.tap(find.text('Más'));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Mis rutas'), findsOneWidget);
      expect(find.text('Usuarios'), findsNothing);
    });
    testWidgets(
      'Preferencia antigua de vista no oculta funciones autorizadas',
      (t) async {
        SharedPreferences.setMockInitialValues({
          'alumvid_active_role_u1': 'CHOFER',
        });
        await abrir(t, ['VENDEDOR', 'CHOFER']);
        expect(etiquetas(t), contains('Pedidos'));
        expect(t.takeException(), isNull);
      },
    );
    testWidgets('Apariencia solo esta dentro del perfil', (t) async {
      await abrir(t, ['ADMINISTRADOR']);
      expect(find.byType(SelectorTema), findsNothing);
      await t.tap(find.byTooltip('Perfil y configuracion'));
      await t.pumpAndSettle();
      expect(find.byType(SelectorTema), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('Usuarios'), findsNothing);
    });
  });
}
