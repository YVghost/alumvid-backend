import '../services/gps_observation.dart';
import 'package:alumvid_admin_web/shared/tema.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

import '../services/api_service.dart';
import '../services/location_service.dart';
import '../utils/app_toast.dart';
import 'epod_screen.dart';

/// Pantalla de navegacion vial en tiempo real por las calles de la ciudad.
/// Muestra la ruta OSRM planificada por separado de las lecturas GPS reales.
/// Nunca utiliza la geometria planificada como posicion del vehiculo.
class NavegacionDestinoScreen extends StatefulWidget {
  final Map<String, dynamic> despacho;
  final Map<String, dynamic> ruta;
  final Map<String, dynamic> choferData;

  const NavegacionDestinoScreen({
    super.key,
    required this.despacho,
    required this.ruta,
    required this.choferData,
  });

  @override
  State<NavegacionDestinoScreen> createState() =>
      _NavegacionDestinoScreenState();
}

class _NavegacionDestinoScreenState extends State<NavegacionDestinoScreen> {
  late Map<String, dynamic> _despachoActual;
  final MapController _mapController = MapController();

  LatLng? _posicionChofer;
  List<LatLng> _puntosTramoActivo = [];
  List<LatLng> _puntosTramoSiguiente = [];
  Map<String, dynamic>? _proximaParada;
  double _distanciaRestanteKm = 0.0;
  int _duracionEstimadaMin = 0;
  double _rumboActual = 0.0;
  bool _cargandoRuta = true;
  Position? _observacion;
  DateTime? _ultimoEnvio;
  bool _enviando = false;
  bool _iniciando = false;
  String? _gpsError;

  StreamSubscription<Position>? _positionStreamSub;
  Timer? _telemetriaTimer;

  List<Map<String, dynamic>> _obtenerParadasPendientes() {
    final List<dynamic> paradasRaw =
        widget.ruta['paradas'] as List<dynamic>? ?? [];
    final List<Map<String, dynamic>> paradas = paradasRaw
        .map((p) => p as Map<String, dynamic>)
        .where(
          (p) =>
              p['estado'] != 'ENTREGADO' &&
              p['estado'] != 'CANCELADA' &&
              p['pedido'] != null,
        )
        .toList();

    paradas.sort(
      (a, b) => ((a['ordenParada'] as num?)?.toInt() ?? 0).compareTo(
        (b['ordenParada'] as num?)?.toInt() ?? 0,
      ),
    );
    return paradas;
  }

  @override
  void initState() {
    super.initState();
    _despachoActual = widget.despacho;
    _iniciarNavegacionGps();
  }

