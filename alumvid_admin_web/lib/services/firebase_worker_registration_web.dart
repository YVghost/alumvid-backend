import 'package:web/web.dart' as web;
import 'dart:js_interop';

Future<void> configureFirebaseWorker() async {
  await web.window.navigator.serviceWorker
      .register(
        '/firebase-messaging-sw.js'.toJS,
        web.RegistrationOptions(scope: '/firebase-cloud-messaging-push-scope'),
      )
      .toDart;
}
