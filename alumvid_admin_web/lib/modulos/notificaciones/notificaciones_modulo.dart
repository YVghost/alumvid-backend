import '../../shared/adaptable.dart';
import 'package:flutter/material.dart';
import '../../services/api_negocio.dart';
import '../../services/push_service.dart';
import '../../shared/acciones_aviso.dart';
import '../../shared/destino_aviso.dart';
import '../../shared/tema.dart';
import '../../shared/ui.dart';

/// "hace 5 min", "ayer 14:20"... para leer la bandeja de un vistazo.
String haceCuanto(DateTime? fecha, {DateTime? ahora}) {
  if (fecha == null) return '';
  final f = fecha.toLocal();
  final n = (ahora ?? DateTime.now()).toLocal();
  final d = n.difference(f);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24 && f.day == n.day) return 'hace ${d.inHours} h';
  final hora =
      '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';
  final ayer = DateTime(n.year, n.month, n.day - 1);
  if (f.year == ayer.year && f.month == ayer.month && f.day == ayer.day) {
    return 'ayer $hora';
  }
  return fmtFecha(f);
}

class NotificacionesModulo extends StatefulWidget {
  const NotificacionesModulo({super.key});
  @override
  State<NotificacionesModulo> createState() => _NotificacionesModuloState();
}

