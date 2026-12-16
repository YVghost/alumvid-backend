import 'dart:convert';
import 'dart:ui';

import 'package:alumvid_admin_web/services/push_service.dart';
import 'package:alumvid_admin_web/shared/acciones_aviso.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'api_service.dart';

/// Avisos de AlumVid en la barra de notificaciones de Android:
/// - con la app abierta (Android no los muestra solo),
/// - los que requieren acción, con botones y motivo escrito en la propia notificación,
/// - y se quitan solos cuando el aviso se resuelve en otro lugar.
class NotificacionesLocales {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _listo = false;

  /// Las notificaciones de Firebase usan el id 0 con su tag: se reutiliza para reemplazarlas.
  static const _id = 0;
  static const _canal = 'alumvid_operaciones';

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> inicializar({bool enSegundoPlano = false}) async {
    if (_listo || !_android) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _respuesta,
      onDidReceiveBackgroundNotificationResponse: respuestaEnSegundoPlano,
    );
    _listo = true;
    if (enSegundoPlano) return;
    PushService.bandejaDelSistema = true;
    // App abierta desde una notificación local (por ejemplo, la de una acción).
    final inicio = await _plugin.getNotificationAppLaunchDetails();
    final r = inicio?.notificationResponse;
    if ((inicio?.didNotificationLaunchApp ?? false) &&
        r != null &&
        r.actionId == null) {
      final aviso = _aviso(r.payload);
      if (aviso != null) PushService.pendiente.value = aviso;
    }
    FirebaseMessaging.onMessage.listen(recibir);
  }

  /// Push recibido (app abierta o en segundo plano).
  static Future<void> recibir(RemoteMessage m) async {
    if (!_android) return;
    if (m.data['type'] == 'dismiss') {
      final tag = m.data['tag'];
      if (tag != null && tag.isNotEmpty) await quitar(tag);
      return;
    }
    if (m.data['type'] != 'notice') return;
    await mostrar(AvisoPush.desdeMensaje(m));
  }

  static Future<void> quitar(String tag) async {
    await inicializar(enSegundoPlano: true);
    await _plugin.cancel(id: _id, tag: tag);
  }

  static Future<void> mostrar(AvisoPush a, {String? nota}) async {
    await inicializar(enSegundoPlano: true);
    final opciones = AccionesAviso.opciones(a);
    final cuerpo = nota == null ? a.cuerpo : '$nota\n${a.cuerpo}';
    await _plugin.show(
      id: _id,
      title: a.titulo,
      body: cuerpo,
      payload: jsonEncode(a.aDatos()),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _canal,
          'Avisos operativos de AlumVid',
          channelDescription:
              'Entregas, incidencias, recepciones, autorizaciones y stock bajo',
          importance: Importance.high,
          priority: Priority.high,
          tag: a.tag,
          category: a.requiereAccion
              ? AndroidNotificationCategory.reminder
              : AndroidNotificationCategory.status,
          styleInformation: BigTextStyleInformation(cuerpo),
          // Lo que requiere acción no se descarta al tocarlo: sigue hasta resolverse.
          autoCancel: !a.requiereAccion,
          actions: [
            for (final o in opciones)
              AndroidNotificationAction(
                o.id,
                o.texto,
                cancelNotification: false,
                inputs: o.pideMotivo
                    ? const [
                        AndroidNotificationActionInput(
                          label: 'Escribe el motivo (obligatorio)',
                        ),
                      ]
                    : const [],
              ),
          ],
        ),
      ),
    );
  }

  /// Resultado de una acción, en la misma notificación (mismo tag).
  static Future<void> _resultado(
    AvisoPush a,
    String titulo,
    String texto,
  ) async {
    await inicializar(enSegundoPlano: true);
    await _plugin.show(
      id: _id,
      title: titulo,
      body: texto,
      payload: jsonEncode(a.aDatos()),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _canal,
          'Avisos operativos de AlumVid',
          importance: Importance.low,
          priority: Priority.low,
          tag: a.tag,
          styleInformation: BigTextStyleInformation(texto),
          timeoutAfter: 15000,
        ),
      ),
    );
  }

  static AvisoPush? _aviso(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final d = Map<String, dynamic>.from(jsonDecode(payload) as Map);
      return AvisoPush.desdeDatos(d.map((k, v) => MapEntry(k, '${v ?? ''}')));
    } catch (_) {
      return null;
    }
  }

  static void _respuesta(NotificationResponse r) {
    final aviso = _aviso(r.payload);
    if (aviso == null) return;
    if (r.actionId == null || r.actionId!.isEmpty) {
      PushService.pendiente.value = aviso; // Toque: abrir su destino.
      return;
    }
    ejecutar(aviso, r.actionId!, r.input).then((_) {
      PushService.leidos.value++;
    });
  }

  /// Aprobar / rechazar / aplicar desde la barra, sin abrir la app.
  static Future<void> ejecutar(
    AvisoPush aviso,
    String accion,
    String? motivo,
  ) async {
    final opcion = AccionesAviso.opciones(
      aviso,
    ).where((o) => o.id == accion).firstOrNull;
    if (opcion == null) return;
    if (opcion.pideMotivo && (motivo ?? '').trim().isEmpty) {
      // El motivo es obligatorio: se vuelve a mostrar el aviso pidiéndolo.
      await mostrar(
        aviso,
        nota: 'Para ${opcion.texto.toLowerCase()} escribe el motivo.',
      );
      return;
    }
    try {
      final ok = await AccionesAviso.ejecutar(aviso, accion, motivo: motivo);
      await _resultado(aviso, '✓ $ok', aviso.titulo);
    } catch (e) {
      final texto = '$e'
          .replaceAll('Bad state: ', '')
          .replaceAll('ApiError: ', '')
          .replaceAll('Exception: ', '');
      await mostrar(aviso, nota: 'No se pudo completar: $texto');
    }
  }
}

/// Acción tocada en la barra con la app cerrada o en segundo plano.
@pragma('vm:entry-point')
Future<void> respuestaEnSegundoPlano(NotificationResponse r) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final aviso = NotificacionesLocales._aviso(r.payload);
  if (aviso == null || r.actionId == null) return;
  await ApiService.initialize();
  await NotificacionesLocales.ejecutar(aviso, r.actionId!, r.input);
}

/// Push recibido con la app cerrada o en segundo plano.
@pragma('vm:entry-point')
Future<void> fcmEnSegundoPlano(RemoteMessage m) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  // Si trae notificación visible, Android ya la mostró; solo se dibujan las de acción
  // (llegan como datos para llevar botones) y se procesan las órdenes de quitar.
  if (m.notification != null) return;
  await NotificacionesLocales.recibir(m);
}
