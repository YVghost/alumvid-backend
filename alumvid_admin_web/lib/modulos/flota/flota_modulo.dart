import '../../shared/adaptable.dart';
import 'package:flutter/material.dart';
import '../../services/api_negocio.dart';
import '../../shared/permisos.dart';

class FlotaModulo extends StatefulWidget {
  const FlotaModulo({super.key, required this.permisos});
  final Permisos permisos;
  @override
  State<FlotaModulo> createState() => _FlotaModuloState();
}

class _FlotaModuloState extends State<FlotaModulo> {
  late Future<dynamic> _future;
  int _page = 0;
  void _load() {
    _future = Api.get('/api/flota/vehicles', {'page': '$_page', 'size': '25'});
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _refresh() {
    if (mounted) setState(_load);
  }

  Future<void> _vehicle([Map<String, dynamic>? item]) async {
    final plate = TextEditingController(text: item?['plate']),
        model = TextEditingController(text: item?['model']);
    bool active = item?['active'] ?? true;
    String state = item?['state'] ?? 'DISPONIBLE';
    final form = GlobalKey<FormState>();
    bool busy = false;
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(item == null ? 'Registrar vehiculo' : 'Editar vehiculo'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: plate,
                    decoration: const InputDecoration(labelText: 'Placa'),
                    textCapitalization: TextCapitalization.characters,
                    validator: (s) =>
                        RegExp(
                          r'^[A-Z]{3}-?[0-9]{3,4}$',
                        ).hasMatch((s ?? '').trim().toUpperCase())
                        ? null
                        : 'Ejemplo: PAB-1234',
                  ),
                  TextFormField(
                    controller: model,
                    decoration: const InputDecoration(labelText: 'Modelo'),
                    maxLength: 150,
                    validator: (s) =>
                        (s ?? '').trim().isEmpty ? 'Indica el modelo' : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: state,
                    items: const [
                      DropdownMenuItem(
                        value: 'DISPONIBLE',
                        child: Text('Disponible'),
                      ),
                      DropdownMenuItem(
                        value: 'MANTENIMIENTO',
                        child: Text('En mantenimiento'),
                      ),
                    ],
                    onChanged: (v) => state = v!,
                    decoration: const InputDecoration(
                      labelText: 'Disponibilidad',
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Activo'),
                    value: active,
                    onChanged: (v) => set(() => active = v),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                ],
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
                        final body = {
                          'plate': plate.text.trim().toUpperCase(),
                          'model': model.text.trim(),
                          'active': active,
                          'state': state,
                        };
                        if (item == null) {
                          await Api.post('/api/flota/vehicles', body);
                        } else {
                          await Api.put(
                            '/api/flota/vehicles/${item['id']}',
                            body,
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          set(() {
                            error = '$e';
                            busy = false;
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
    if (saved == true) _refresh();
  }

  Future<void> _assign(Map<String, dynamic> vehicle) async {
    try {
      final raw = await Api.get('/api/v1/logistica/rutas');
      final routes = (raw as List)
          .where((r) => r['estado'] == 'PENDIENTE' && r['choferId'] != null)
          .toList();
      if (!mounted) return;
      if (routes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No hay rutas pendientes con chofer.')),
        );
        return;
      }
      String? route;
      String? error;
      bool busy = false;
      final command = Api.nuevoId();
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: Text('Asignar ${vehicle['plate']}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  items: [
                    for (final r in routes)
                      DropdownMenuItem(
                        value: '${r['id']}',
                        child: Text(
                          '${r['codigoRuta']} - ${r['choferNombre']}',
                        ),
                      ),
                  ],
                  onChanged: (v) => route = v,
                  decoration: const InputDecoration(
                    labelText: 'Ruta pendiente',
                  ),
                ),
                if (error != null) Text(error!),
              ],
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
                        if (route == null) return;
                        set(() => busy = true);
                        try {
                          await Api.post(
                            '/api/flota/vehicles/${vehicle['id']}/assign',
                            {'requestId': command, 'routeId': route},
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
                child: const Text('Asignar'),
              ),
            ],
          ),
        ),
      );
      if (saved == true) _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _release(Map<String, dynamic> v) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Liberar vehiculo'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Motivo / recepcion fisica',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true || reason.text.trim().isEmpty) return;
    try {
      await Api.post('/api/flota/vehicles/${v['id']}/release', {
        'reason': reason.text.trim(),
      });
      _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.permisos.usuario;
    return Scaffold(
      appBar: barraModulo(
        context,
        titulo: 'Flota',
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: user.can('DASHBOARD_READ')
          ? FloatingActionButton.extended(
              onPressed: _vehicle,
              icon: const Icon(Icons.add),
              label: const Text('Vehiculo'),
            )
          : null,
      body: FutureBuilder<dynamic>(
        future: _future,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text('${s.error}'));
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = s.data['items'] as List;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final raw in rows)
                Builder(
                  builder: (context) {
                    final v = Map<String, dynamic>.from(raw);
                    final assigned = v['route_id'] != null;
                    return Card(
                      child: ListTile(
                        title: Text('${v['plate']} - ${v['model']}'),
                        subtitle: Text(
                          '${v['active'] == true ? v['state'] : 'INACTIVO'}${assigned ? ' / Ruta asignada' : ''}',
                        ),
                        trailing: Wrap(
                          children: [
                            if (user.can('DASHBOARD_READ'))
                              IconButton(
                                tooltip: 'Editar',
                                onPressed: () => _vehicle(v),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                            if (!assigned &&
                                (user.can('ROUTE_ASSIGN') ||
                                    user.can('ROUTE_CREATE')))
                              IconButton(
                                tooltip: 'Asignar ruta',
                                onPressed: () => _assign(v),
                                icon: const Icon(Icons.add_road),
                              ),
                            if (assigned &&
                                (user.can('ROUTE_ASSIGN') ||
                                    user.can('ROUTE_RETURN')))
                              IconButton(
                                tooltip: 'Liberar despues de retorno',
                                onPressed: () => _release(v),
                                icon: const Icon(Icons.garage_outlined),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              if (rows.isEmpty)
                const ListTile(title: Text('No hay vehiculos registrados')),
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
    );
  }
}
