import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:alumvid_mobile/services/gps_observation.dart';

void main() {
  final now = DateTime.utc(2026, 12, 9, 12);
  Position observation({
    DateTime? time,
    double accuracy = 5,
    double lat = -2.9,
    double lon = -79.0,
    bool mocked = false,
    double speed = 0,
  }) => Position(
    latitude: lat,
    longitude: lon,
    timestamp: time ?? now,
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: speed,
    speedAccuracy: 0,
    isMocked: mocked,
  );

  test('Real coordinates outside Quito are accepted without replacement', () {
    final p = observation();
    expect(GpsObservation.error(p, now), isNull);
    expect(p.latitude, -2.9);
    expect(p.longitude, -79.0);
  });
  test(
    'Stale, future, inaccurate, nonfinite and mock observations are rejected',
    () {
      for (final p in [
        observation(time: now.subtract(const Duration(seconds: 31))),
        observation(time: now.add(const Duration(seconds: 6))),
        observation(accuracy: 101),
        observation(accuracy: double.nan),
        observation(lat: double.nan),
        observation(lon: 181),
        observation(mocked: true),
      ]) {
        expect(GpsObservation.error(p, now), isNotNull);
      }
    },
  );
  test(
    'Stopped sensor stays stopped; missing speed never becomes 24.5 km/h',
    () {
      expect(GpsObservation.speedKmh(observation()), 0);
      expect(GpsObservation.speedKmh(observation(speed: -1)), 0);
      expect(GpsObservation.speedKmh(observation(speed: double.nan)), 0);
      expect(GpsObservation.speedKmh(observation(speed: 10)), 36);
    },
  );
}
