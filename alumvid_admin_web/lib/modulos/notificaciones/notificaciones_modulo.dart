import 'package:flutter/material.dart';
import '../../services/api_negocio.dart';
import '../../services/push_service.dart';

class NotificacionesModulo extends StatefulWidget {
  const NotificacionesModulo({super.key});
  @override
  State<NotificacionesModulo> createState() => _NotificacionesModuloState();
}

class _NotificacionesModuloState extends State<NotificacionesModulo> {
  late Future<dynamic> _future;
  int _page = 0;
  bool _unread = false, _busy = false;
  void _load() {
    _future = Api.get('/api/notificaciones', {
      'page': '$_page',
      'size': '25',
      'unread': '$_unread',
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
    PushService.changes.addListener(_refresh);
    PushService.sync().catchError((_) {});
  }

  @override
  void dispose() {
    PushService.changes.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(_load);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Operacion completada')));
        _refresh();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notificaciones'),
      actions: [
        IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: Column(
      children: [
        Wrap(
          spacing: 12,
          children: [
            FilterChip(
              label: const Text('Sin leer'),
              selected: _unread,
              onSelected: (v) {
                setState(() {
                  _unread = v;
                  _page = 0;
                  _load();
                });
              },
            ),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _run(PushService.enable),
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Activar avisos en este dispositivo'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _run(PushService.disable),
              child: const Text('Desactivar push'),
            ),
          ],
        ),
        Expanded(
          child: FutureBuilder<dynamic>(
            future: _future,
            builder: (context, s) {
              if (s.hasError) return Center(child: Text('${s.error}'));
              if (!s.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = (s.data['items'] as List);
              return ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('${s.data['unread']} sin leer'),
                  ),
                  if (rows.isEmpty)
                    const ListTile(title: Text('No hay notificaciones')),
                  for (final r in rows)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          r['read_at'] == null
                              ? Icons.mark_email_unread_outlined
                              : Icons.drafts_outlined,
                        ),
                        title: Text('${r['title']}'),
                        subtitle: Text('${r['body']}\n${r['created_at']}'),
                        trailing: r['read_at'] == null
                            ? IconButton(
                                tooltip: 'Marcar como leida',
                                icon: const Icon(Icons.done),
                                onPressed: () => _run(() async {
                                  await Api.post(
                                    '/api/notificaciones/${r['id']}/read',
                                    {},
                                  );
                                }),
                              )
                            : null,
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: _page == 0
                            ? null
                            : () {
                                setState(() {
                                  _page--;
                                  _load();
                                });
                              },
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('${_page + 1}'),
                      IconButton(
                        onPressed: (_page + 1) * 25 >= (s.data['total'] as num)
                            ? null
                            : () {
                                setState(() {
                                  _page++;
                                  _load();
                                });
                              },
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