class _NotificacionesModuloState extends State<NotificacionesModulo> {
  static const _tamano = 25;
  late Future<dynamic> _future;
  int _page = 0;
  bool _busy = false;
  void _load() {
    _future = Api.get('/api/notificaciones', {
      'page': '$_page',
      'size': '$_tamano',
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
    PushService.changes.addListener(_refresh);
    PushService.leidos.addListener(_refresh);
    PushService.sync().catchError((_) {});
  }

  @override
  void dispose() {
    PushService.changes.removeListener(_refresh);
    PushService.leidos.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(_load);
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        avisoOk(context, ok);
        _refresh();
      }
    } catch (e) {
      if (mounted) avisoError(context, limpiarError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _abrir(Map<dynamic, dynamic> r) async {
    final aviso = AvisoPush.desdeFila(r);
    // La propia bandeja no es un destino: basta con marcarlo como leído.
    if (aviso.seccion == 'notificaciones') {
      if (r['read_at'] == null) {
        await _run(
          () => Api.post('/api/notificaciones/${r['id']}/read', {}),
          'Aviso marcado como leído',
        );
      }
      return;
    }
    await DestinoAviso.abrir(context, aviso);
    _refresh();
  }

  /// Pide el motivo (obligatorio al aprobar o rechazar) y ejecuta la acción del aviso.
  Future<void> _resolver(AvisoPush aviso, OpcionAviso opcion) async {
    String? motivo;
    if (opcion.pideMotivo) {
      motivo = await pedirMotivo(context, aviso, opcion);
      if (motivo == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final mensaje = await AccionesAviso.ejecutar(
        aviso,
        opcion.id,
        motivo: motivo,
      );
      if (aviso.id != null) {
        // Se quita de la vista ya; el servidor la retira para todos en segundos.
        _resueltos.add(aviso.id!);
      }
      if (mounted) avisoOk(context, mensaje);
      PushService.leidos.value++;
    } catch (e) {
      if (mounted) avisoError(context, limpiarError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  final Set<String> _resueltos = {};

  Widget _preferencias() => Card(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.phonelink_ring_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Recibe cada aviso en este dispositivo con su detalle y ábrelo con un toque.',
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: _busy
                ? null
                : () => _run(
                    PushService.enable,
                    'Avisos activados en este dispositivo',
                  ),
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Activar avisos'),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => _run(
                    PushService.disable,
                    'Avisos desactivados en este dispositivo',
                  ),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    ),
  );

  Widget _fila(Map<dynamic, dynamic> r) {
    final aviso = AvisoPush.desdeFila(r);
    final nuevo = r['read_at'] == null;
    final color = nuevo ? AppColors.primary : AppColors.textMuted;
    final destino = aviso.seccion != 'notificaciones';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: nuevo ? AppColors.primary.withValues(alpha: .06) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(r),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: .12),
                child: Icon(DestinoAviso.icono(aviso), color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            aviso.titulo,
                            style: TextStyle(
                              fontWeight: nuevo
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (nuevo)
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    if (aviso.cuerpo.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          aviso.cuerpo,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          haceCuanto(aFecha(r['created_at'])),
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        const Spacer(),
                        if (destino)
                          Text(
                            DestinoAviso.etiqueta(aviso),
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (destino)
                          Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppColors.primary,
                          ),
                      ],
                    ),
                    if (aviso.enSeguimiento)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: EstadoChip(
                          aviso.resuelto ? 'FINALIZADO' : 'EN_CURSO',
                          texto: aviso.resuelto ? 'Finalizado' : 'En curso',
                          color: aviso.resuelto
                              ? AppColors.success
                              : AppColors.info,
                        ),
                      ),
                    if (AccionesAviso.opciones(aviso).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final o in AccionesAviso.opciones(aviso))
                              o.id == 'rechazar'
                                  ? OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _resolver(aviso, o),
                                      child: Text(o.texto),
                                    )
                                  : FilledButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _resolver(aviso, o),
                                      child: Text(o.texto),
                                    ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: barraModulo(
      context,
      titulo: 'Notificaciones',
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<dynamic>(
      future: _future,
      builder: (context, s) {
        if (s.hasError) {
          return VistaError(
            mensaje: limpiarError(s.error!),
            onReintentar: _refresh,
          );
        }
        if (!s.hasData) return const CargandoLista();
        final rows = (s.data['items'] as List)
            .cast<Map<dynamic, dynamic>>()
            .where((r) => !_resueltos.contains('${r['id']}'))
            .toList();
        List<Map<dynamic, dynamic>> deTipo(String t) =>
            rows.where((r) => '${r['kind'] ?? 'INFO'}' == t).toList();
        final grupos = [
          ('Requieren tu acción', deTipo('ACCION')),
          ('En seguimiento', deTipo('SEGUIMIENTO')),
          ('Nuevos', deTipo('INFO')),
        ];
        final pendientes = (s.data['unread'] as num?)?.toInt() ?? 0;
        final total = (s.data['total'] as num?)?.toInt() ?? 0;
        return AnchoLegible(
          max: 860,
          child: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                _preferencias(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        pendientes == 0
                            ? 'Todo revisado'
                            : '$pendientes sin revisar',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                      if (pendientes > 0)
                        TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => Api.post(
                                    '/api/notificaciones/read-all',
                                    {},
                                  ),
                                  'Avisos revisados',
                                ),
                          icon: const Icon(Icons.done_all),
                          label: const Text('Marcar todo como revisado'),
                        ),
                    ],
                  ),
                ),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: VistaVacia(
                      icono: Icons.notifications_none_outlined,
                      titulo: 'Estás al día',
                      mensaje:
                          'Los avisos desaparecen al revisarlos. Las autorizaciones pendientes y los pedidos o rutas en curso se quedan aquí hasta resolverse.',
                    ),
                  ),
                for (final g in grupos)
                  if (g.$2.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: SeccionTitulo('${g.$1} (${g.$2.length})'),
                    ),
                    for (final r in g.$2) _fila(r),
                  ],
                if (total > _tamano)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Anteriores',
                        onPressed: _page == 0
                            ? null
                            : () => setState(() {
                                _page--;
                                _load();
                              }),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text(
                        'Página ${_page + 1} de ${(total / _tamano).ceil()}',
                      ),
                      IconButton(
                        tooltip: 'Siguientes',
                        onPressed: (_page + 1) * _tamano >= total
                            ? null
                            : () => setState(() {
                                _page++;
                                _load();
                              }),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Diálogo de motivo obligatorio para aprobar o rechazar desde la bandeja.
Future<String?> pedirMotivo(
  BuildContext context,
  AvisoPush aviso,
  OpcionAviso opcion,
) async {
  final ctrl = TextEditingController();
  String? error;
  final motivo = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text('${opcion.texto}: ${aviso.titulo}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 500,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Motivo *',
            helperText: 'Queda registrado en el historial del módulo.',
            errorText: error,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final t = ctrl.text.trim();
              if (t.isEmpty) {
                set(() => error = 'Escribe el motivo');
                return;
              }
              Navigator.pop(c, t);
            },
            child: Text(opcion.texto),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return motivo;
}
