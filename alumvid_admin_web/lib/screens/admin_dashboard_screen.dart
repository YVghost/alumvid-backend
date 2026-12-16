import '../shared/destino_aviso.dart';
import '../shared/notification_bell.dart';
import '../modulos/flota/flota_modulo.dart';
import '../modulos/ajustes/ajustes_modulo.dart';
import '../modulos/notificaciones/notificaciones_modulo.dart';
import '../services/push_service.dart';
import '../modulos/proveedores/proveedores_modulo.dart';
import '../modulos/dashboards/dashboards_modulo.dart';
import '../shared/gateway_client.dart';
import '../shared/tema.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/chofer.dart';
import '../models/despacho.dart';
import '../models/ruta.dart';
import '../models/telemetria.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/websocket_service.dart';
import '../theme/app_theme.dart';
import '../modulos/bodega/bodega_modulo.dart';
import '../modulos/inventario/inventario_modulo.dart';
import '../modulos/pedidos/pedidos_modulo.dart';
import '../modulos/rutas/ruta_detalle.dart';
import '../modulos/rutas/rutas_modulo.dart';
import '../modulos/usuarios/cambiar_clave.dart';
import '../modulos/usuarios/usuarios_modulo.dart';
import '../shared/adaptable.dart';
import '../shared/permisos.dart';
import '../views/kanban_view.dart';
import '../widgets/epod_dialog.dart';
import '../widgets/live_map_widget.dart';
import '../widgets/paradas_list_widget.dart';
import '../widgets/ruta_card.dart';
import '../widgets/auditoria_historico_dialog.dart';
import '../utils/app_toast.dart';
import 'login_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  final AppUser user;

  const AdminDashboardScreen({super.key, required this.user});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late AppUser _currentUser = widget.user;
  Timer? _permissionTimer;
  bool _sessionRedirecting = false;
  void _sessionExpired() {
    if (!mounted || _sessionRedirecting) return;
    _sessionRedirecting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _authorizationChanged() {
    final next = ApiService.currentIdentity.value;
    if (!mounted || next == null || next.id != _currentUser.id) return;
    if ('${next.roles}:${next.permissions}:${next.master}' ==
        '${_currentUser.roles}:${_currentUser.permissions}:${_currentUser.master}') {
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _currentUser = next;
      _selectedTabIndex = 8;
    });
  }

  final WebSocketService _wsService = WebSocketService();
  final GlobalKey<LiveMapWidgetState> _mapWidgetKey =
      GlobalKey<LiveMapWidgetState>();

  // 0 = Monitoreo, 1 = Despachos, 2 = Rutas, 3 = Pedidos,
  // 5 = Bodega, 6 = Inventario (incluye retazos), 7 = Usuarios
  int _selectedTabIndex = 8;
  int _mobileMapSubIndex = 0; // Para vista 0 en móvil: 0 = Mapa, 1 = Rutas

  List<Ruta> _rutas = [];
  List<Chofer> _choferes = [];
  Ruta? _rutaSeleccionada;
  final Map<String, TelemetriaGps> _telemetriaChoferes = {};
  List<LatLng> _puntosPolilinea = [];
  Timer? _telemetriaPollingTimer;
  bool _recalculandoPolilinea = false;

  bool _esCoordenadaQuito(double lat, double lon) {
    return lat > -0.5 && lat < 0.2 && lon > -78.8 && lon < -78.2;
  }

  String _filtroEstado = 'TODAS';
  bool _cargando = true;
  DateTimeRange? _rangoFiltro;

  bool _estaEnRango(DateTime? dt, DateTimeRange? range) {
    if (range == null) return true;
    if (dt == null) return false;
    // Ajustar a hora de Ecuador (UTC-5) para comparar fechas correctamente
    final ecDt = dt.toUtc().subtract(const Duration(hours: 5));
    final start = DateTime(
      range.start.year,
      range.start.month,
      range.start.day,
      0,
      0,
      0,
    );
    final end = DateTime(
      range.end.year,
      range.end.month,
      range.end.day,
      23,
      59,
      59,
    );
    final localDt = DateTime(
      ecDt.year,
      ecDt.month,
      ecDt.day,
      ecDt.hour,
      ecDt.minute,
      ecDt.second,
    );
    return localDt.isAfter(start.subtract(const Duration(seconds: 1))) &&
        localDt.isBefore(end.add(const Duration(seconds: 1)));
  }

  List<Ruta> get _rutasDelPeriodo {
    if (_rangoFiltro == null) {
      return List<Ruta>.from(_rutas);
    }

    return _rutas.where((r) {
      // Filtrar estrictamente por fecha de creación, inicio o fin según el rango seleccionado
      return _estaEnRango(r.fechaCreacion, _rangoFiltro) ||
          _estaEnRango(r.fechaInicio, _rangoFiltro) ||
          _estaEnRango(r.fechaFin, _rangoFiltro);
    }).toList();
  }

  List<Ruta> get _rutasDelDia => _rutasDelPeriodo;

  void _abrirAuditoriaHistorico() {
    showDialog(
      context: context,
      builder: (_) => AuditoriaHistoricoDialog(
        todasLasRutas: _rutas,
        rangoInicial:
            _rangoFiltro ??
            DateTimeRange(start: DateTime.now(), end: DateTime.now()),
        onRangoCambiado: (nuevoRango) {
          setState(() {
            _rangoFiltro = nuevoRango;
            if (_rutaSeleccionada != null &&
                !_estaEnRango(_rutaSeleccionada!.fechaCreacion, nuevoRango)) {
              _rutaSeleccionada = null;
              _puntosPolilinea = [];
            }
          });
        },
        onVerEnMapa: (ruta) {
          setState(() {
            _selectedTabIndex = 0;
            _seleccionarRuta(ruta);
          });
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    DestinoAviso.propio = _destinoAviso;
    PushService.sync().catchError((_) {});
    _inicializarDatos();
    _iniciarSuscripcionWebSocket();
    ApiService.currentIdentity.addListener(_authorizationChanged);
    GatewayClient.sessionExpired.addListener(_sessionExpired);
    _permissionTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => ApiService.getCurrentUser(),
    );
  }

  /// Avisos sin registro concreto abren la pestaña de su sección en el panel.
  Future<bool?> _destinoAviso(BuildContext _, AvisoPush aviso) async {
    if (aviso.registro != null) return null; // Detalle en panel lateral.
    final tab = switch (aviso.seccion) {
      'rutas' => 2,
      'pedidos' => 3,
      'bodega' => 5,
      'inventario' || 'compras' => 6,
      'ajustes' => 10,
      _ => null,
    };
    if (tab == null) return false;
    if (!mounted) return true;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _selectedTabIndex = tab);
    return true;
  }

  @override
  void dispose() {
    if (DestinoAviso.propio == _destinoAviso) DestinoAviso.propio = null;
    _permissionTimer?.cancel();
    ApiService.currentIdentity.removeListener(_authorizationChanged);
    GatewayClient.sessionExpired.removeListener(_sessionExpired);
    _telemetriaPollingTimer?.cancel();
    _wsService.dispose();
    super.dispose();
  }

  void _iniciarSuscripcionWebSocket() {
    _wsService.addTelemetriaListener((telemetria) {
      if (!mounted) return;
      if (!_esCoordenadaQuito(telemetria.latitud, telemetria.longitud)) return;
      setState(() {
        final key =
            (telemetria.choferId != null && telemetria.choferId!.isNotEmpty)
            ? telemetria.choferId!
            : (telemetria.choferNombre ?? 'chofer');
        _telemetriaChoferes[key] = telemetria;
        if (telemetria.choferNombre != null &&
            telemetria.choferNombre!.isNotEmpty) {
          _telemetriaChoferes[telemetria.choferNombre!] = telemetria;
        }
      });
      _actualizarPolilineaEnVivo(telemetria);
    });

    _wsService.addTableroListener(() {
      _recargarDatosSilencioso();
    });

    _wsService.connect();
  }

  Future<void> _inicializarDatos() async {
    setState(() => _cargando = true);
    // 1. Cargar telemetría GPS primero para tener coordenadas reales del chofer en memoria
    await _cargarTelemetriaActiva();
    // 2. Cargar rutas y demás datos operativos
    await Future.wait([
      _cargarRutas(),
      _cargarChoferes(),
      _cargarEstadisticasInventario(),
    ]);
    if (mounted) {
      setState(() => _cargando = false);
      _telemetriaPollingTimer?.cancel();
      _telemetriaPollingTimer = Timer.periodic(const Duration(seconds: 3), (
        timer,
      ) {
        if (mounted) {
          _cargarTelemetriaActiva();
          if (timer.tick % 4 == 0) _recargarDatosSilencioso();
        }
      });
    }
  }

  Future<void> _cargarTelemetriaActiva() async {
    try {
      final list = await ApiService.obtenerTelemetriaActiva();
      if (!mounted) return;
      setState(() {
        for (final tel in list) {
          if (!_esCoordenadaQuito(tel.latitud, tel.longitud)) continue;
          final key = (tel.choferId != null && tel.choferId!.isNotEmpty)
              ? tel.choferId!
              : (tel.choferNombre ?? 'chofer');
          _telemetriaChoferes[key] = tel;
          if (tel.choferNombre != null && tel.choferNombre!.isNotEmpty) {
            _telemetriaChoferes[tel.choferNombre!] = tel;
          }
        }
      });

      if (_rutaSeleccionada != null && list.isNotEmpty) {
        for (final tel in list) {
          if (_esCoordenadaQuito(tel.latitud, tel.longitud)) {
            _actualizarPolilineaEnVivo(tel);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _cargarRutas() async {
    try {
      final list = await ApiService.obtenerRutas();
      if (!mounted) return;
      setState(() {
        _rutas = list;
        if (_rutaSeleccionada != null) {
          final index = list.indexWhere((r) => r.id == _rutaSeleccionada!.id);
          if (index != -1) {
            _rutaSeleccionada = list[index];
          } else {
            _rutaSeleccionada = null;
            _puntosPolilinea = [];
            final activas = list.where((r) => r.isEnCurso).toList();
            if (activas.isNotEmpty) {
              _seleccionarRuta(activas.first);
            }
          }
        } else {
          final activas = list.where((r) => r.isEnCurso).toList();
          if (activas.isNotEmpty) {
            _seleccionarRuta(activas.first);
          }
        }
      });
    } catch (e) {
      debugPrint('Error cargando rutas: $e');
    }
  }

  Future<void> _cargarChoferes() async {
    try {
      final ch = await ApiService.obtenerChoferes();
      if (!mounted) return;
      setState(() => _choferes = ch);
    } catch (_) {}
  }

  Future<void> _cargarEstadisticasInventario() async {
    try {
      await ApiService.obtenerProductos(page: 0, size: 1);
    } catch (_) {}
  }

  Future<void> _recargarDatosSilencioso() async {
    try {
      final list = await ApiService.obtenerRutas();
      if (!mounted) return;
      setState(() {
        _rutas = list;
        if (_rutaSeleccionada != null) {
          final index = list.indexWhere((r) => r.id == _rutaSeleccionada!.id);
          if (index != -1) {
            _rutaSeleccionada = list[index];
          } else {
            _rutaSeleccionada = null;
            _puntosPolilinea = [];
          }
        }
      });
    } catch (_) {}
    _cargarTelemetriaActiva();
  }

  Future<void> _seleccionarRuta(Ruta ruta) async {
    setState(() {
      _rutaSeleccionada = ruta;
      _puntosPolilinea = [];
    });

    if (ruta.paradas.isNotEmpty) {
      // Buscar telemetría activa del chofer asignado en la zona de Quito
      TelemetriaGps? telChofer;
      if (ruta.choferId != null &&
          _telemetriaChoferes.containsKey(ruta.choferId)) {
        telChofer = _telemetriaChoferes[ruta.choferId];
      } else if (ruta.choferNombre != null &&
          _telemetriaChoferes.containsKey(ruta.choferNombre)) {
        telChofer = _telemetriaChoferes[ruta.choferNombre];
      } else {
        for (final t in _telemetriaChoferes.values) {
          if (_esCoordenadaQuito(t.latitud, t.longitud)) {
            telChofer = t;
            break;
          }
        }
      }

      // La polilínea NACE ÚNICA Y EXCLUSIVAMENTE EN EL CHOFER.
      // Jamás debe nacer en la bodega ni conectar la bodega a la ruta.
      if (telChofer != null &&
          _esCoordenadaQuito(telChofer.latitud, telChofer.longitud)) {
        await _recalcularTrazoDesdeChofer(
          LatLng(telChofer.latitud, telChofer.longitud),
        );
      } else {
        // Si aún no hay señal GPS del chofer, no se dibuja línea desde bodega
        if (mounted) setState(() => _puntosPolilinea = []);
      }
    }
  }

  void _actualizarPolilineaEnVivo(TelemetriaGps telemetria) {
    if (_rutaSeleccionada == null) return;
    final ruta = _rutaSeleccionada!;

    final bool coincideChofer =
        (ruta.choferId != null && ruta.choferId == telemetria.choferId) ||
        (ruta.choferNombre != null &&
            ruta.choferNombre == telemetria.choferNombre) ||
        (ruta.isEnCurso && _telemetriaChoferes.length <= 2);

    if (!coincideChofer) return;

    final posChofer = LatLng(telemetria.latitud, telemetria.longitud);

    // Recalcular el trazo desde el chofer hacia las paradas pendientes con OSRM
    _recalcularTrazoDesdeChofer(posChofer);
  }

  Future<void> _recalcularTrazoDesdeChofer(LatLng posChofer) async {
    if (_recalculandoPolilinea || _rutaSeleccionada == null) return;
    _recalculandoPolilinea = true;
    try {
      final paradasPendientes = _rutaSeleccionada!.paradas
          .where(
            (p) =>
                p.pedido != null && !p.isEntregado && p.estado != 'CANCELADA',
          )
          .toList();
      if (paradasPendientes.isEmpty) return;

      List<LatLng> nuevosPuntos = [];
      double origLat = posChofer.latitude;
      double origLon = posChofer.longitude;

      for (final p in paradasPendientes) {
        final destLat = p.pedido!.latitudDestino;
        final destLon = p.pedido!.longitudDestino;
        final tramo = await ApiService.trazarRutaVial(
          origLat,
          origLon,
          destLat,
          destLon,
        );
        for (final c in tramo) {
          nuevosPuntos.add(LatLng(c[0], c[1]));
        }
        origLat = destLat;
        origLon = destLon;
      }

      if (mounted && nuevosPuntos.isNotEmpty) {
        setState(() => _puntosPolilinea = nuevosPuntos);
      }
    } catch (_) {
    } finally {
      _recalculandoPolilinea = false;
    }
  }

  List<Ruta> get _rutasFiltradas {
    final delDia = _rutasDelDia;
    if (_filtroEstado == 'TODAS') return delDia;
    return delDia.where((r) => r.estado == _filtroEstado).toList();
  }

  Permisos get _permisos => Permisos(_currentUser);

  /// Las paradas nacen de pedidos: se gestionan en el detalle de la ruta.
  Future<void> _abrirAgregarParadaDialog(Ruta ruta) async {
    await abrirPanel(
      context,
      (_) => RutaDetalle(rutaId: ruta.id, permisos: _permisos),
      ancho: 680,
    );
    await _cargarRutas();
    if (_rutaSeleccionada != null && _rutaSeleccionada!.id == ruta.id) {
      final actual = _rutas.where((r) => r.id == ruta.id).firstOrNull;
      if (actual != null) _seleccionarRuta(actual);
    }
  }

  Future<void> _reoptimizarRutaDesdeDashboard(Ruta ruta) async {
    try {
      double lat = -0.089290;
      double lon = -78.439607;
      if (ruta.choferId != null &&
          _telemetriaChoferes.containsKey(ruta.choferId)) {
        final tel = _telemetriaChoferes[ruta.choferId]!;
        lat = tel.latitud;
        lon = tel.longitud;
      }

      final res = await ApiService.optimizarRutaChofer(
        ruta.id,
        latitud: lat,
        longitud: lon,
      );
      await _cargarRutas();
      _seleccionarRuta(res);

      if (mounted) {
        AppToast.success(context, 'Orden de paradas reoptimizado.');
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, 'Error al re-optimizar ruta: $e');
      }
    }
  }

  void _abrirEpodDialog(Despacho despacho) {
    showDialog(
      context: context,
      builder: (_) => EpodDialog(despacho: despacho),
    );
  }

  Future<void> _reasignarChoferDialog(Ruta ruta) async {
    String? choferIdSel = ruta.choferId;
    final nuevoChofer = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: Text('Reasignar chofer · ${ruta.codigoRuta}'),
          content: DropdownButtonFormField<String>(
            initialValue: choferIdSel,
            decoration: const InputDecoration(labelText: 'Nuevo chofer'),
            dropdownColor: AppTheme.surfaceCard,
            items: _choferes.map((c) {
              return DropdownMenuItem(
                value: c.id,
                child: Text('${c.nombre} (${c.estadoDisponibilidad})'),
              );
            }).toList(),
            onChanged: (val) {
              setDState(() => choferIdSel = val);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'Cancelar',
                style: TextStyle(color: AppTheme.textMuted),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, choferIdSel),
              child: const Text('Asignar chofer'),
            ),
          ],
        ),
      ),
    );

    if (nuevoChofer != null && nuevoChofer != ruta.choferId) {
      try {
        final actualizada = await ApiService.asignarChoferRuta(
          ruta.id,
          nuevoChofer,
        );
        if (!mounted) return;
        AppToast.success(context, 'Chofer reasignado exitosamente.');
        await _cargarRutas();
        _seleccionarRuta(actualizada);
      } catch (e) {
        if (!mounted) return;
        AppToast.error(context, 'Error al asignar chofer: $e');
      }
    }
  }

  Future<void> _iniciarRuta(Ruta ruta) async {
    final conf = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Iniciar ruta'),
        content: Text(
          '¿Marcar la ruta ${ruta.codigoRuta} como en curso? El chofer verá sus paradas activas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.statusEnCurso,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Iniciar ruta'),
          ),
        ],
      ),
    );

    if (conf == true) {
      try {
        final iniciada = await ApiService.iniciarRuta(ruta.id);
        if (!mounted) return;
        AppToast.warning(context, 'Ruta ${iniciada.codigoRuta} en curso.');
        await _cargarRutas();
        _seleccionarRuta(iniciada);
      } catch (e) {
        if (!mounted) return;
        AppToast.error(context, 'Error al iniciar ruta: $e');
      }
    }
  }

  Future<void> _cancelarRuta(Ruta ruta) async {
    final motivoCtrl = TextEditingController();
    final conf = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Cancelar ruta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('¿Seguro que desea cancelar la ruta ${ruta.codigoRuta}?'),
            const SizedBox(height: 12),
            TextField(
              controller: motivoCtrl,
              decoration: const InputDecoration(
                labelText: 'Motivo de cancelación',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.statusAlerta,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancelar ruta'),
          ),
        ],
      ),
    );

    if (conf == true) {
      try {
        await ApiService.cancelarRuta(ruta.id, motivoCtrl.text.trim());
        if (!mounted) return;
        AppToast.success(context, 'Ruta cancelada exitosamente.');
        await _cargarRutas();
        setState(() => _rutaSeleccionada = null);
      } catch (e) {
        if (!mounted) return;
        AppToast.error(context, 'Error al cancelar: $e');
      }
    }
  }

  Future<void> _eliminarParada(Despacho parada) async {
    if (_rutaSeleccionada == null) return;
    try {
      final act = await ApiService.eliminarDestinoRuta(
        _rutaSeleccionada!.id,
        parada.id,
      );
      if (!mounted) return;
      AppToast.success(context, 'Parada eliminada.');
      await _cargarRutas();
      _seleccionarRuta(act);
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, 'Error al eliminar: $e');
    }
  }

  void _cerrarSesion() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Map<String, String> get _titulosPestana {
    switch (_selectedTabIndex) {
      case 13:
        return {'title': 'Flota', 'subtitle': 'Vehículos y asignación a rutas'};
      case 10:
        return {
          'title': 'Ajustes',
          'subtitle': 'Solicitudes y aprobaciones de inventario',
        };
      case 11:
        return {
          'title': 'Notificaciones',
          'subtitle': 'Bandeja de avisos operativos',
        };
      case 9:
        return {
          'title': 'Proveedores',
          'subtitle': 'Datos de contacto e historial de compras',
        };
      case 8:
        return {
          'title': 'Centro de control',
          'subtitle': 'Indicadores para decidir sobre el negocio',
        };
      case 0:
        return {
          'title': 'Monitoreo en vivo',
          'subtitle': 'Ubicación de los choferes y avance de las rutas activas',
        };
      case 1:
        return {
          'title': 'Despachos',
          'subtitle': 'Rutas organizadas por estado de avance',
        };
      case 2:
        return {
          'title': 'Rutas y entregas',
          'subtitle':
              'Pedidos por asignar, rutas por estado y choferes disponibles',
        };
      case 3:
        return {
          'title': 'Pedidos y clientes',
          'subtitle': 'Ventas, reservas, preparación y entregas',
        };
      case 5:
        return {
          'title': 'Bodega',
          'subtitle': 'Dónde está cada material y traslados entre espacios',
        };
      case 6:
        return {
          'title': 'Inventario',
          'subtitle': 'Existencias, planchas completas y retazos por material',
        };
      case 7:
        return {
          'title': 'Usuarios',
          'subtitle': 'Colaboradores, roles y auditoría de seguridad',
        };
      default:
        return {'title': 'AlumVid', 'subtitle': 'Gestión integral'};
    }
  }

  /// Por debajo de este ancho (teléfonos) el menú lateral pasa a ser un
  /// menú desplegable y la cabecera se compacta.
  static const double _anchoMovil = 700;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    if (!_currentUser.isAdmin) {
      return const Scaffold(
        body: Center(
          child: Text(
            'El acceso administrativo fue revocado. Utiliza la aplicacion correspondiente a tus funciones.',
          ),
        ),
      );
    }

    Theme.of(context); // Rebuild semantic colors when the appearance changes.

    final movil = MediaQuery.sizeOf(context).width < _anchoMovil;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppTheme.background,
      drawer: movil
          ? Drawer(
              width: 286,
              backgroundColor: AppColors.surface,
              child: _buildSlimSidebar(enMenu: true),
            )
          : null,
      body: movil
          ? Column(
              children: [
                SafeArea(bottom: false, child: _buildTopBar(movil: true)),
                Expanded(
                  child: CabeceraExterna(child: _buildContenidoPestanaActiva()),
                ),
              ],
            )
          : _buildDesktopFullLayout(),
    );
  }

  Widget _buildDesktopFullLayout() {
    return Row(
      children: [
        // Barra Lateral Slim fija (no invasiva)
        _buildSlimSidebar(),

        // Contenedor Principal
        Expanded(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: CabeceraExterna(child: _buildContenidoPestanaActiva()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // BARRA LATERAL (SIDEBAR) SLIM & ELEGANTE - NO INVASIVA
  Widget _buildSlimSidebar({bool enMenu = false}) {
    // Agrupado por área de trabajo: el orden sigue el flujo del negocio.
    final grupos = <(String, List<(int, String, IconData, Color)>)>[
      (
        '',
        [
          (
            8,
            'Centro de control',
            Icons.space_dashboard_outlined,
            AppColors.lavender,
          ),
        ],
      ),
      (
        'OPERACIÓN',
        [
          (3, 'Pedidos', Icons.receipt_long_outlined, AppColors.lavender),
          (2, 'Rutas y entregas', Icons.alt_route_outlined, AppColors.sky),
          (0, 'Monitoreo', Icons.radar_outlined, AppColors.mint),
          (1, 'Despachos', Icons.view_kanban_outlined, AppColors.peach),
        ],
      ),
      (
        'INVENTARIO Y COMPRAS',
        [
          (6, 'Inventario', Icons.inventory_2_outlined, AppColors.sky),
          (5, 'Bodega', Icons.grid_view_outlined, AppColors.mint),
          (10, 'Ajustes', Icons.fact_check_outlined, AppColors.peach),
          (9, 'Proveedores', Icons.storefront_outlined, AppColors.mint),
          (13, 'Flota', Icons.local_shipping_outlined, AppColors.sky),
        ],
      ),
      (
        'ADMINISTRACIÓN',
        [
          if (_permisos.gestionaUsuarios)
            (7, 'Usuarios', Icons.people_alt_outlined, AppColors.rose),
          (
            11,
            'Notificaciones',
            Icons.notifications_outlined,
            AppColors.lavender,
          ),
        ],
      ),
    ];
    final compact = !enMenu && MediaQuery.sizeOf(context).width < 1080;
    return Container(
      width: enMenu ? null : (compact ? 84 : 236),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 16 : 22, 22, 16, 12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.lavender,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.layers_outlined,
                      color: Color(0xFF65549C),
                      size: 26,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AlumVid',
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.7,
                            ),
                          ),
                          Text(
                            'GESTIÓN INTEGRAL',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 9,
                              letterSpacing: 1.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                key: const ValueKey('admin-navigation'),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final g in grupos)
                    if (g.$2.isNotEmpty) ...[
                      if (g.$1.isNotEmpty)
                        compact
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Divider(color: AppColors.border),
                              )
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  14,
                                  12,
                                  6,
                                ),
                                child: Text(
                                  g.$1,
                                  style: TextStyle(
                                    color: AppColors.textDim,
                                    fontSize: 10,
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                      for (final e in g.$2)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Tooltip(
                            key: ValueKey('nav-${e.$2}'),
                            message: compact ? e.$2 : '',
                            child: Material(
                              color: _selectedTabIndex == e.$1
                                  ? AppColors.primary.withValues(alpha: .10)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(13),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(13),
                                onTap: () {
                                  setState(() => _selectedTabIndex = e.$1);
                                  if (enMenu) Navigator.of(context).pop();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: Apariencia.instancia.esOscuro
                                              ? e.$4.withValues(alpha: .13)
                                              : e.$4,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Icon(
                                          e.$3,
                                          size: 19,
                                          color: Apariencia.instancia.esOscuro
                                              ? e.$4
                                              : const Color(0xFF536078),
                                        ),
                                      ),
                                      if (!compact) ...[
                                        const SizedBox(width: 11),
                                        Expanded(
                                          child: Text(
                                            e.$2,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight:
                                                  _selectedTabIndex == e.$1
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: _selectedTabIndex == e.$1
                                                  ? AppColors.primary
                                                  : AppColors.textMuted,
                                            ),
                                          ),
                                        ),
                                        if (_selectedTabIndex == e.$1)
                                          Icon(
                                            Icons.chevron_right,
                                            size: 16,
                                            color: AppColors.primary,
                                          ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(
                        Icons.settings_outlined,
                        color: AppColors.textMuted,
                      ),
                      title: compact
                          ? null
                          : const Text(
                              'Configuración',
                              style: TextStyle(fontSize: 12),
                            ),
                      onTap: () {
                        if (enMenu) Navigator.of(context).pop();
                        _mostrarDialogoConfiguracion();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _mostrarDialogoConfiguracion() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Perfil y configuración'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _currentUser.fullName,
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(_currentUser.email),
              const SizedBox(height: 24),
              const Text('Apariencia'),
              const SizedBox(height: 8),
              const SelectorTema(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar({bool movil = false}) {
    final titles = _titulosPestana;
    return Container(
      height: movil ? 60 : 88,
      padding: EdgeInsets.symmetric(horizontal: movil ? 4 : 26),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (movil)
            IconButton(
              tooltip: 'Menú',
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
              icon: const Icon(Icons.menu_rounded),
            ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titles['title']!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: movil ? 18 : 21,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.45,
                  ),
                ),
                if (!movil) ...[
                  const SizedBox(height: 5),
                  Text(
                    titles['subtitle']!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: movil ? 4 : 20),
          const NotificationBell(),
          // Solo monitoreo y despachos dependen de estos datos; los demás
          // módulos tienen su propio botón o deslizan para actualizar.
          if (_selectedTabIndex == 0 || _selectedTabIndex == 1)
            IconButton(
              tooltip: 'Actualizar rutas y ubicaciones',
              onPressed: _inicializarDatos,
              icon: const Icon(Icons.refresh_rounded),
            ),
          if (!movil) ...[
            const SizedBox(width: 12),
            Container(height: 36, width: 1, color: AppColors.border),
            const SizedBox(width: 16),
          ],
          PopupMenuButton<String>(
            tooltip: 'Menú de usuario',
            onSelected: (value) {
              if (value == 'configuracion') _mostrarDialogoConfiguracion();
              if (value == 'logout') _cerrarSesion();
              if (value == 'clave') {
                cambiarMiClave(context, alTerminar: _cerrarSesion);
              }
              if (value == 'auditoria') _abrirAuditoriaHistorico();
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text(_currentUser.email)),
              const PopupMenuItem(
                value: 'configuracion',
                child: Text('Perfil y configuración'),
              ),
              const PopupMenuItem(
                value: 'clave',
                child: Text('Cambiar contraseña'),
              ),
              const PopupMenuItem(
                value: 'auditoria',
                child: Text('Auditoría histórica'),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Text('Cerrar sesión'),
              ),
            ],
            child: Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.primary.withValues(alpha: .12),
                  child: Text(
                    _currentUser.fullName.isEmpty
                        ? 'A'
                        : _currentUser.fullName[0].toUpperCase(),
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (MediaQuery.sizeOf(context).width > 960)
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _currentUser.fullName,
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Administrador',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                Icon(Icons.expand_more, color: AppColors.textDim, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // VISTA ACTIVA
  Widget _buildContenidoPestanaActiva() {
    switch (_selectedTabIndex) {
      case 13:
        return ConTemaAlumVid(child: FlotaModulo(permisos: _permisos));
      case 10:
        return ConTemaAlumVid(child: AjustesModulo(permisos: _permisos));
      case 11:
        return const ConTemaAlumVid(child: NotificacionesModulo());
      case 9:
        return ConTemaAlumVid(child: ProveedoresModulo(permisos: _permisos));
      case 8:
        return ConTemaAlumVid(child: DashboardsModulo(user: _currentUser));
      case 0:
        return _buildVistaMonitoreoGps();
      case 1:
        return KanbanView(
          rutas: _rutasDelPeriodo,
          onRefresh: _inicializarDatos,
          onVerEnMapa: (r) {
            setState(() {
              _selectedTabIndex = 0;
              _seleccionarRuta(r);
            });
          },
        );
      case 2:
        return ConTemaAlumVid(child: RutasModulo(permisos: _permisos));
      case 3:
        return ConTemaAlumVid(child: PedidosModulo(permisos: _permisos));
      case 5:
        return ConTemaAlumVid(child: BodegaModulo(permisos: _permisos));
      case 6:
        return ConTemaAlumVid(
          child: InventarioModulo(permisos: _permisos, conRetazos: true),
        );
      case 7:
        return ConTemaAlumVid(child: UsuariosModulo(permisos: _permisos));
      default:
        return const SizedBox();
    }
  }

  // PESTAÑA 0: MONITOREO EN VIVO (SPLIT MAPA + PANEL DE RUTAS)
  Widget _buildVistaMonitoreoGps() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        return isDesktop ? _buildDesktopMonitoreo() : _buildMobileMonitoreo();
      },
    );
  }

  Widget _buildDesktopMonitoreo() {
    return Row(
      children: [
        // Mapa Google Maps Platform (65%)
        Expanded(
          flex: 65,
          child: LiveMapWidget(
            key: _mapWidgetKey,
            rutas: _rutas,
            rutaSeleccionada: _rutaSeleccionada,
            telemetriaChoferes: _telemetriaChoferes,
            puntosPolilineaRuta: _puntosPolilinea,
            onParadaTap: (parada) {
              if (parada.isEntregado) {
                _abrirEpodDialog(parada);
              }
            },
            onRutaFocus: (r) => _seleccionarRuta(r),
          ),
        ),

        VerticalDivider(width: 1, color: AppTheme.border),

        // Panel Lateral de Rutas y Paradas (35%)
        Expanded(
          flex: 35,
          child: Container(
            color: AppTheme.surface,
            child: _buildPanelControl(),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileMonitoreo() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _mobileMapSubIndex = 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _mobileMapSubIndex == 0
                        ? AppTheme.primary
                        : AppTheme.surface,
                  ),
                  child: Text(
                    'Mapa',
                    style: TextStyle(
                      color: _mobileMapSubIndex == 0
                          ? Theme.of(context).colorScheme.onPrimary
                          : AppTheme.textMain,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _mobileMapSubIndex = 1),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _mobileMapSubIndex == 1
                        ? AppTheme.primary
                        : AppTheme.surface,
                  ),
                  child: Text(
                    'Rutas y paradas',
                    style: TextStyle(
                      color: _mobileMapSubIndex == 1
                          ? Theme.of(context).colorScheme.onPrimary
                          : AppTheme.textMain,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Expanded(
          child: _mobileMapSubIndex == 0
              ? LiveMapWidget(
                  key: _mapWidgetKey,
                  rutas: _rutas,
                  rutaSeleccionada: _rutaSeleccionada,
                  telemetriaChoferes: _telemetriaChoferes,
                  puntosPolilineaRuta: _puntosPolilinea,
                  onParadaTap: (parada) {
                    if (parada.isEntregado) {
                      _abrirEpodDialog(parada);
                    }
                  },
                  onRutaFocus: (r) => _seleccionarRuta(r),
                )
              : Container(color: AppTheme.surface, child: _buildPanelControl()),
        ),
      ],
    );
  }

  Widget _buildPanelControl() {
    if (_cargando) {
      return Center(
        child: CircularProgressIndicator(color: AppTheme.primaryLight),
      );
    }

    return Column(
      children: [
        // Barra Superior del Panel: Botón Nueva Ruta y Filtros
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.cardHigh,
            border: Border(bottom: BorderSide(color: AppTheme.border)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Rutas',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.textMain,
                    ),
                  ),
                  Tooltip(
                    message: _rutaSeleccionada != null
                        ? 'Agregar nueva parada a la ruta ${_rutaSeleccionada!.codigoRuta}'
                        : 'Seleccione primero una ruta de la lista para agregarle paradas',
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _rutaSeleccionada != null
                            ? AppTheme.primary
                            : AppTheme.surfaceCard,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.add_location_alt, size: 16),
                      label: const Text(
                        'Gestionar paradas',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: _rutaSeleccionada != null
                          ? () => _abrirAgregarParadaDialog(_rutaSeleccionada!)
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip(
                      'En Curso',
                      'EN_CURSO',
                      AppTheme.statusEnCurso,
                    ),
                    const SizedBox(width: 6),
                    _buildFilterChip(
                      'Pendientes',
                      'PENDIENTE',
                      AppTheme.statusPendiente,
                    ),
                    const SizedBox(width: 6),
                    _buildFilterChip(
                      'Completadas',
                      'COMPLETADA',
                      AppTheme.statusCompletada,
                    ),
                    const SizedBox(width: 6),
                    _buildFilterChip('Todas', 'TODAS', AppTheme.accent),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Cuerpo: Lista de Rutas O Detalle de Paradas si hay una seleccionada
        Expanded(
          child: _rutaSeleccionada != null
              ? _buildVistaDetalleRutaSeleccionada()
              : _buildListaRutas(),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String value, Color color) {
    final bool activo = _filtroEstado == value;
    final int count = value == 'TODAS'
        ? _rutasDelDia.length
        : _rutasDelDia.where((r) => r.estado == value).length;

    return InkWell(
      onTap: () {
        setState(() {
          _filtroEstado = value;
          _rutaSeleccionada = null;
        });
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: activo ? color.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: activo ? color : AppTheme.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: activo ? color : AppTheme.textMuted,
                fontSize: 11,
                fontWeight: activo ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: activo ? color : AppTheme.border,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  color: AppTheme.textMain,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListaRutas() {
    final rutas = _rutasFiltradas;
    if (rutas.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 40, color: AppTheme.textDim),
            const SizedBox(height: 8),
            Text(
              _filtroEstado == 'TODAS'
                  ? 'No hay rutas en este período'
                  : 'No hay rutas ${switch (_filtroEstado) {
                      'EN_CURSO' => 'en curso',
                      'PENDIENTE' => 'pendientes',
                      'COMPLETADA' => 'completadas',
                      _ => 'con este estado',
                    }}',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: rutas.length,
      itemBuilder: (context, index) {
        final r = rutas[index];
        return RutaCard(
          ruta: r,
          isSelected: _rutaSeleccionada?.id == r.id,
          onSelect: () => _seleccionarRuta(r),
          onAgregarParada: () => _abrirAgregarParadaDialog(r),
          onReasignarChofer: () => _reasignarChoferDialog(r),
          onIniciar: () => _iniciarRuta(r),
          onCancelar: () => _cancelarRuta(r),
        );
      },
    );
  }

  Widget _buildVistaDetalleRutaSeleccionada() {
    final ruta = _rutaSeleccionada!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            icon: Icon(
              Icons.arrow_back,
              size: 16,
              color: AppTheme.primaryLight,
            ),
            label: Text(
              'Volver a todas las rutas',
              style: TextStyle(color: AppTheme.primaryLight, fontSize: 12),
            ),
            onPressed: () {
              setState(() {
                _rutaSeleccionada = null;
                _puntosPolilinea = [];
              });
            },
          ),
          const SizedBox(height: 10),

          RutaCard(
            ruta: ruta,
            isSelected: true,
            onSelect: () {},
            onAgregarParada: () => _abrirAgregarParadaDialog(ruta),
            onReasignarChofer: () => _reasignarChoferDialog(ruta),
            onIniciar: () => _iniciarRuta(ruta),
            onCancelar: () => _cancelarRuta(ruta),
          ),

          const SizedBox(height: 12),

          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Paradas (${ruta.paradas.length})',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppTheme.textMain,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ruta.paradas.length > 1 &&
                      (ruta.isPendiente || ruta.isEnCurso)) ...[
                    TextButton.icon(
                      icon: Icon(
                        Icons.auto_mode,
                        size: 14,
                        color: AppTheme.primaryLight,
                      ),
                      label: Text(
                        'Reoptimizar orden',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.primaryLight,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () => _reoptimizarRutaDesdeDashboard(ruta),
                    ),
                    const SizedBox(width: 4),
                  ],
                  TextButton.icon(
                    icon: Icon(
                      Icons.add_location_alt,
                      size: 14,
                      color: AppTheme.primaryLight,
                    ),
                    label: Text(
                      'Gestionar paradas',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.primaryLight,
                      ),
                    ),
                    onPressed: () => _abrirAgregarParadaDialog(ruta),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          ParadasListWidget(
            ruta: ruta,
            onParadaClick: (parada) {
              if (parada.pedido != null) {
                _mapWidgetKey.currentState?.enfocarCoordenada(
                  LatLng(
                    parada.pedido!.latitudDestino,
                    parada.pedido!.longitudDestino,
                  ),
                  16.0,
                );
              }
            },
            onVerEpod: (parada) => _abrirEpodDialog(parada),
            onEliminarParada: (parada) => _eliminarParada(parada),
          ),
        ],
      ),
    );
  }
}
