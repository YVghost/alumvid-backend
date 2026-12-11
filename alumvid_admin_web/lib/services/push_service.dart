import 'firebase_worker_registration_stub.dart'
    if (dart.library.js_interop) 'firebase_worker_registration_web.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_negocio.dart';
import 'api_service.dart';
import 'firebase_web_service.dart';

/// Push is opt-in and bound to a live AlumVid session. Internal inbox works without it.
class PushService {
  static StreamSubscription<String>? _refresh;
  static StreamSubscription<RemoteMessage>? _foreground;
  static final changes = ValueNotifier<int>(0);
  static bool _binding = false;
  static final openRequested = ValueNotifier<bool>(false);
  static StreamSubscription<RemoteMessage>? _opened;
  static Future<String> _installation() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('alumvid_push_installation');
    if (id == null) {
      id = Api.nuevoId();
      await prefs.setString('alumvid_push_installation', id);
    }
    return id;
  }

  static bool get available =>
      Firebase.apps.isNotEmpty &&
      (kIsWeb || defaultTargetPlatform == TargetPlatform.android);
  static Future<void> enable() async {
    if (!available) {
      throw StateError('Firebase no esta configurado en esta compilacion.');
    }
    if (kIsWeb && FirebaseWebService.vapidPublicKey.isEmpty) {
      throw StateError('Falta configurar la clave publica VAPID.');
    }
    final messaging = FirebaseMessaging.instance;
    if (!await messaging.isSupported()) {
      throw StateError(
        'Este navegador o dispositivo no admite notificaciones push.',
      );
    }
    final permission = await messaging.requestPermission();
    if (permission.authorizationStatus != AuthorizationStatus.authorized &&
        permission.authorizationStatus != AuthorizationStatus.provisional) {
      throw StateError(
        'Permiso de notificaciones no concedido. Puedes habilitarlo en ajustes.',
      );
    }
    await (await SharedPreferences.getInstance()).setBool(
      'alumvid_push_enabled',
      true,
    );
    await sync();
  }

  static Future<void> sync() async {
    if (!available || _binding || await ApiService.getToken() == null) return;
    if ((await SharedPreferences.getInstance()).getBool(
          'alumvid_push_enabled',
        ) !=
        true) {
      return;
    }
    _binding = true;
    try {
      final messaging = FirebaseMessaging.instance;
      if (kIsWeb) await configureFirebaseWorker();
      await messaging.setAutoInitEnabled(true);
      final settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }
      // FCM Admin sends registration tokens; FID migration needs a matching server API.
      // ignore: deprecated_member_use
      final token = await messaging.getToken(
        vapidKey: kIsWeb ? FirebaseWebService.vapidPublicKey : null,
      );
      if (token != null) await _bind(token);
      await _refresh?.cancel();
      // ignore: deprecated_member_use
      _refresh = messaging.onTokenRefresh.listen((token) {
        _bind(token).catchError((_) {});
      });
      _opened ??= FirebaseMessaging.onMessageOpenedApp.listen(
        (_) => openRequested.value = true,
      );
      if (await messaging.getInitialMessage() != null) {
        openRequested.value = true;
      }
      _foreground ??= FirebaseMessaging.onMessage.listen(
        (_) => changes.value++,
      );
    } finally {
      _binding = false;
    }
  }

  static Future<void> _bind(String token) async {
    if (await ApiService.getToken() == null) return;
    await Api.post('/api/notificaciones/devices', {
      'installationId': await _installation(),
      'token': token,
      'platform': kIsWeb ? 'WEB' : 'ANDROID',
    });
  }

  static Future<void> disable() async {
    await _refresh?.cancel();
    _refresh = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('alumvid_push_enabled', false);
    try {
      if (await ApiService.getToken() != null) {
        await Api.delete(
          '/api/notificaciones/devices/${await _installation()}',
        );
      }
    } catch (_) {}
    try {
      if (available) await FirebaseMessaging.instance.unregister();
    } catch (_) {}
  }
}
