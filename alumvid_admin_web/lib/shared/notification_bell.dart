import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_negocio.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../modulos/notificaciones/notificaciones_modulo.dart';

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
    PushService.changes.addListener(_message);
    PushService.openRequested.addListener(_requested);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _reload());
    _reload();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requested());
  }

  @override
  void dispose() {
    _timer?.cancel();
    PushService.changes.removeListener(_message);
    PushService.openRequested.removeListener(_requested);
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

  void _message() {
    _reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Tienes un nuevo aviso de AlumVid'),
          action: SnackBarAction(label: 'Ver', onPressed: _open),
        ),
      );
    }
  }

  void _requested() {
    if (!mounted || !PushService.openRequested.value) return;
    PushService.openRequested.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open();
    });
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
    tooltip: 'Notificaciones',
    onPressed: _open,
    icon: Badge(
      isLabelVisible: _unread > 0,
      label: Text(_unread > 99 ? '99+' : '$_unread'),
      child: const Icon(Icons.notifications_outlined),
    ),
  );
}
