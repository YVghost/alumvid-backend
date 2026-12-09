import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_admin_web/shared/authorization_catalog.dart';
import 'package:alumvid_admin_web/services/api_service.dart' as shared;
import 'package:alumvid_mobile/core/sesion.dart';
import 'package:alumvid_mobile/screens/home_shell.dart';
import 'package:alumvid_mobile/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Sesion session(
  String primary, {
  Set<String> extra = const {},
  bool master = false,
}) => Sesion.paraPruebas(
  AppUser(
    id: 'u1',
    identification: 'QA',
    fullName: 'Usuario QA',
    email: 'qa@example.test',
    roles: [primary],
    master: master,
    active: true,
    permissions: {
      ...rolePermissions[primary]!,
      ...extra,
      if (master) 'USERS_MANAGE',
    },
    additionalPermissions: extra,
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    shared.ApiService.currentIdentity.value = null;
  });
  test('Driver cannot read inventory or coordinate by default', () {
    final s = session('CHOFER');
    expect(s.puede(Modulo.inventario), isFalse);
    expect(s.puede(Modulo.rutas), isFalse);
    expect(s.puede(Modulo.misRutas), isTrue);
    expect(s.puede(Modulo.usuarios), isFalse);
  });
  test('Seller driving extra grants own routes without admin modules', () {
    final s = session('VENDEDOR', extra: permissionGroups['CONDUCCION']!);
    expect(s.roles, ['VENDEDOR']);
    expect(s.puede(Modulo.misRutas), isTrue);
    expect(s.puede(Modulo.usuarios), isFalse);
    expect(s.puede(Modulo.monitoreo), isFalse);
  });
  test(
    'Warehouse coordinates and monitors only when separately authorized',
    () {
      final base = session('BODEGUERO');
      expect(base.puede(Modulo.rutas), isFalse);
      expect(base.permisos.editaCatalogo, isTrue);
      expect(base.usuario.can('COST_READ'), isFalse);
      final coordinator = session(
        'BODEGUERO',
        extra: permissionGroups['COORDINACION']!,
      );
      expect(coordinator.puede(Modulo.rutas), isTrue);
      expect(coordinator.puede(Modulo.monitoreo), isFalse);
    },
  );
  test('User administration belongs exclusively to principal', () {
    expect(session('ADMINISTRADOR').puede(Modulo.usuarios), isFalse);
    expect(
      session('ADMINISTRADOR', master: true).puede(Modulo.usuarios),
      isTrue,
    );
  });
  Future<void> open(WidgetTester t, Sesion s) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HomeShell(sesion: s),
      ),
    );
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
    });
    await t.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Seller extra functions live in More, separate from profile', (
    t,
  ) async {
    await open(t, session('VENDEDOR', extra: permissionGroups['CONDUCCION']!));
    expect(
      t
          .widgetList<NavigationDestination>(find.byType(NavigationDestination))
          .map((d) => d.label),
      ['Inicio', 'Pedidos', 'Inventario', 'Más'],
    );
    expect(find.byType(SelectorTema), findsNothing);
    await t.tap(find.text('Más'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Mis rutas'), findsOneWidget);
    expect(find.text('Usuarios'), findsNothing);
    expect(find.text('Cerrar sesión'), findsNothing);
  });
  testWidgets('Revoked permission disappears without logging out', (t) async {
    await open(t, session('VENDEDOR', extra: permissionGroups['CONDUCCION']!));
    shared.ApiService.currentIdentity.value = session('VENDEDOR').usuario;
    await t.pump();
    await t.tap(find.text('Más'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Mis rutas'), findsNothing);
    expect(find.text('Pedidos'), findsWidgets);
  });
  testWidgets('Appearance is only inside account settings', (t) async {
    await open(t, session('ADMINISTRADOR', master: true));
    expect(find.byType(SelectorTema), findsNothing);
    await t.tap(find.byTooltip('Perfil y configuracion'));
    await t.pumpAndSettle();
    expect(find.byType(SelectorTema), findsOneWidget);
    expect(find.text('Auto'), findsOneWidget);
  });
}
