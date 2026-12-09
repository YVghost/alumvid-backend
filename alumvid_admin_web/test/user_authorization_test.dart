import 'package:flutter_test/flutter_test.dart';
import 'package:alumvid_admin_web/models/user.dart';
import 'package:alumvid_admin_web/shared/permisos.dart';

void main() {
  test(
    'Login identity keeps primary role separate from effective extra functions',
    () {
      final user = AppUser.fromJson({
        'id': 'qa',
        'roles': ['VENDEDOR'],
        'primaryRole': 'VENDEDOR',
        'active': true,
        'permissions': ['ORDERS_READ', 'ROUTE_OWN_READ', 'ROUTE_EXECUTE'],
        'additionalPermissions': ['ROUTE_OWN_READ', 'ROUTE_EXECUTE'],
        'authorizationReviewRequired': true,
      });
      expect(user.primaryRole, 'VENDEDOR');
      expect(user.can('ROUTE_EXECUTE'), isTrue);
      expect(user.isAdmin, isFalse);
      expect(Permisos(user).gestionaUsuarios, isFalse);
      expect(user.authorizationReviewRequired, isTrue);
    },
  );
  test('Explicit missing grants never fall back to a broad role', () {
    final user = AppUser.fromJson({
      'roles': ['ADMINISTRADOR'],
      'permissions': [],
      'master': false,
    });
    expect(user.can('COST_READ'), isFalse);
    expect(user.can('USERS_MANAGE'), isFalse);
  });
  test('Legacy response fallback cannot invent additional functions', () {
    final user = AppUser.fromJson({
      'roles': ['VENDEDOR'],
      'master': false,
    });
    expect(user.can('ORDERS_READ'), isTrue);
    expect(user.can('ROUTE_EXECUTE'), isFalse);
  });
}
