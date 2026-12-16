import 'package:alumvid_admin_web/shared/destino_aviso.dart';
import 'package:alumvid_admin_web/shared/notification_bell.dart';
import '../services/gps_tracking_service.dart';
import 'package:alumvid_admin_web/modulos/catalogo/catalogo_modulo.dart';
import 'package:alumvid_admin_web/modulos/compras/compras_modulo.dart';
import 'package:alumvid_admin_web/modulos/flota/flota_modulo.dart';
import 'package:alumvid_admin_web/modulos/ajustes/ajustes_modulo.dart';
import 'package:alumvid_admin_web/modulos/notificaciones/notificaciones_modulo.dart';
import 'package:alumvid_admin_web/services/push_service.dart';
import 'package:alumvid_admin_web/modulos/proveedores/proveedores_modulo.dart';
import 'package:alumvid_admin_web/modulos/dashboards/dashboards_modulo.dart';
import 'dart:async';
import 'package:alumvid_admin_web/services/api_service.dart' as shared;
import 'package:alumvid_admin_web/shared/gateway_client.dart';
import 'package:flutter/material.dart';

import '../core/sesion.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ui.dart';
import 'login_screen.dart';

import 'package:alumvid_admin_web/modulos/bodega/bodega_modulo.dart';
import 'package:alumvid_admin_web/modulos/inventario/inventario_modulo.dart';
import 'package:alumvid_admin_web/modulos/pedidos/pedidos_modulo.dart';
import 'package:alumvid_admin_web/modulos/piezas/piezas_modulo.dart';
import 'package:alumvid_admin_web/modulos/rutas/rutas_modulo.dart';
import 'package:alumvid_admin_web/modulos/usuarios/cambiar_clave.dart';
import 'package:alumvid_admin_web/modulos/usuarios/usuarios_modulo.dart';

import 'modulos/inicio_screen.dart';
import 'modulos/monitoreo_screen.dart';
import 'rutas_screen.dart';

