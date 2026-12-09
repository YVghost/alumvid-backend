import '../shared/authorization_catalog.dart';

class AppUser {
  final String id;
  final String identification;
  final String fullName;
  final String email;
  final String? telefono;
  final List<String> roles;
  final Set<String>? permissions;
  final Set<String> additionalPermissions;
  final bool authorizationReviewRequired;
  final bool master;
  final bool active;
  final bool mustChangePassword;

  AppUser({
    required this.id,
    required this.identification,
    required this.fullName,
    required this.email,
    this.telefono,
    required this.roles,
    this.permissions,
    this.additionalPermissions = const {},
    this.authorizationReviewRequired = false,
    required this.master,
    required this.active,
    this.mustChangePassword = false,
  });

  bool can(String permission) {
    if (permissions != null) return permissions!.contains(permission);
    // Compatibility only for responses predating the explicit permission contract.
    return (master && permission == 'USERS_MANAGE') ||
        roles.any((r) => rolePermissions[r]?.contains(permission) ?? false);
  }

  String get primaryRole => roles.isEmpty ? '' : roles.first;

  bool get isAdmin => roles.contains('ADMINISTRADOR');

  factory AppUser.fromJson(Map<String, dynamic> json) {
    List<String> parsedRoles = [];
    if (json['roles'] is List) {
      parsedRoles = (json['roles'] as List).map((r) => r.toString()).toList();
    } else if (json['roles'] is String) {
      parsedRoles = (json['roles'] as String)
          .split(',')
          .map((r) => r.trim())
          .toList();
    }

    return AppUser(
      id: json['id']?.toString() ?? '',
      identification: json['identification']?.toString() ?? '',
      fullName:
          json['fullName']?.toString() ??
          json['nombre']?.toString() ??
          'Usuario',
      email: json['email']?.toString() ?? '',
      telefono: json['telefono']?.toString(),
      roles: parsedRoles,
      permissions: json['permissions'] is List
          ? (json['permissions'] as List).map((e) => '$e').toSet()
          : null,
      additionalPermissions: (json['additionalPermissions'] as List? ?? [])
          .map((e) => '$e')
          .toSet(),
      authorizationReviewRequired: json['authorizationReviewRequired'] == true,
      master: json['master'] == true,
      active: json['active'] != false,
      mustChangePassword: json['mustChangePassword'] == true,
    );
  }
}