  @override
  void dispose() {
    _positionStreamSub?.cancel();
    _telemetriaTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  double _calcularDistanciaKm(LatLng p1, LatLng p2) {
    const r = 6371.0;
    final dLat = (p2.latitude - p1.latitude) * (pi / 180.0);
    final dLon = (p2.longitude - p1.longitude) * (pi / 180.0);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(p1.latitude * (pi / 180.0)) *
            cos(p2.latitude * (pi / 180.0)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  void _aceptarObservacion(Position pos) {
    if (!mounted) return;
    final error = GpsObservation.error(pos, DateTime.now());
    if (error != null) {
      setState(() => _gpsError = error);
      return;
    }
    final punto = LatLng(pos.latitude, pos.longitude);
    setState(() {
      _observacion = pos;
      _posicionChofer = punto;
      _gpsError = null;
      _rumboActual = pos.heading.isFinite && pos.heading >= 0 ? pos.heading : 0;
      final pedido = _despachoActual['pedido'] as Map<String, dynamic>? ?? {};
      final lat = pedido['latitudDestino'] as num?;
      final lon = pedido['longitudDestino'] as num?;
      if (lat != null && lon != null) {
        _distanciaRestanteKm = _calcularDistanciaKm(
          punto,
          LatLng(lat.toDouble(), lon.toDouble()),
        );
      }
    });
    _mapController.move(punto, _mapController.camera.zoom);
  }

  Future<void> _iniciarNavegacionGps() async {
    if (_iniciando || !mounted) return;
    _iniciando = true;
    _telemetriaTimer?.cancel();
    await _positionStreamSub?.cancel();
    try {
      final ruta = await ApiService.obtenerRutaPorId('${widget.ruta['id']}');
      if (ruta['estado'] != 'EN_CURSO') {
        throw StateError(
          'El seguimiento solo esta disponible durante una ruta activa.',
        );
      }
      final pedido = _despachoActual['pedido'] as Map<String, dynamic>? ?? {};
      if (pedido['latitudDestino'] == null ||
          pedido['longitudDestino'] == null) {
        throw StateError('El pedido no tiene coordenadas de entrega.');
      }
      final pos = await LocationService.determinarPosicionActual();
      final error = GpsObservation.error(pos, DateTime.now());
      if (error != null) throw StateError(error);
      if (!mounted) return;
      _aceptarObservacion(pos);
      await _trazarRutaVial(LatLng(pos.latitude, pos.longitude));
      if (!mounted) return;
      _positionStreamSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 5,
            ),
          ).listen(
            _aceptarObservacion,
            onError: (_) {
              if (mounted) {
                setState(
                  () =>
                      _gpsError = 'Sin senal GPS. No se inventaran posiciones.',
                );
              }
            },
          );
      _telemetriaTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted) _transmitirTelemetriaAlServidor();
      });
      await _transmitirTelemetriaAlServidor();
    } catch (_) {
      if (mounted) {
        setState(() {
          _gpsError =
              'No se pudo iniciar GPS en una ruta activa. Revisa permisos, senal y conexion y reintenta.';
          _cargandoRuta = false;
        });
      }
    } finally {
      _iniciando = false;
    }
  }

  Future<void> _trazarRutaVial(LatLng origen) async {
    final Map<String, dynamic> pedidoActivo =
        widget.despacho['pedido'] as Map<String, dynamic>? ?? {};
    final destLatActivo = (pedidoActivo['latitudDestino'] as num).toDouble();
    final destLngActivo = (pedidoActivo['longitudDestino'] as num).toDouble();

    final paradas = _obtenerParadasPendientes();

    // 1. Tramo activo: Chofer -> Parada Activa (Santiago)
    List<LatLng> listaActivo = [];
    double distActivoKm = 0;
    int durActivoMin = 0;
    try {
      final res = await ApiService.obtenerRutaVialOsrm(
        origen.latitude,
        origen.longitude,
        destLatActivo,
        destLngActivo,
      );
      final List<dynamic> coords = res['coordinates'] as List<dynamic>? ?? [];
      listaActivo = coords
          .map(
            (c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
          )
          .toList();
      distActivoKm = (res['distanciaKm'] as num?)?.toDouble() ?? 0;
      durActivoMin = (res['duracionMin'] as num?)?.toInt() ?? 0;
    } catch (_) {}

    // 2. Tramo hacia la próxima parada de la ruta (Santiago -> Pepito)
    List<LatLng> listaSiguiente = [];
    Map<String, dynamic>? proxima;
    for (final p in paradas) {
      if (p['id'] != widget.despacho['id'] && p['pedido'] != null) {
        proxima = p;
        break;
      }
    }

    if (proxima != null) {
      final pedSig = proxima['pedido'] as Map<String, dynamic>;
      final latSig = (pedSig['latitudDestino'] as num).toDouble();
      final lonSig = (pedSig['longitudDestino'] as num).toDouble();
      try {
        final resSig = await ApiService.obtenerRutaVialOsrm(
          destLatActivo,
          destLngActivo,
          latSig,
          lonSig,
        );
        final List<dynamic> coordsSig =
            resSig['coordinates'] as List<dynamic>? ?? [];
        listaSiguiente = coordsSig
            .map(
              (c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
            )
            .toList();
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _puntosTramoActivo = listaActivo;
      _puntosTramoSiguiente = listaSiguiente;
      _distanciaRestanteKm = distActivoKm;
      _duracionEstimadaMin = durActivoMin;
      _proximaParada = proxima;
      _cargandoRuta = false;
    });
  }

  Future<void> _transmitirTelemetriaAlServidor() async {
    final pos = _observacion;
    if (pos == null || _enviando || _ultimoEnvio == pos.timestamp) return;
    final error = GpsObservation.error(pos, DateTime.now());
    if (error != null) {
      if (mounted) setState(() => _gpsError = error);
      return;
    }
    _enviando = true;
    try {
      String choferId =
          widget.choferData['id']?.toString() ??
          (widget.choferData['user'] != null
              ? widget.choferData['user']['id']?.toString()
              : '') ??
          '';
      if (choferId.isEmpty) {
        choferId = await ApiService.getDriverId() ?? '';
      }
      String choferNombre =
          widget.choferData['nombre']?.toString() ??
          widget.choferData['fullName']?.toString() ??
          (widget.choferData['user'] != null
              ? widget.choferData['user']['fullName']?.toString()
              : '') ??
          '';
      if (choferNombre.isEmpty) {
        choferNombre = await ApiService.getDriverName() ?? 'Chofer';
      }
      final despachoId = _despachoActual['id']?.toString() ?? '';

      await ApiService.enviarTelemetriaHttp(
        choferId: choferId,
        despachoId: despachoId,
        lat: pos.latitude,
        lon: pos.longitude,
        velocidad: GpsObservation.speedKmh(pos),
        rumbo: _rumboActual,
        choferNombre: choferNombre,
        capturedAt: pos.timestamp,
      );
      _ultimoEnvio = pos.timestamp;
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _gpsError = 'Sin conexion: esta posicion no pudo sincronizarse.',
        );
      }
    } finally {
      _enviando = false;
    }
  }

  void _abrirPantallaEpod() async {
    final resultado = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EpodScreen(despacho: _despachoActual)),
    );

    if (resultado == true && mounted) {
      _mostrarToastDiscreto(
        'Entrega documentada registrada con éxito en el sistema.',
      );
      Navigator.pop(context, true);
    }
  }

  void _mostrarToastDiscreto(String mensaje, {bool isError = false}) {
    if (!mounted) return;
    if (isError) {
      AppToast.error(context, mensaje);
    } else {
      AppToast.success(context, mensaje);
    }
  }

  Future<void> _reportarParadaFallida() async {
    final motivos = [
      'Cliente ausente / no se encontraba en el lugar',
      'Dirección o teléfono de contacto erróneo',
      'Local o negocio cerrado',
      'Cliente rechazó la entrega del material',
      'Vía o acceso bloqueado para el camión',
      'Otro motivo...',
    ];

    String motivoSeleccionado = motivos.first;
    final detalleCtrl = TextEditingController();

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final esOtro = motivoSeleccionado == 'Otro motivo...';
          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: AppColors.card),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.report_problem_rounded,
                  color: Color(0xFFEF4444),
                  size: 22,
                ),
                SizedBox(width: 8),
                Text(
                  'Reportar Parada Fallida',
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Seleccione la causa por la cual no se pudo concretar la entrega:',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ...motivos.map(
                    (m) => RadioListTile<String>(
                      value: m,
                      // ignore: deprecated_member_use
                      groupValue: motivoSeleccionado,
                      activeColor: const Color(0xFFEF4444),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        m,
                        style: TextStyle(color: AppColors.text, fontSize: 12),
                      ),
                      // ignore: deprecated_member_use
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => motivoSeleccionado = val);
                        }
                      },
                    ),
                  ),
                  if (esOtro) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: detalleCtrl,
                      style: TextStyle(color: AppColors.text, fontSize: 12),
                      decoration: const InputDecoration(
                        hintText: 'Especifique el motivo...',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  'Cancelar',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text(
                  'Confirmar Fallida',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (confirmado == true) {
      final motivoFinal =
          motivoSeleccionado == 'Otro motivo...' &&
              detalleCtrl.text.trim().isNotEmpty
          ? detalleCtrl.text.trim()
          : motivoSeleccionado;

      try {
        await ApiService.cancelarRuta(
          widget.despacho['id'].toString(),
          motivoFinal,
        );
        if (!mounted) return;
        Navigator.pop(context, true); // Retornar a la lista de paradas
      } catch (e) {
        if (!mounted) return;
        _mostrarToastDiscreto(
          'Error al reportar parada fallida: $e',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context); // Rebuild semantic colors when the appearance changes.

    final Map<String, dynamic> pedido =
        _despachoActual['pedido'] as Map<String, dynamic>? ?? {};
    if (pedido['latitudDestino'] == null || pedido['longitudDestino'] == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Destino sin coordenadas')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Este pedido no tiene una ubicacion de entrega valida. Solicita su revision antes de navegar.',
            ),
          ),
        ),
      );
    }
    final String cliente = pedido['cliente'] ?? 'Cliente';
    final String direccion = pedido['direccionTexto'] ?? 'Quito';
    final double destLat = (pedido['latitudDestino'] as num).toDouble();
    final double destLng = (pedido['longitudDestino'] as num).toDouble();
    final LatLng destPoint = LatLng(destLat, destLng);

    final String codigoRuta = widget.ruta['codigoRuta'] ?? 'Ruta';
    final num? ordenParada = _despachoActual['ordenParada'] as num?;

    final paradasPendientes = _obtenerParadasPendientes();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$codigoRuta • Parada #${ordenParada ?? 1}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            Text(
              'Navegacion Urbana y Telemetria en Vivo',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reintentar GPS',
            onPressed: _iniciarNavegacionGps,
            icon: const Icon(Icons.gps_fixed),
          ),
          IconButton(
            icon: Icon(Icons.my_location, color: AppColors.primaryLight),
            onPressed: () {
              if (_posicionChofer != null) {
                _mapController.move(_posicionChofer!, 15.0);
              }
            },
            tooltip: 'Recentrar vehiculo',
          ),
        ],
      ),
      body: Column(
        children: [
          if (_gpsError != null)
            MaterialBanner(
              content: Text(_gpsError!),
              actions: [
                TextButton(
                  onPressed: _iniciarNavegacionGps,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          Expanded(
            child: Stack(
              children: [
                // 1. MAPA DE NAVEGACION VIAL (GOOGLE MAPS PLATFORM TILES)
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _posicionChofer ?? destPoint,
                    initialZoom: 15.0,
                    minZoom: 10.0,
                    maxZoom: 20.0,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                      userAgentPackageName: 'com.alumvid.mobile',
                      subdomains: const ['mt0', 'mt1', 'mt2', 'mt3'],
                      maxZoom: 20,
                    ),

                    // Polyline vial por las calles de Quito (OSRM)
                    PolylineLayer(
                      polylines: [
                        // 1. Tramo hacia la próxima parada de la ruta (segmento subsiguiente visible)
                        if (_puntosTramoSiguiente.isNotEmpty)
                          Polyline(
                            points: _puntosTramoSiguiente,
                            strokeWidth: 4.8,
                            color: AppColors.primaryLight,
                          ),

                        // 2. Tramo hacia la parada activa (desde el chofer)
                        if (_puntosTramoActivo.isNotEmpty)
                          Polyline(
                            points: _puntosTramoActivo,
                            strokeWidth: 5.5,
                            color: AppColors.primary,
                          ),
                      ],
                    ),

                    // Marcadores de Paradas y Chofer
                    MarkerLayer(
                      markers: [
                        // Marcadores de todas las paradas pendientes de la hoja de ruta
                        ...paradasPendientes.map((parada) {
                          final ped =
                              parada['pedido'] as Map<String, dynamic>? ?? {};
                          final lat =
                              (ped['latitudDestino'] as num?)?.toDouble() ??
                              0.0;
                          final lon =
                              (ped['longitudDestino'] as num?)?.toDouble() ??
                              0.0;
                          final orden = parada['ordenParada'] ?? 1;
                          final clienteNom = ped['cliente'] ?? 'Destino';
                          final esActiva =
                              parada['id'] == _despachoActual['id'];

                          return Marker(
                            point: LatLng(lat, lon),
                            width: 65,
                            height: 52,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: esActiva
                                        ? const Color(0xFFE11D48)
                                        : const Color(0xFF0284C7),
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black45,
                                        blurRadius: 4,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    '#$orden $clienteNom',
                                    style: TextStyle(
                                      color: AppColors.text,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Icon(
                                  Icons.location_on,
                                  color: esActiva
                                      ? const Color(0xFFE11D48)
                                      : const Color(0xFF0284C7),
                                  size: 26,
                                ),
                              ],
                            ),
                          );
                        }),

                        // Marcador del Chofer en transito (icono de vehiculo con rumbo de navegacion)
                        if (_posicionChofer != null)
                          Marker(
                            point: _posicionChofer!,
                            width: 50,
                            height: 50,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.text,
                                  width: 2.5,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x66000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Transform.rotate(
                                angle: _rumboActual * (pi / 180.0),
                                child: Icon(
                                  Icons.navigation,
                                  color: AppColors.text,
                                  size: 26,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),

                // 2. TARJETA FLOTANTE SUPERIOR ESTILO UBER (METRICAS VIALES Y DATOS DE PARADA)
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.card),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black54,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.local_shipping,
                                color: Color(0xFF60A5FA),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cliente,
                                    style: TextStyle(
                                      color: AppColors.text,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    direccion,
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Divider(color: AppColors.card, height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.route,
                                  color: Color(0xFF34D399),
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _cargandoRuta
                                      ? 'Calculando red vial...'
                                      : _distanciaRestanteKm <= 0.05
                                      ? '¡Has llegado al destino!'
                                      : '${_distanciaRestanteKm.toStringAsFixed(1)} km restantes',
                                  style: const TextStyle(
                                    color: Color(0xFF34D399),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            if (_duracionEstimadaMin > 0)
                              Text(
                                '~$_duracionEstimadaMin min aprox.',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                ),
                              ),
                          ],
                        ),
                        if (_proximaParada != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.near_me,
                                color: AppColors.primaryLight,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Próxima parada: #${_proximaParada!['ordenParada']} ${(_proximaParada!['pedido'] as Map)['cliente'] ?? ''}',
                                  style: TextStyle(
                                    color: AppColors.primaryLight,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 3. BARRA INFERIOR DE ACCIONES (FINALIZAR CON e-PoD O REGRESAR)
                Positioned(
                  bottom: 20,
                  left: 16,
                  right: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Indicador de telemetria satelital activa
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.primaryLight.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sensors,
                              color: AppColors.primaryLight,
                              size: 15,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Transmision satelital activa hacia el Centro de Control',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Boton principal: Registrar Entrega con e-PoD
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            elevation: 4,
                          ),
                          icon: const Icon(
                            Icons.assignment_turned_in,
                            size: 20,
                          ),
                          label: const Text(
                            'Completar Entrega Documentada (e-PoD)',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          onPressed: _abrirPantallaEpod,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Botón secundario: Reportar Parada Fallida
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444),
                            side: const BorderSide(color: Color(0xFFEF4444)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.cancel_outlined,
                            size: 16,
                            color: Color(0xFFEF4444),
                          ),
                          label: const Text(
                            'Reportar Parada Fallida',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: _reportarParadaFallida,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