/// Pantalla de inicio tras el login: muestra solo los módulos que permiten
/// los roles del usuario. Un chofer sin otros roles entra directo a sus rutas.
Widget pantallaInicial(Sesion s) => HomeShell(sesion: s);

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.sesion});
  final Sesion sesion;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late Sesion _vista = widget.sesion;
  Timer? _permissionTimer;
  int _authorizationRevision = 0;
  String _signature(Sesion s) {
    final grants = (s.usuario.permissions?.toList() ?? <String>[])..sort();
    return '${s.roles}:$grants:${s.usuario.master}';
  }

  void _identityChanged() {
    final user = shared.ApiService.currentIdentity.value;
    if (!mounted || user == null || user.id != _vista.usuario.id) return;
    final next = _vista.actualizar(user);
    if (_signature(next) == _signature(_vista)) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _vista = next;
      Sesion.actual = next;
      _indice = 0;
      _visitadas
        ..clear()
        ..add(0);
      _authorizationRevision++;
    });
  }

  List<Modulo> get _modulos => _vista.modulos;
  List<Modulo> get _principales => [
    for (final modulo in [Modulo.inicio, Modulo.pedidos, Modulo.inventario])
      if (_modulos.contains(modulo)) modulo,
    if (!_modulos.contains(Modulo.pedidos) &&
        _modulos.contains(Modulo.misRutas))
      Modulo.misRutas,
  ];
  List<Modulo> get _extra =>
      _modulos.where((m) => !_principales.contains(m)).toList();
  bool get _conMas => _extra.isNotEmpty;

  @override
  void initState() {
    super.initState();
    DestinoAviso.propio = _destinoAviso;
    PushService.sync().catchError((_) {});
    if (_vista.usuario.can('ROUTE_EXECUTE')) {
      GpsTrackingService.start(_vista.usuario.id).catchError((_) {});
    }
    GatewayClient.sessionExpired.addListener(_sesionExpirada);
    shared.ApiService.currentIdentity.addListener(_identityChanged);
    _permissionTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => shared.ApiService.getCurrentUser(),
    );
  }

  bool _saliendo = false;

  void _sesionExpirada() {
    if (!mounted || _saliendo) return;
    _saliendo = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Un aviso tocado lleva a su sección dentro de esta app, según lo que el usuario puede ver.
  Future<bool?> _destinoAviso(BuildContext _, AvisoPush aviso) async {
    void ir(Modulo m) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      _irA(m);
    }

    // Chofer: entregas y recorridos se atienden desde "Mis rutas".
    if ((aviso.seccion == 'rutas' || aviso.seccion == 'pedidos') &&
        _vista.puede(Modulo.misRutas)) {
      if (mounted) ir(Modulo.misRutas);
      return true;
    }
    final candidatos = switch (aviso.seccion) {
      'pedidos' => [Modulo.pedidos],
      'rutas' => [Modulo.rutas, Modulo.monitoreo],
      'inventario' => [Modulo.inventario, Modulo.catalogo],
      'compras' => [Modulo.compras, Modulo.inventario],
      'ajustes' => [Modulo.ajustes],
      'bodega' => [Modulo.bodega],
      _ => <Modulo>[],
    };
    final modulo = candidatos.where(_vista.puede).firstOrNull;
    if (modulo == null) return false;
    if (aviso.registro != null) return null; // Detalle del registro.
    if (mounted) ir(modulo);
    return true;
  }

  @override
  void dispose() {
    if (DestinoAviso.propio == _destinoAviso) DestinoAviso.propio = null;
    GatewayClient.sessionExpired.removeListener(_sesionExpirada);
    shared.ApiService.currentIdentity.removeListener(_identityChanged);
    _permissionTimer?.cancel();
    super.dispose();
  }

  int _indice = 0;

  /// Pestañas ya visitadas: se construyen bajo demanda y se conservan.
  final Set<int> _visitadas = {0};

  int get _totalPestanas => _principales.length + (_conMas ? 1 : 0);

  void _seleccionar(int i) => setState(() {
    _indice = i;
    _visitadas.add(i);
  });

  void _irA(Modulo m) {
    if (!_vista.puede(m)) return;
    final i = _principales.indexOf(m);
    if (i >= 0) {
      _seleccionar(i);
    } else {
      _abrirModulo(m);
    }
  }

  void _abrirModulo(Modulo m) {
    if (!_vista.puede(m)) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => _pantalla(m)));
  }

  Widget _pantalla(Modulo m) {
    final s = _vista;
    return switch (m) {
      Modulo.inicio =>
        s.esAdmin && s.usuario.can('DASHBOARD_READ')
            ? DashboardsModulo(user: s.usuario)
            : InicioScreen(sesion: s, onIrA: _irA, onPerfil: _perfil),
      Modulo.misRutas => RutasScreen(choferData: s.datos),
      Modulo.monitoreo => MonitoreoScreen(permisos: s.permisos),
      Modulo.rutas => RutasModulo(permisos: s.permisos),
      Modulo.pedidos => PedidosModulo(permisos: s.permisos),
      Modulo.inventario => InventarioModulo(permisos: s.permisos),
      Modulo.retazos => PiezasModulo(permisos: s.permisos),
      Modulo.bodega => BodegaModulo(permisos: s.permisos),
      Modulo.catalogo => CatalogoModulo(permisos: s.permisos),
      Modulo.compras => ComprasModulo(permisos: s.permisos),
      Modulo.flota => FlotaModulo(permisos: s.permisos),
      Modulo.ajustes => AjustesModulo(permisos: s.permisos),
      Modulo.notificaciones => const NotificacionesModulo(),
      Modulo.proveedores => ProveedoresModulo(permisos: s.permisos),
      Modulo.usuarios => UsuariosModulo(permisos: s.permisos),
    };
  }

  Future<void> _cerrarSesion() async {
    final ok = await confirmar(
      context,
      titulo: 'Cerrar sesión',
      mensaje: '¿Quieres salir de tu cuenta en este dispositivo?',
      accion: 'Cerrar sesión',
      peligro: true,
    );
    if (!ok) return;
    await Sesion.cerrar();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  void _perfil() {
    final s = _vista;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: _PerfilContenido(
              sesion: s,
              onCerrarSesion: () {
                Navigator.pop(ctx);
                _cerrarSesion();
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _cabeceraTrabajo() => Container(
    padding: const EdgeInsets.fromLTRB(18, 8, 14, 12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      children: [
        Icon(Icons.layers_outlined, color: AppColors.primary),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'AlumVid',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
        ),
        const NotificationBell(),
        IconButton(
          tooltip: 'Perfil y configuración',
          onPressed: _perfil,
          icon: AvatarIniciales(widget.sesion.usuario.fullName, radio: 17),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.

    return PopScope(
      canPop: _indice == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _seleccionar(0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _cabeceraTrabajo(),
              if (_vista.usuario.can('ROUTE_EXECUTE'))
                ValueListenableBuilder<String>(
                  valueListenable: GpsTrackingService.status,
                  builder: (context, message, _) => _AvisoGps(message),
                ),
              Expanded(
                child: IndexedStack(
                  key: ValueKey(_authorizationRevision),
                  index: _indice,
                  children: [
                    for (var i = 0; i < _totalPestanas; i++)
                      !_visitadas.contains(i)
                          ? const SizedBox.shrink()
                          : i < _principales.length
                          ? _pantalla(_principales[i])
                          : _MasScreen(modulos: _extra, onAbrir: _abrirModulo),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _indice,
          onDestinationSelected: _seleccionar,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final m in _principales)
              NavigationDestination(
                icon: Icon(m.icono),
                selectedIcon: Icon(m.iconoActivo),
                label: m.etiqueta,
              ),
            if (_conMas)
              const NavigationDestination(
                icon: Icon(Icons.apps_outlined),
                selectedIcon: Icon(Icons.apps),
                label: 'Más',
              ),
          ],
        ),
      ),
    );
  }
}

/// Estado del GPS de ruta como aviso compacto: color según gravedad y oculto
/// cuando no hay ruta activa ni datos pendientes (no aporta al chofer).
class _AvisoGps extends StatelessWidget {
  const _AvisoGps(this.mensaje);
  final String mensaje;

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.
    final m = mensaje.toLowerCase();
    if (m.startsWith('gps de ruta detenido') ||
        (m.startsWith('sin ruta activa') && m.contains('/ 0 '))) {
      return const SizedBox.shrink();
    }
    final (
      color,
      icono,
    ) = m.startsWith('gps activo') || m.startsWith('retorno confirmado')
        ? (AppColors.success, Icons.gps_fixed)
        : m.contains('sin permiso') ||
              m.contains('activa el gps') ||
              m.contains('detenido') ||
              m.contains('no se pudo')
        ? (AppColors.danger, Icons.gps_off)
        : (AppColors.warning, Icons.gps_not_fixed);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        color: color.withValues(alpha: .10),
        child: Row(
          children: [
            Icon(icono, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                mensaje,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Funciones adicionales del usuario, agrupadas por área. Separado del perfil:
/// aquí solo hay módulos de trabajo, nunca opciones de cuenta.
class _MasScreen extends StatelessWidget {
  const _MasScreen({required this.modulos, required this.onAbrir});
  final List<Modulo> modulos;
  final ValueChanged<Modulo> onAbrir;

  static const _areas = <(String, Set<Modulo>)>[
    (
      'Operación',
      {Modulo.misRutas, Modulo.monitoreo, Modulo.rutas, Modulo.pedidos},
    ),
    (
      'Inventario y compras',
      {
        Modulo.inventario,
        Modulo.retazos,
        Modulo.bodega,
        Modulo.catalogo,
        Modulo.compras,
        Modulo.ajustes,
        Modulo.proveedores,
      },
    ),
    ('Flota y administración', {Modulo.flota, Modulo.usuarios}),
    ('Avisos', {Modulo.notificaciones}),
  ];

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.
    final agrupados = [
      for (final (titulo, miembros) in _areas)
        (titulo, modulos.where(miembros.contains).toList()),
      (
        'Otros',
        modulos.where((m) => !_areas.any((a) => a.$2.contains(m))).toList(),
      ),
    ].where((g) => g.$2.isNotEmpty);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        const Text(
          'Más opciones',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Funciones adicionales habilitadas para tu usuario.',
          style: TextStyle(color: AppColors.textMuted),
        ),
        for (final (titulo, lista) in agrupados) ...[
          SeccionTitulo(titulo),
          LayoutBuilder(
            builder: (context, c) {
              final columnas = c.maxWidth >= 520 ? 3 : 2;
              final ancho = (c.maxWidth - 12 * (columnas - 1)) / columnas;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final m in lista)
                    SizedBox(
                      width: ancho,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => onAbrir(m),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: .10,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    m.iconoActivo,
                                    color: AppColors.primary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    m.etiqueta,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _PerfilContenido extends StatelessWidget {
  const _PerfilContenido({required this.sesion, required this.onCerrarSesion});
  final Sesion sesion;
  final VoidCallback onCerrarSesion;

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.

    final u = sesion.usuario;
    final servidor =
        Uri.tryParse(ApiService.baseUrl)?.authority ?? ApiService.baseUrl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AvatarIniciales(u.fullName, radio: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    u.fullName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    u.identification,
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final r in u.roles)
              EstadoChip(r, texto: humanizar(r), color: AppColors.primaryLight),
          ],
        ),
        const SizedBox(height: 8),
        DatoFila('Correo', u.email, icono: Icons.mail_outline),
        DatoFila('Servidor', servidor, icono: Icons.dns_outlined),
        const SizedBox(height: 12),
        const SelectorTema(),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => cambiarMiClave(
            context,
            alTerminar: () async {
              await Sesion.cerrar();
              if (!context.mounted) return;
              Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (_) => false,
              );
            },
          ),
          icon: const Icon(Icons.key_outlined),
          label: const Text('Cambiar mi contraseña'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onCerrarSesion,
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          icon: const Icon(Icons.logout),
          label: const Text('Cerrar sesión'),
        ),
      ],
    );
  }
}
