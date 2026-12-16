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

/// Lo que un aviso necesita para mostrarse, abrir su destino y, si aplica, resolverse.
/// Llega igual desde un push de Firebase, una notificación local o una fila de la bandeja.
class AvisoPush {
  const AvisoPush({
    this.id,
    required this.titulo,
    required this.cuerpo,
    required this.link,
    this.tipo = 'INFO',
    this.accion,
    this.sujeto,
    this.resuelto = false,
    String? etiquetaBandeja,
  }) : _tag = etiquetaBandeja;
  final String? id;
  final String titulo;
  final String cuerpo;

  /// Ruta interna `/seccion/id` (por ejemplo `/pedidos/{id}`).
  final String link;

  /// INFO (desaparece al revisarse), ACCION (sigue hasta resolverse) o SEGUIMIENTO.
  final String tipo;

  /// Acción pendiente: AJUSTE_DECIDIR, AJUSTE_APLICAR, ESPACIO_DECIDIR, RECEPCION_APLICAR, STOCK_REPONER.
  final String? accion;

  /// Registro afectado, `tipo:id` (por ejemplo `ajuste:{id}`).
  final String? sujeto;

  /// Seguimiento que ya llegó a su estado final (entregado, cancelado, completado).
  final bool resuelto;
  final String? _tag;

  bool get requiereAccion => tipo == 'ACCION';
  bool get enSeguimiento => tipo == 'SEGUIMIENTO';

  /// Identificador de la notificación en la barra del teléfono (igual que el servidor).
  String get tag =>
      _tag ??
      (enSeguimiento && sujeto != null
          ? sujeto!
          : requiereAccion && sujeto != null
          ? '$accion:$sujeto'
          : (id ?? link));

  /// Id del registro sobre el que se actúa (la parte final de `sujeto`).
  String? get idSujeto {
    final s = sujeto;
    if (s == null || !s.contains(':')) return null;
    return s.substring(s.indexOf(':') + 1);
  }

  List<String> get _partes =>
      link.split('/').where((p) => p.trim().isNotEmpty).toList();

  /// Sección de la app que abre el aviso (pedidos, rutas, inventario...).
  String get seccion => _partes.isEmpty ? 'notificaciones' : _partes.first;

  /// Registro concreto dentro de la sección, si el aviso apunta a uno.
  String? get registro => _partes.length > 1 ? _partes[1] : null;

  factory AvisoPush.desdeMensaje(RemoteMessage m) => AvisoPush.desdeDatos(
    m.data.map((k, v) => MapEntry(k, '${v ?? ''}')),
    titulo: m.notification?.title,
    cuerpo: m.notification?.body,
  );

  /// Datos del push (`notificationId`, `link`, `title`, `body`, `kind`, `action`, `subject`, `tag`).
  factory AvisoPush.desdeDatos(
    Map<String, String> d, {
    String? titulo,
    String? cuerpo,
  }) {
    String texto(String k) => (d[k] ?? '').trim();
    String? opcional(String k) => texto(k).isEmpty ? null : texto(k);
    final screen = texto('screen');
    return AvisoPush(
      id: opcional('notificationId'),
      titulo: texto('title').isNotEmpty
          ? texto('title')
          : (titulo ?? 'AlumVid'),
      cuerpo: texto('body').isNotEmpty ? texto('body') : (cuerpo ?? ''),
      link: texto('link').isNotEmpty
          ? texto('link')
          : (screen.isEmpty ? '/notificaciones' : '/$screen'),
      tipo: opcional('kind') ?? 'INFO',
      accion: opcional('action'),
      sujeto: opcional('subject'),
      resuelto: texto('resolved') == 'true',
      etiquetaBandeja: opcional('tag'),
    );
  }

  factory AvisoPush.desdeFila(Map<dynamic, dynamic> r) => AvisoPush(
    id: r['id']?.toString(),
    titulo: '${r['title'] ?? 'Aviso'}',
    cuerpo: '${r['body'] ?? ''}',
    link: '${r['link'] ?? ''}',
    tipo: '${r['kind'] ?? 'INFO'}',
    accion: r['action']?.toString(),
    sujeto: r['subject']?.toString(),
    resuelto: r['resolved'] == true,
  );

  /// Para guardar el aviso dentro de una notificación local y recuperarlo al tocarla.
  Map<String, String> aDatos() => {
    'notificationId': ?id,
    'title': titulo,
    'body': cuerpo,
    'link': link,
    'kind': tipo,
    'action': ?accion,
    'subject': ?sujeto,
    'resolved': '$resuelto',
    'tag': tag,
  };
}

/// Push is opt-in and bound to a live AlumVid session. Internal inbox works without it.
class PushService {
  static StreamSubscription<String>? _refresh;
  static StreamSubscription<RemoteMessage>? _foreground;
  static final changes = ValueNotifier<int>(0);

  /// Sube cuando un aviso se marca como leído: contador y bandeja se recargan en silencio.
  static final leidos = ValueNotifier<int>(0);
  static bool _binding = false;

  /// Aviso que el usuario tocó en la bandeja del teléfono/navegador: falta abrir su destino.
  static final pendiente = ValueNotifier<AvisoPush?>(null);

  /// Último aviso recibido con la app abierta (se muestra dentro de la app).
  static final entrante = ValueNotifier<AvisoPush?>(null);

  /// La app móvil lo pone en `true`: ella misma dibuja los avisos en la barra del teléfono
  /// y la app no muestra además el mensaje interno.
  static bool bandejaDelSistema = false;
  static StreamSubscription<RemoteMessage>? _opened;
  static bool _inicialLeido = false;
  static bool _webEscuchando = false;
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
      if (kIsWeb) {
        await configureFirebaseWorker();
        if (!_webEscuchando) {
          _webEscuchando = true;
          escucharAvisosWeb((d) => pendiente.value = AvisoPush.desdeDatos(d));
        }
      }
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
        (m) => pendiente.value = AvisoPush.desdeMensaje(m),
      );
      // App cerrada: el toque que la abrió se entrega una sola vez.
      if (!_inicialLeido) {
        _inicialLeido = true;
        final inicial = await messaging.getInitialMessage();
        if (inicial != null) pendiente.value = AvisoPush.desdeMensaje(inicial);
      }
      _foreground ??= FirebaseMessaging.onMessage.listen((m) {
        changes.value++;
        // Las órdenes de "quitar de la barra" no son avisos para el usuario.
        if (m.data['type'] == 'dismiss') return;
        entrante.value = AvisoPush.desdeMensaje(m);
      });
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
