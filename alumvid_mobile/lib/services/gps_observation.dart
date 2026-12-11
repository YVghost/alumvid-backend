import 'package:geolocator/geolocator.dart';

/// Validate sensor observations; a planned route can never produce one.
class GpsObservation {
  static String? error(Position p, DateTime now) {
    if (p.isMocked) return 'GPS simulado: no se envia telemetria.';
    if (!p.latitude.isFinite ||
        !p.longitude.isFinite ||
        p.latitude.abs() > 90 ||
        p.longitude.abs() > 180) {
      return 'El GPS no proporciono coordenadas validas.';
    }
    final age = now.toUtc().difference(p.timestamp.toUtc());
    if (age > const Duration(seconds: 30) ||
        age < const Duration(seconds: -5)) {
      return 'Ubicacion desactualizada. Esperando una lectura GPS reciente.';
    }
    if (!p.accuracy.isFinite || p.accuracy <= 0 || p.accuracy > 100) {
      return 'Baja precision GPS. Busca un lugar con mejor senal.';
    }
    return null;
  }

  static double speedKmh(Position p) =>
      p.speed.isFinite && p.speed >= 0 ? p.speed * 3.6 : 0;
}
