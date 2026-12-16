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

/// Clic en una notificación del navegador: el service worker avisa a la pestaña
/// abierta (postMessage) o abre una nueva con `?aviso=/seccion/id&avisoId=...`.
void escucharAvisosWeb(void Function(Map<String, String> datos) alAbrir) {
  web.window.navigator.serviceWorker.addEventListener(
    'message',
    ((web.MessageEvent e) {
      final d = e.data.dartify();
      if (d is Map && d['type'] == 'alumvid-aviso' && d['data'] is Map) {
        alAbrir({
          for (final entry in (d['data'] as Map).entries)
            '${entry.key}': '${entry.value ?? ''}',
        });
      }
    }).toJS,
  );
  final q = Uri.base.queryParameters;
  final link = q['aviso'];
  if (link == null || link.isEmpty) return;
  alAbrir({'link': link, 'notificationId': ?q['avisoId']});
  // Quitar el parámetro para que recargar la página no vuelva a abrir el aviso.
  final limpio =
      Uri.base.path + (Uri.base.hasFragment ? '#${Uri.base.fragment}' : '');
  web.window.history.replaceState(null, '', limpio);
}
