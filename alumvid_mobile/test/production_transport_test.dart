import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:alumvid_admin_web/shared/endpoint_config.dart';
import 'package:alumvid_admin_web/shared/gateway_client.dart';

void main() {
  test('Production rejects missing config, HTTP, IPs and private names', () {
    expect(() => EndpointConfig.productionOrigin(''), throwsStateError);
    for (final host in [
      'http://api.example.com',
      'https://127.0.0.1',
      'https://10.0.2.2',
      'https://usuarios-service',
      'https://backend.local',
    ]) {
      expect(
        () => EndpointConfig.productionOrigin(host),
        throwsFormatException,
      );
    }
    expect(
      EndpointConfig.productionOrigin('https://api.mateovghost.com/api/v1/'),
      'https://api.mateovghost.com',
    );
  });
  test(
    'JWT only reaches gateway; 403 preserves session; 401 clears it',
    () async {
      var clears = 0;
      final client = GatewayClient(
        origin: () => 'https://api.example.com',
        token: () async => 'test-jwt',
        unauthorized: () async {
          clears++;
        },
        inner: MockClient((req) async {
          expect(
            req.headers['Authorization'],
            req.url.host == 'api.example.com' &&
                    !req.url.path.endsWith('/auth/login')
                ? 'Bearer test-jwt'
                : isNull,
          );
          return http.Response('', req.url.path == '/forbidden' ? 403 : 401);
        }),
      );
      await client.get(Uri.parse('https://api.example.com/forbidden'));
      expect(clears, 0);
      await client.get(Uri.parse('https://external.example.com/route'));
      await client.post(Uri.parse('https://api.example.com/api/v1/auth/login'));
      expect(clears, 0);
      await client.get(Uri.parse('https://api.example.com/private'));
      expect(clears, 1);
      client.close();
    },
  );
  test('Writes are never retried automatically', () async {
    var requests = 0;
    final client = GatewayClient(
      origin: () => 'https://api.example.com',
      token: () async => null,
      unauthorized: () async {},
      inner: MockClient((_) async {
        requests++;
        return http.Response('', 503);
      }),
    );
    expect(
      (await client.post(
        Uri.parse('https://api.example.com/orders'),
      )).statusCode,
      503,
    );
    expect(requests, 1);
    client.close();
  });
  test('Every expected error status has a user message', () {
    for (final status in [
      400,
      401,
      403,
      404,
      409,
      422,
      429,
      500,
      502,
      503,
      504,
    ]) {
      expect(httpMessage(status), isNotEmpty);
    }
  });
}
