import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Client configuration supplied at build time, never server credentials.
class FirebaseWebService {
  static const vapidPublicKey = String.fromEnvironment(
    'FIREBASE_VAPID_PUBLIC_KEY',
  );
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static bool get configurado =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      projectId.isNotEmpty &&
      senderId.isNotEmpty;

  static Future<void> inicializar() async {
    if (!kIsWeb || !configurado || Firebase.apps.isNotEmpty) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: senderId,
          projectId: projectId,
          authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
          storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
          measurementId: String.fromEnvironment('FIREBASE_MEASUREMENT_ID'),
        ),
      );
    } catch (_) {
      debugPrint(
        'Firebase web no disponible; la administracion sigue disponible.',
      );
    }
  }
}
