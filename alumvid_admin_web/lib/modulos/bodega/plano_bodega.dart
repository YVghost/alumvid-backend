import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../services/api_negocio.dart';
import '../../shared/permisos.dart';
import '../../shared/mapa_selector.dart';

class PlanoBodega extends StatefulWidget {
  const PlanoBodega({super.key, required this.permisos});
  final Permisos permisos;
  @override
  State<PlanoBodega> createState() => _PlanoBodegaState();
}

class _PlanoBodegaState extends State<PlanoBodega> {
  late Future<dynamic> _future;
  Map<String, dynamic>? _selected;
  void _load() {
    _future = Api.get('/api/ubicaciones/layout');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _geo() async {
    try {
      final config = await Api.get('/api/ubicaciones/warehouse');
      if (!mounted) return;
      final point = await Navigator.push<UbicacionElegida>(
        context,
        MaterialPageRoute(
          builder: (_) => MapaSelectorScreen(
            titulo: 'Ubicacion real de bodega',
            inicial: config['latitude'] == null
                ? null
                : LatLng(
                    double.parse('${config['latitude']}'),
                    double.parse('${config['longitude']}'),
                  ),
          ),
        ),
      );
      if (point == null || !mounted) return;
      final radius = TextEditingController(
        text: '${config['return_radius_m']}',
      );
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Geocerca de retorno'),
          content: TextField(
            controller: radius,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Radio en metros (20 a 2000)',
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () {
                final r = int.tryParse(radius.text);
                if (r != null && r >= 20 && r <= 2000) Navigator.pop(ctx, true);
              },
              child: const Text('Guardar punto y radio'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await Api.put('/api/ubicaciones/warehouse', {
        'latitude': point.punto.latitude,
        'longitude': point.punto.longitude,
        'radiusM': int.parse(radius.text),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Geocerca de bodega configurada')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _edit(Map<String, dynamic> r) async {
    final x = TextEditingController(text: '${r['plan_x'] ?? 0}'),
        y = TextEditingController(text: '${r['plan_y'] ?? 0}'),
        w = TextEditingController(text: '${r['plan_width'] ?? 150}'),
        h = TextEditingController(text: '${r['plan_height'] ?? 100}'),
        capacity = TextEditingController(text: '${r['capacity_value'] ?? ''}');
    final unit = TextEditingController(text: r['capacity_unit'] ?? '');
    String? error;
    bool busy = false;
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Espacio ${r['code']}'),
          content: SizedBox(
            width: 400,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'El plano usa una escala visual de 1000 x 1000; las coordenadas no son metros.',
                    ),
                    for (final entry in [
                      (x, 'X'),
                      (y, 'Y'),
                      (w, 'Ancho visual'),
                      (h, 'Alto visual'),
                    ])
                      TextFormField(
                        controller: entry.$1,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: entry.$2),
                        validator: (v) => int.tryParse(v ?? '') == null
                            ? 'Indica un entero'
                            : null,
                      ),
                    TextFormField(
                      controller: capacity,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Capacidad nominal (opcional)',
                      ),
                    ),
                    TextFormField(
                      controller: unit,
                      maxLength: 40,
                      decoration: const InputDecoration(
                        labelText: 'Unidad de capacidad (piezas, kg u otra)',
                      ),
                    ),
                    const Text(
                      'La capacidad es descriptiva. No se calcula peso sin pesos reales de los productos.',
                    ),
                    if (error != null) Text(error!),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!form.currentState!.validate()) return;
                      set(() => busy = true);
                      try {
                        await Api.put(
                          '/api/ubicaciones/spaces/${r['id']}/layout',
                          {
                            'x': int.parse(x.text),
                            'y': int.parse(y.text),
                            'width': int.parse(w.text),
                            'height': int.parse(h.text),
                            'capacityValue': capacity.text.isEmpty
                                ? null
                                : double.parse(
                                    capacity.text.replaceAll(',', '.'),
                                  ),
                            'capacityUnit': capacity.text.isEmpty
                                ? null
                                : unit.text.trim(),
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          set(() {
                            busy = false;
                            error = '$e';
                          });
                        }
                      }
                    },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _selected = null;
        _load();
      });
    }
  }

  Future<void> _contents(Map<String, dynamic> r) async {
    try {
      final data = await Api.get('/api/ubicaciones/spaces/${r['id']}/contents');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Contenido de ${r['code']}'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: SelectableText(_describe(data)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  String _describe(dynamic data) {
    final map = Map<String, dynamic>.from(data as Map);
    final rows = <String>[];
    for (final entry in map.entries) {
      if (entry.value is List) {
        rows.add(entry.key);
        for (final raw in entry.value) {
          if (raw is Map) {
            rows.add(
              '${raw['product_name'] ?? raw['name'] ?? raw['code'] ?? ''} / ${raw['quantity'] ?? ''} ${raw['length_m'] != null
                  ? '${raw['length_m']} m'
                  : raw['width_cm'] != null
                  ? '${raw['width_cm']} x ${raw['height_cm']} cm'
                  : ''}',
            );
          }
        }
      }
    }
    return rows.isEmpty ? 'Sin material registrado' : rows.join('\n');
  }

