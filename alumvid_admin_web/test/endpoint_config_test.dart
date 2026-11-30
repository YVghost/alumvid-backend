import 'package:flutter_test/flutter_test.dart';
import 'package:alumvid_admin_web/shared/endpoint_config.dart';
import 'package:alumvid_admin_web/shared/token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('HTTPS uses WSS on the public origin, never port 8083', () {
    expect(
      EndpointConfig.websocket('https://api.mateovghost.com').toString(),
      'wss://api.mateovghost.com/ws-logistica',
    );
    expect(
      EndpointConfig.websocket('http://10.0.2.2:8080', sockJs: true).toString(),
      'ws://10.0.2.2:8080/ws-logistica/websocket',
    );
  });
  test('Production rejects HTTP and ambiguous API URLs', () {
    expect(
      () => EndpointConfig.origin('http://api.example', requireTls: true),
      throwsFormatException,
    );
    expect(
      () => EndpointConfig.origin('https://user:pass@api.example'),
      throwsFormatException,
    );
    expect(
      EndpointConfig.origin('https://api.example/api/v1/'),
      'https://api.example',
    );
  });
  test('Native token migration removes plaintext preferences', () async {
    SharedPreferences.setMockInitialValues({
      'migration_token': 'fake-test-token',
    });
    expect(await TokenStorage.read('migration_token'), 'fake-test-token');
    expect(
      (await SharedPreferences.getInstance()).getString('migration_token'),
      isNull,
    );
    expect(await TokenStorage.read('migration_token'), 'fake-test-token');
    await TokenStorage.delete('migration_token');
    expect(await TokenStorage.read('migration_token'), isNull);
  });
}
