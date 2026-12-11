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
    PushService.sync().catchError((_) {});
    if(_vista.usuario.can('ROUTE_EXECUTE')) GpsTrackingService.start(_vista.usuario.id).catchError((_) {});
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

  @override
  void dispose() {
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
          tooltip: 'Perfil y configuracion',
          onPressed: _perfil,
          icon: AvatarIniciales(widget.sesion.usuario.fullName, radio: 17),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.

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
              if(_vista.usuario.can('ROUTE_EXECUTE'))ValueListenableBuilder<String>(valueListenable:GpsTrackingService.status,builder:(context,message,_)=>Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:3),child:Text(message,style:Theme.of(context).textTheme.bodySmall))),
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
                          : _MasScreen(
                              modulos: _extra,
                              sesion: _vista,
                              onAbrir: _abrirModulo,
                              onCerrarSesion: _cerrarSesion,
                            ),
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

class _MasScreen extends StatelessWidget {
  const _MasScreen({
    required this.modulos,
    required this.sesion,
    required this.onAbrir,
    required this.onCerrarSesion,
  });
  final List<Modulo> modulos;
  final Sesion sesion;
  final ValueChanged<Modulo> onAbrir;
  final VoidCallback onCerrarSesion;

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.

    Theme.of(context); // Rebuild semantic colors when the appearance changes.

    return Scaffold(
      appBar: AppBar(title: const Text('Más')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const SeccionTitulo('Módulos'),
          Card(
            child: Column(
              children: [
                for (final m in modulos)
                  ListTile(
                    leading: Icon(m.iconoActivo, color: AppColors.primaryLight),
                    title: Text(
                      m.etiqueta,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => onAbrir(m),
                  ),
              ],
            ),
          ),
        ],
      ),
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