  Future<String?> _reason(String title) async {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Motivo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteRequest(Map<String, dynamic> r) async {
    final reason = await _reason('Solicitar eliminacion de ${r['code']}');
    if (reason == null) return;
    try {
      await Api.post('/api/ubicaciones/spaces/${r['id']}/deletion-request', {
        'requestId': Api.nuevoId(),
        'reason': reason,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Solicitud pendiente de autorizacion administrativa'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _requests() async {
    try {
      final rows = await Api.get('/api/ubicaciones/deletion-requests') as List;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Solicitudes de eliminacion'),
          content: SizedBox(
            width: 560,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (rows.isEmpty) const Text('No hay solicitudes pendientes'),
                for (final r in rows)
                  ListTile(
                    title: Text('${r['code']}'),
                    subtitle: Text('${r['requested_name']}: ${r['reason']}'),
                    trailing: widget.permisos.usuario.isAdmin
                        ? PopupMenuButton<String>(
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'approve',
                                child: Text('Autorizar eliminacion'),
                              ),
                              PopupMenuItem(
                                value: 'reject',
                                child: Text('Rechazar'),
                              ),
                            ],
                            onSelected: (decision) async {
                              Navigator.pop(ctx);
                              final reason = await _reason(
                                decision == 'approve'
                                    ? 'Autorizar eliminacion de ${r['code']}'
                                    : 'Rechazar solicitud',
                              );
                              if (reason == null) return;
                              try {
                                await Api.post(
                                  '/api/ubicaciones/deletion-requests/${r['id']}/$decision',
                                  {'reason': reason},
                                );
                                if (mounted) {
                                  setState(() {
                                    _selected = null;
                                    _load();
                                  });
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(
                                    context,
                                  ).showSnackBar(SnackBar(content: Text('$e')));
                                }
                              }
                            },
                          )
                        : null,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Wrap(
        spacing: 12,
        children: [
          TextButton.icon(
            onPressed: () {
              setState(_load);
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Actualizar plano'),
          ),
          if (widget.permisos.usuario.can('LOCATIONS_MANAGE'))
            TextButton.icon(
              onPressed: _requests,
              icon: const Icon(Icons.approval_outlined),
              label: const Text('Solicitudes'),
            ),
          if (widget.permisos.usuario.isAdmin)
            TextButton.icon(
              onPressed: _geo,
              icon: const Icon(Icons.location_on_outlined),
              label: const Text('Punto de bodega y geocerca'),
            ),
        ],
      ),
      if (_selected != null)
        ListTile(
          title: Text(
            '${_selected!['code']} / ${_selected!['physical_pieces']} piezas registradas',
          ),
          subtitle: Text(
            _selected!['capacity_value'] == null
                ? 'Capacidad sin definir'
                : 'Capacidad nominal: ${_selected!['capacity_value']} ${_selected!['capacity_unit']}',
          ),
          trailing: Wrap(
            children: [
              TextButton(
                onPressed: () => _contents(_selected!),
                child: const Text('Contenido'),
              ),
              if (widget.permisos.usuario.can('LOCATIONS_MANAGE'))
                TextButton(
                  onPressed: () => _edit(_selected!),
                  child: const Text('Editar plano'),
                ),
              if (widget.permisos.usuario.can('LOCATIONS_MANAGE'))
                TextButton(
                  onPressed: () => _deleteRequest(_selected!),
                  child: const Text('Solicitar eliminacion'),
                ),
            ],
          ),
        ),
      Expanded(
        child: FutureBuilder<dynamic>(
          future: _future,
          builder: (context, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = s.data as List;
            return InteractiveViewer(
              minScale: .3,
              maxScale: 3,
              constrained: false,
              child: SizedBox(
                width: 1000,
                height: 1000,
                child: Stack(
                  children: [
                    for (int i = 0; i < rows.length; i++)
                      Positioned(
                        left: (rows[i]['plan_x'] ?? (i % 5) * 190).toDouble(),
                        top: (rows[i]['plan_y'] ?? (i ~/ 5) * 130).toDouble(),
                        width: (rows[i]['plan_width'] ?? 170).toDouble(),
                        height: (rows[i]['plan_height'] ?? 110).toDouble(),
                        child: Card(
                          color: rows[i]['active'] == true
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : Theme.of(
                                  context,
                                ).disabledColor.withValues(alpha: .15),
                          child: InkWell(
                            onTap: () => setState(
                              () => _selected = Map<String, dynamic>.from(
                                rows[i],
                              ),
                            ),
                            child: Center(
                              child: Text(
                                '${rows[i]['code']}\n${rows[i]['physical_pieces']} piezas',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}
