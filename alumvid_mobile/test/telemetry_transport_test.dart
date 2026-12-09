import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alumvid_mobile/services/api_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiService.initialize();
  });
  Future<void> send(DateTime time) => ApiService.enviarTelemetriaHttp(
    choferId: 'driver-test',
    despachoId: 'dispatch-test',
    lat: -2.9,
    lon: -79,
    velocidad: 0,
    rumbo: 0,
    choferNombre: 'QA',
    capturedAt: time,
  );
  test(
    'Telemetry keeps capture timestamp and a stopped vehicle speed',
    () async {
      final capture = DateTime.utc(2026, 12, 9, 10);
      await http.runWithClient(
        () async {
          await send(capture);
        },
        () => MockClient((req) async {
          final data = jsonDecode(req.body) as Map;
          expect(data['timestamp'], capture.millisecondsSinceEpoch);
          expect(data['latitud'], -2.9);
          expect(data['longitud'], -79);
          expect(data['velocidadKmh'], 0);
          return http.Response('{}', 200);
        }),
      );
    },
  );
  test(
    'An unsuccessful upload is reported instead of acknowledged locally',
    () async {
      var attempts = 0;
      await http.runWithClient(
        () async {
          await expectLater(send(DateTime.now()), throwsException);
          expect(attempts, 1);
        },
        () => MockClient((_) async {
          attempts++;
          return http.Response('', 503);
        }),
      );
    },
  );
}
