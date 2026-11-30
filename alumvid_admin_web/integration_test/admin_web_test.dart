import 'package:alumvid_admin_web/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:alumvid_admin_web/main.dart' as app;
import 'package:alumvid_admin_web/services/api_service.dart';
import 'package:alumvid_admin_web/screens/admin_dashboard_screen.dart';
import 'package:alumvid_admin_web/modulos/pedidos/pedidos_modulo.dart';
import 'package:alumvid_admin_web/modulos/inventario/inventario_modulo.dart';
import 'package:alumvid_admin_web/modulos/piezas/piezas_modulo.dart';
import 'package:alumvid_admin_web/modulos/bodega/bodega_modulo.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (
      var attempt = 0;
      attempt < 100 && finder.evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(finder, findsWidgets);
  }

  testWidgets(
    'Web: login real, pedidos, bodega, inventario, retazos y logout',
    (tester) async {
      const identifier = String.fromEnvironment('ALUMVID_QA_IDENTIFIER');
      const password = String.fromEnvironment('ALUMVID_QA_PASSWORD');
      expect(identifier, isNotEmpty, reason: 'Usa scripts/test-admin-web.ps1');
      expect(password, isNotEmpty, reason: 'Usa scripts/test-admin-web.ps1');
      await ApiService.logout();
      app.main();
      try {
        await waitFor(tester, find.byType(TextField));
        await tester.enterText(find.byType(TextField).at(0), identifier);
        await tester.enterText(find.byType(TextField).at(1), password);
        await tester.tap(find.byType(ElevatedButton).first);
        await waitFor(tester, find.byType(AdminDashboardScreen));
        for (final entry in <(String, Type)>[
          ('Pedidos', PedidosModulo),
          ('Bodega', BodegaModulo),
          ('Inventario', InventarioModulo),
        ]) {
          await tester.tap(find.text(entry.$1).first);
          await waitFor(tester, find.byType(entry.$2));
          await tester.pump(const Duration(seconds: 2));
          expect(tester.takeException(), isNull);
        }
        // Los retazos viven dentro de Inventario.
        await tester.tap(find.text('Buscar retazos'));
        await waitFor(tester, find.byType(BuscadorPiezas));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(PopupMenuButton<String>).first);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Cerrar Sesión').last);
        await waitFor(tester, find.byType(LoginScreen));
        expect(
          await ApiService.getToken() == null,
          isTrue,
          reason: 'La sesión debe eliminarse después del logout',
        );
      } finally {
        await ApiService.logout();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
