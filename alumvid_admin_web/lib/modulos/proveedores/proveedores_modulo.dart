import '../../shared/adaptable.dart';
import '../../shared/identificacion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_negocio.dart';
import '../../shared/permisos.dart';

class ProveedoresModulo extends StatefulWidget {
  const ProveedoresModulo({super.key, required this.permisos});
  final Permisos permisos;
  @override
  State<ProveedoresModulo> createState() => _ProveedoresModuloState();
}

class _ProveedoresModuloState extends State<ProveedoresModulo> {
  final _search = TextEditingController();
  int _page = 0, _total = 0;
  bool _inactive = false, _busy = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  @override
  void initState() {
    super.initState();
    if (widget.permisos.usuario.can('SUPPLIERS_MANAGE')) {
      _load();
    } else {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d =
          await Api.get('/api/proveedores/suppliers', {
                'q': _search.text.trim(),
                'includeInactive': '$_inactive',
                'page': '$_page',
                'size': '25',
              })
              as Map;
      if (mounted) {
        setState(() {
          _items = (d['items'] as List)
              .map((x) => Map<String, dynamic>.from(x as Map))
              .toList();
          _total = (d['total'] as num).toInt();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? before]) async {
    final result = await mostrarFormularioProveedor(context, before: before);
    if (result != null && mounted) _load();
  }

  Future<void> _detail(Map<String, dynamic> supplier) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _SupplierDetail(supplier: supplier),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.permisos.usuario.can('SUPPLIERS_MANAGE')) {
      return const Center(child: Text('Sin acceso a proveedores'));
    }
    return Scaffold(
      appBar: barraModulo(
        context,
        titulo: 'Proveedores',
        actions: [
          IconButton(
            onPressed: _busy ? null : _load,
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _search,
                    decoration: const InputDecoration(
                      labelText: 'Nombre o RUC',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) {
                      _page = 0;
                      _load();
                    },
                  ),
                ),
                FilterChip(
                  label: const Text('Incluir inactivos'),
                  selected: _inactive,
                  onSelected: (v) {
                    setState(() {
                      _inactive = v;
                      _page = 0;
                    });
                    _load();
                  },
                ),
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo proveedor'),
                ),
                Text('$_total proveedores'),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('No se pudo cargar: $_error'),
            ),
          Expanded(
            child: !_busy && _items.isEmpty
                ? const Center(
                    child: Text('Sin proveedores para estos filtros'),
                  )
                : ListView.builder(
                    itemCount: _items.length,
                    itemBuilder: (c, i) {
                      final p = _items[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: ListTile(
                          leading: const Icon(Icons.storefront_outlined),
                          title: Text('${p['name']}'),
                          subtitle: Text(
                            'RUC ${p['ruc']} | ${p['phone']} | ${p['active'] == true ? 'Activo' : 'Inactivo'}',
                          ),
                          onTap: () => _detail(p),
                          trailing: IconButton(
                            tooltip: 'Editar proveedor',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _edit(p),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _page > 0 && !_busy
                    ? () {
                        _page--;
                        _load();
                      }
                    : null,
                child: const Text('Anterior'),
              ),
              Text('Pagina ${_page + 1}'),
              TextButton(
                onPressed: (_page + 1) * 25 < _total && !_busy
                    ? () {
                        _page++;
                        _load();
                      }
                    : null,
                child: const Text('Siguiente'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SupplierDetail extends StatefulWidget {
  const _SupplierDetail({required this.supplier});
  final Map<String, dynamic> supplier;
  @override
  State<_SupplierDetail> createState() => _SupplierDetailState();
}

class _SupplierDetailState extends State<_SupplierDetail> {
  late Future<List<dynamic>> _future;
  String get id => '${widget.supplier['id']}';
  void _reload() {
    _future = Future.wait([
      Api.get('/api/proveedores/suppliers/$id/products'),
      Api.get('/api/proveedores/suppliers/$id/history'),
    ]);
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _link() async {
    final search = TextEditingController(), reference = TextEditingController();
    List<Map<String, dynamic>> results = [];
    String? selected, error;
    bool busy = false;
    final changed = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Relacionar producto'),
          content: SizedBox(
            width: 550,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: search,
                    decoration: const InputDecoration(
                      labelText: 'Nombre o codigo de producto',
                    ),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            set(() => busy = true);
                            try {
                              final d =
                                  await Api.get('/api/products', {
                                        'q': search.text.trim(),
                                        'size': '25',
                                      })
                                      as Map;
                              if (c.mounted) {
                                set(() {
                                  results = (d['items'] as List)
                                      .map(
                                        (x) =>
                                            Map<String, dynamic>.from(x as Map),
                                      )
                                      .toList();
                                  selected = null;
                                  error = null;
                                });
                              }
                            } catch (e) {
                              if (c.mounted) set(() => error = '$e');
                            } finally {
                              if (c.mounted) set(() => busy = false);
                            }
                          },
                    child: const Text('Buscar productos'),
                  ),
                  if (results.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: ValueKey(results.map((x) => x['id']).join(',')),
                      initialValue: selected,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Producto *',
                      ),
                      items: results
                          .map(
                            (p) => DropdownMenuItem(
                              value: '${p['id']}',
                              child: Text(
                                '${p['code']} - ${p['name']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => set(() => selected = v),
                    ),
                  TextField(
                    controller: reference,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Codigo del proveedor',
                    ),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(c).colorScheme.error),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: busy || selected == null
                  ? null
                  : () async {
                      set(() => busy = true);
                      try {
                        await Api.post(
                          '/api/proveedores/suppliers/$id/products',
                          {
                            'productId': selected,
                            'externalCode': reference.text.trim(),
                            'active': true,
                          },
                        );
                        if (c.mounted) Navigator.pop(c, true);
                      } catch (e) {
                        if (c.mounted) {
                          set(() {
                            busy = false;
                            error = '$e';
                          });
                        }
                      }
                    },
              child: const Text('Relacionar'),
            ),
          ],
        ),
      ),
    );
    search.dispose();
    reference.dispose();
    if (changed == true && mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.supplier['name']}')),
    body: FutureBuilder<List<dynamic>>(
      future: _future,
      builder: (c, s) {
        if (s.hasError) {
          return Center(child: Text('No se pudo consultar: ${s.error}'));
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final products = s.data![0] as List,
            history = (s.data![1] as Map)['items'] as List;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('RUC ${widget.supplier['ruc']}'),
            Text('Contacto: ${widget.supplier['contact']}'),
            Text('Telefono: ${widget.supplier['phone']}'),
            Text('Correo: ${widget.supplier['email']}'),
            Text('Direccion: ${widget.supplier['address']}'),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: Text('Productos suministrados')),
                if (widget.supplier['active'] == true)
                  FilledButton.icon(
                    onPressed: _link,
                    icon: const Icon(Icons.add_link),
                    label: const Text('Relacionar'),
                  ),
              ],
            ),
            for (final p in products)
              Card(
                child: ListTile(
                  title: Text('${p['product_code']} - ${p['product_name']}'),
                  subtitle: Text(
                    'Referencia ${p['external_code']} | ${p['active'] == true ? 'Activo' : 'Inactivo'}',
                  ),
                ),
              ),
            if (products.isEmpty) const Text('Sin productos relacionados'),
            const SizedBox(height: 24),
            const Text('Historial reciente'),
            for (final e in history)
              ListTile(
                title: Text('${e['action']}'),
                subtitle: Text('${e['actor_name']} | ${e['created_at']}'),
              ),
          ],
        );
      },
    ),
  );
}

Future<Map<String, dynamic>?> mostrarFormularioProveedor(
  BuildContext context, {
  Map<String, dynamic>? before,
}) async {
  final name = TextEditingController(text: '${before?['name'] ?? ''}'),
      ruc = TextEditingController(text: '${before?['ruc'] ?? ''}'),
      phone = TextEditingController(text: '${before?['phone'] ?? ''}'),
      email = TextEditingController(text: '${before?['email'] ?? ''}'),
      contact = TextEditingController(text: '${before?['contact'] ?? ''}'),
      address = TextEditingController(text: '${before?['address'] ?? ''}');
  final form = GlobalKey<FormState>();
  bool active = before?['active'] != false, saving = false;
  String? error;
  final changed = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(before == null ? 'Nuevo proveedor' : 'Editar proveedor'),
        content: SizedBox(
          width: 550,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        error!,
                        style: TextStyle(color: Theme.of(c).colorScheme.error),
                      ),
                    ),
                  TextFormField(
                    controller: name,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Nombre o razon social *',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Indica el nombre' : null,
                  ),
                  TextFormField(
                    controller: ruc,
                    maxLength: 13,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'RUC *'),
                    validator: (v) => RegExp(r'^\d{13}$').hasMatch(v ?? '')
                        ? null
                        : 'Ingresa los 13 digitos del RUC',
                  ),
                  TextFormField(
                    controller: phone,
                    validator: validarTelefono,
                    maxLength: 40,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Telefono fijo o movil',
                      hintText: '02XXXXXXX / 09XXXXXXXX',
                    ),
                  ),
                  TextFormField(
                    controller: email,
                    maxLength: 150,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Correo'),
                    validator: (v) =>
                        (v ?? '').isNotEmpty &&
                            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v!)
                        ? 'Correo invalido'
                        : null,
                  ),
                  TextFormField(
                    controller: contact,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Persona de contacto',
                    ),
                  ),
                  TextFormField(
                    controller: address,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Direccion'),
                  ),
                  SwitchListTile(
                    title: const Text('Proveedor activo'),
                    value: active,
                    onChanged: saving ? null : (v) => set(() => active = v),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    if (!form.currentState!.validate()) return;
                    set(() {
                      saving = true;
                      error = null;
                    });
                    try {
                      final data = {
                        'name': name.text.trim(),
                        'ruc': ruc.text.trim(),
                        'phone': phone.text.trim(),
                        'email': email.text.trim(),
                        'contact': contact.text.trim(),
                        'address': address.text.trim(),
                        'active': active,
                      };
                      dynamic result;
                      if (before == null) {
                        result = await Api.post(
                          '/api/proveedores/suppliers',
                          data,
                        );
                      } else {
                        result = await Api.put(
                          '/api/proveedores/suppliers/${before['id']}',
                          data,
                        );
                      }
                      if (c.mounted) {
                        Navigator.pop(
                          c,
                          Map<String, dynamic>.from(result as Map),
                        );
                      }
                    } catch (e) {
                      if (c.mounted) {
                        set(() {
                          saving = false;
                          error = '$e';
                        });
                      }
                    }
                  },
            child: Text(saving ? 'Guardando...' : 'Guardar'),
          ),
        ],
      ),
    ),
  );
  for (final ctrl in [name, ruc, phone, email, contact, address]) {
    ctrl.dispose();
  }
  return changed;
}
