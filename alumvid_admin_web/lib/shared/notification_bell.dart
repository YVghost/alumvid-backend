import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_negocio.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../modulos/notificaciones/notificaciones_modulo.dart';
import 'destino_aviso.dart';
import 'tema.dart';

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});
  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _unread = 0;
  Timer? _timer;
  bool _loading = false;
  @override
  void initState() {
    super.initState();
    PushService.changes.addListener(_reload);
    PushService.leidos.addListener(_reload);
    PushService.entrante.addListener(_entrante);
    PushService.pendiente.addListener(_pendiente);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _reload());
    _reload();
    // El toque que abrió la app pudo llegar antes de que existiera la campana.
    WidgetsBinding.instance.addPostFrameCallback((_) => _pendiente());
  }

  @override
  void dispose() {
    _timer?.cancel();
    PushService.changes.removeListener(_reload);
    PushService.leidos.removeListener(_reload);
    PushService.entrante.removeListener(_entrante);
    PushService.pendiente.removeListener(_pendiente);
    super.dispose();
  }

  Future<void> _reload() async {
    if (_loading) return;
    _loading = true;
    try {
      if (await ApiService.getToken() == null) return;
      final data = await Api.get('/api/notificaciones', {
        'page': '0',
        'size': '1',
      });
      if (mounted) {
        setState(() => _unread = (data['unread'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {
      /* Inbox may be temporarily unavailable; login and current module remain usable. */
    } finally {
      _loading = false;
    }
  }

  /// Aviso recibido con la app abierta: se muestra qué pasó y un acceso directo.
  void _entrante() {
    final aviso = PushService.entrante.value;
    // En el teléfono el aviso ya aparece en la barra de notificaciones.
    if (aviso == null || !mounted || PushService.bandejaDelSistema) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 12),
              child: Icon(
                DestinoAviso.icono(aviso),
                color: Theme.of(context).colorScheme.onInverseSurface,
              ),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    aviso.titulo,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (aviso.cuerpo.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        aviso.cuerpo,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: DestinoAviso.etiqueta(aviso),
          onPressed: () => _abrirAviso(aviso),
        ),
      ),
    );
  }

  /// Aviso tocado desde la bandeja del sistema: abre directamente su destino.
  void _pendiente() {
    final aviso = PushService.pendiente.value;
    if (!mounted || aviso == null) return;
    PushService.pendiente.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _abrirAviso(aviso);
    });
  }

  Future<void> _abrirAviso(AvisoPush aviso) async {
    await DestinoAviso.abrir(context, aviso);
    _reload();
  }

  Future<void> _open() async {
    if (await ApiService.getToken() == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificacionesModulo()),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _unread > 0
        ? 'Notificaciones ($_unread sin leer)'
        : 'Notificaciones',
    onPressed: _open,
    icon: Badge(
      isLabelVisible: _unread > 0,
      backgroundColor: AppColors.danger,
      label: Text(_unread > 99 ? '99+' : '$_unread'),
      child: Icon(
        _unread > 0
            ? Icons.notifications_active_outlined
            : Icons.notifications_outlined,
      ),
    ),
  );
}
