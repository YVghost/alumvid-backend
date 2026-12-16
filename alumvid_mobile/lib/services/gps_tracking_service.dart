import 'dart:io' show Platform;
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alumvid_admin_web/services/api_negocio.dart';
import 'package:alumvid_admin_web/services/api_service.dart' as shared;
import 'gps_observation.dart';

/// Process-wide route tracking, independent of the navigation screen lifecycle.
class GpsTrackingService {
  static final _observations = StreamController<Position>.broadcast();
  static Stream<Position> get positions => _observations.stream;
  static final status = ValueNotifier<String>('GPS de ruta detenido');
  static Timer? _timer;
  static StreamSubscription<Position>? _stream;
  static String? _user, _route, _dispatch;
  static bool _working = false;
  static DateTime? _last;
  static final List<Map<String, dynamic>> _queue = [];
  static Future<void> start(String user) async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (_user == user && _timer != null) return;
    await stop();
    _user = user;
    final prefs = await SharedPreferences.getInstance();
    try {
      _queue.addAll(
        (jsonDecode(prefs.getString('gps_queue_$user') ?? '[]') as List).map(
          (r) => Map<String, dynamic>.from(r),
        ),
      );
    } catch (_) {
      status.value = 'No se pudo recuperar la cola GPS local';
    }
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _tick());
    await _tick();
  }

  static Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _stream?.cancel();
    _stream = null;
    _route = null;
    _dispatch = null;
    _user = null;
    _queue.clear();
    status.value = 'GPS de ruta detenido';
  }

  static Future<void> _persist() async {
    if (_user != null) {
      await (await SharedPreferences.getInstance()).setString(
        'gps_queue_$_user',
        jsonEncode(_queue),
      );
    }
  }

  static Future<void> _tick() async {
    if (_working || _user == null) return;
    _working = true;
    try {
      if (await shared.ApiService.getToken() == null) {
        await stop();
        return;
      }
      final routes = await Api.get('/api/v1/logistica/rutas') as List;
      final active = routes
          .where(
            (r) =>
                r['choferId'] == '$_user' &&
                (r['estado'] == 'EN_CURSO' || r['returnPending'] == true),
          )
          .toList();
      if (active.isEmpty) {
        await _stream?.cancel();
        _stream = null;
        _route = null;
        _dispatch = null;
        status.value =
            'Sin ruta activa / ${_queue.length} observaciones pendientes';
      } else {
        final r = active.first;
        final stops = (r['paradas'] as List?) ?? [];
        if (stops.isNotEmpty) {
          _route = '${r['id']}';
          _dispatch = '${stops.first['id']}';
          await _ensureStream();
        }
      }
      await _flush();
      if (_route != null) {
        final current = active.first;
        final stops = (current['paradas'] as List?) ?? [];
        if (stops.isNotEmpty &&
            stops.every(
              (s) => s['estado'] == 'ENTREGADO' || s['estado'] == 'CANCELADA',
            )) {
          try {
            await Api.post('/api/v1/logistica/rutas/$_route/completar', {});
            status.value = 'Retorno confirmado en bodega';
            await _stream?.cancel();
            _stream = null;
            _route = null;
            _dispatch = null;
          } catch (_) {
            status.value =
                'Regresando: se requiere GPS reciente dentro de bodega';
          }
        }
      }
    } on ApiError catch (e) {
      if (e.status == 401 || e.status == 403) {
        await _stream?.cancel();
        _stream = null;
        _route = null;
        _dispatch = null;
        status.value = 'GPS detenido por cambio de sesión o permisos';
      } else {
        status.value =
            'Sin conexión / ${_queue.length} observaciones GPS pendientes';
      }
    } catch (_) {
      status.value =
          'Sin conexión / ${_queue.length} observaciones GPS pendientes';
    } finally {
      _working = false;
    }
  }

  static Future<void> _ensureStream() async {
    if (_stream != null) return;
    if (!await Geolocator.isLocationServiceEnabled()) {
      status.value = 'Activa el GPS para registrar la ruta';
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      status.value = 'GPS sin permiso: habilítalo en los ajustes del teléfono';
      return;
    }
    final LocationSettings settings =
        defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 10),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'AlumVid: ruta activa',
              notificationText:
                  'Registrando recorrido de trabajo, incluso con la pantalla apagada.',
              enableWakeLock: true,
            ),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
          );
    _stream = Geolocator.getPositionStream(locationSettings: settings).listen(
      _observe,
      onError: (_) {
        status.value = 'Sin señal GPS; no se inventan posiciones';
      },
    );
  }

  static Future<void> _observe(Position p) async {
    if (_dispatch == null || _user == null) return;
    final now = DateTime.now();
    if (GpsObservation.error(p, now) != null) return;
    _observations.add(p);
    if (_last != null && p.timestamp.difference(_last!).inSeconds < 5) return;
    if (_queue.length >= 50000) {
      status.value = 'Cola GPS llena: conecta el dispositivo para sincronizar';
      return;
    }
    _last = p.timestamp;
    _queue.add({
      'id': Api.nuevoId(),
      'dispatchId': _dispatch,
      'timestamp': p.timestamp.millisecondsSinceEpoch,
      'latitude': p.latitude,
      'longitude': p.longitude,
      'accuracyM': p.accuracy,
      'mocked': p.isMocked,
      'speedKmh': p.speed.isFinite ? (p.speed * 3.6).clamp(0, 250) : 0,
      'heading': p.heading.isFinite ? p.heading.clamp(0, 360) : 0,
    });
    await _persist();
    status.value = 'GPS activo / ${_queue.length} observaciones pendientes';
  }

  static Future<void> _flush() async {
    if (_queue.isEmpty || _user == null) return;
    final user = _user!;
    final batch = _queue.take(100).toList();
    final accepted = <String>{};
    try {
      final result = await Api.post('/api/v1/logistica/gps/batch', {
        'observations': batch,
      });
      accepted.addAll((result['accepted'] as List).map((x) => '$x'));
    } on ApiError catch (e) {
      if (e.status != 400 && e.status != 409) rethrow;
      // Preserve rejected samples for review; one invalid clock/closed route must not block other routes.
      final prefs = await SharedPreferences.getInstance();
      final quarantine =
          (jsonDecode(prefs.getString('gps_review_$user') ?? '[]') as List);
      for (final item in batch) {
        try {
          final result = await Api.post('/api/v1/logistica/gps/batch', {
            'observations': [item],
          });
          accepted.addAll((result['accepted'] as List).map((x) => '$x'));
        } on ApiError catch (single) {
          if (single.status != 400 && single.status != 409) rethrow;
          quarantine.add({'observation': item, 'reason': single.mensaje});
          accepted.add('${item['id']}');
          await prefs.setString('gps_review_$user', jsonEncode(quarantine));
          status.value =
              '${quarantine.length} observaciones GPS requieren revisión; se conservan en el dispositivo';
        }
      }
    }
    if (_user != user) return;
    _queue.removeWhere((r) => accepted.contains(r['id']));
    await _persist();
  }
}
