import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'notificaciones_locales.dart';

/// Native Android configuration is supplied locally through google-services.json.
/// Missing configuration must not prevent login or the internal inbox.
class FirebaseService {
  static bool get disponible => Firebase.apps.isNotEmpty;

  static Future<void> inicializar() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (!disponible) await Firebase.initializeApp();
      // Avisos con la app cerrada: órdenes de quitar y avisos con botones de acción.
      FirebaseMessaging.onBackgroundMessage(fcmEnSegundoPlano);
      await NotificacionesLocales.inicializar();
    } on FirebaseException {
      debugPrint(
        'Firebase no disponible; las notificaciones push quedan desactivadas.',
      );
    } catch (_) {
      debugPrint(
        'No se pudo inicializar Firebase; la aplicacion seguira disponible.',
      );
    }
  }
}
