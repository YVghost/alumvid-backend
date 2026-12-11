import '../proveedores/proveedores_modulo.dart' show mostrarFormularioProveedor;
import 'package:flutter/material.dart';
import '../../services/api_negocio.dart';
import '../../shared/permisos.dart';
import '../../shared/selector_producto.dart';

class ComprasModulo extends StatefulWidget {
  const ComprasModulo({
    super.key,
    required this.permisos,
    this.abrirRegistro = false,
  });
  final bool abrirRegistro;
  final Permisos permisos;
  @override
  State<ComprasModulo> createState() => _ComprasModuloState();
}

class _ComprasModuloState extends State<ComprasModulo> {
  late Future<dynamic> _future;
  int _page = 0;
  void _load() {
    _future = Api.get('/api/compras', {'page': '$_page', 'size': '25'});
  }

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.abrirRegistro) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _new());
    }
  }

  void _refresh() {
    if (mounted) setState(_load);
  }

  Future<void> _new() async {
    try {
      final suppliers = await Api.get('/api/proveedores/directory') as List;
      if (!mounted) return;
      final reference = TextEditingController(),
          notes = TextEditingController();
      String? supplier, error, purchaseId;
      bool busy = false;
      final lines = <Map<String, dynamic>>[];
      final command = Api.nuevoId();
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: const Text('Registrar recepci?n de compra'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey(supplier),
                      initialValue: supplier,
                      isExpanded: true,
                      items: [
                        for (final s in suppliers)
                          DropdownMenuItem(
                            value: '${s['id']}',
                            child: Text('${s['name']}'),
                          ),
                      ],
                      onChanged: (v) => supplier = v,
                      decoration: const InputDecoration(labelText: 'Proveedor'),
                    ),
                    if (widget.permisos.usuario.can('SUPPLIERS_MANAGE'))
                      TextButton.icon(
                        icon: const Icon(Icons.person_add_alt),
                        label: const Text('Crear proveedor nuevo'),
                        onPressed: busy
                            ? null
                            : () async {
                                final added = await mostrarFormularioProveedor(
                                  ctx,
                                );
                                if (added == null || !ctx.mounted) return;
                                set(() {
                                  suppliers.add(added);
                                  supplier = '${added['id']}';
                                });
                              },
                      ),
                    TextField(
                      controller: reference,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'Referencia / comprobante',
                      ),
                    ),
                    TextField(
                      controller: notes,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Observaciones',
                      ),
                    ),
                    for (final line in lines)
                      ListTile(
                        title: Text('${line['name']}'),
                        subtitle: Text('${line['quantity']} unidades'),
                        trailing: IconButton(
                          onPressed: busy
                              ? null
                              : () => set(() => lines.remove(line)),
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final product = await seleccionarProducto(ctx);
                              if (product == null || !ctx.mounted) return;
                              final qty = TextEditingController(text: '1');
                              final cost = TextEditingController();
                              final added = await showDialog<bool>(
                                context: ctx,
                                builder: (sub) => AlertDialog(
                                  title: Text('${product['name']}'),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextField(
                                        controller: qty,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                          labelText: 'Cantidad entera',
                                        ),
                                      ),
                                      if (widget.permisos.usuario.can(
                                        'COST_READ',
                                      ))
                                        TextField(
                                          controller: cost,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          decoration: const InputDecoration(
                                            labelText:
                                                'Costo unitario USD (opcional)',
                                          ),
                                        ),
                                    ],
                                  ),
                                  actions: [
                                    FilledButton(
                                      onPressed: () {
                                        if ((int.tryParse(qty.text) ?? 0) > 0) {
                                          Navigator.pop(sub, true);
                                        }
                                      },
                                      child: const Text('Agregar'),
                                    ),
                                  ],
                                ),
                              );
                              if (added == true && ctx.mounted) {
                                set(
                                  () => lines.add({
                                    'productId': product['id'],
                                    'name': product['name'],
                                    'quantity': int.parse(qty.text),
                                    if (cost.text.isNotEmpty)
                                      'unitCost': double.tryParse(
                                        cost.text.replaceAll(',', '.'),
                                      ),
                                  }),
                                );
                              }
                            },
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar producto'),
                    ),
                    if (error != null) Text(error!),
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
                        if (supplier == null || lines.isEmpty) {
                          set(() => error = 'Selecciona proveedor y productos');
                          return;
                        }
                        set(() => busy = true);
                        try {
                          final created = await Api.post('/api/compras', {
                            'requestId': command,
                            'supplierId': supplier,
                            'reference': reference.text.trim(),
                            'notes': notes.text.trim(),
                            'lines': [
                              for (final l in lines)
                                {
                                  'productId': l['productId'],
                                  'quantity': l['quantity'],
                                  if (l['unitCost'] != null)
                                    'unitCost': l['unitCost'],
                                },
                            ],
                          });
                          purchaseId = '${created['id']}';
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
                child: const Text('Guardar ficha y recibir material'),
              ),
            ],
          ),
        ),
      );
      if (saved == true) {
        _refresh();
        if (purchaseId != null && mounted) await _open(purchaseId!);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _open(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _PurchaseDetail(id: id, permisos: widget.permisos),
      ),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Recepciones e historial'),
      actions: [
        IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    floatingActionButton: widget.permisos.usuario.can('PURCHASES_CREATE')
        ? FloatingActionButton.extended(
            onPressed: _new,
            icon: const Icon(Icons.add),
            label: const Text('Nueva recepci?n'),
          )
        : null,
    body: FutureBuilder<dynamic>(
      future: _future,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final rows = s.data['items'] as List;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final r in rows)
              Card(
                child: ListTile(
                  title: Text('Compra ${r['number']} - ${r['supplier_name']}'),
                  subtitle: Text('${r['state']} / ${r['reference']}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open('${r['id']}'),
                ),
              ),
            if (rows.isEmpty)
              const ListTile(title: Text('A?n no hay recepciones registradas')),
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

class _PurchaseDetail extends StatefulWidget {
  const _PurchaseDetail({required this.id, required this.permisos});
  final String id;
  final Permisos permisos;
  @override
  State<_PurchaseDetail> createState() => _PurchaseDetailState();
}

class _PurchaseDetailState extends State<_PurchaseDetail> {
  late Future<dynamic> _future;
  bool _busy = false;
  void _load() {
    _future = Api.get('/api/compras/${widget.id}');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _apply(String id) async {
    setState(() => _busy = true);
    try {
      final result = await Api.post('/api/compras/receipts/$id/apply', {});
      if (!mounted) return;
      final pending = (result['lines'] as List)
          .where((l) => l['state'] != 'APLICADO')
          .toList();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['state'] == 'APLICADO'
                ? 'Recepcion aplicada al inventario'
                : 'Recepcion pendiente: ${pending.map((l) => l['last_error'] ?? 'Sin confirmar').join('; ')}',
          ),
        ),
      );
      setState(_load);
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

  Future<void> _receive(Map<String, dynamic> line) async {
    final qty = TextEditingController(text: '1'),
        location = TextEditingController(),
        length = TextEditingController(),
        width = TextEditingController(),
        height = TextEditingController();
    final form = GlobalKey<FormState>();
    Map<String, dynamic>? format;
    try {
      if (line['pieces_managed'] == true) {
        format = Map<String, dynamic>.from(
          await Api.get('/api/retazos/products/${line['product_id']}/summary'),
        );
        length.text = '${format['fullLengthM'] ?? ''}';
        width.text = '${format['fullWidthCm'] ?? ''}';
        height.text = '${format['fullHeightCm'] ?? ''}';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    if (!mounted) return;
    final command = Api.nuevoId();
    bool busy = false;
    String? error;
    String? positive(String? v) =>
        (double.tryParse((v ?? '').replaceAll(',', '.')) ?? 0) > 0
        ? null
        : 'Medida positiva requerida';
    final receipt = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Recepcion parcial'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${line['product_name']} / pendiente ${line['quantity'] - line['received']}',
                  ),
                  TextFormField(
                    controller: qty,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad fisica (max. 200 por lote)',
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 200
                          ? 'Indica un entero de 1 a 200'
                          : null;
                    },
                  ),
                  TextFormField(
                    controller: location,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Ubicacion de recepcion',
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'Indica una ubicacion'
                        : null,
                  ),
                  if (format != null && format['kind'] == 'ALUMINIO')
                    TextFormField(
                      controller: length,
                      decoration: const InputDecoration(
                        labelText: 'Largo real (m)',
                      ),
                      validator: positive,
                    ),
                  if (format != null && format['kind'] == 'VIDRIO') ...[
                    TextFormField(
                      controller: width,
                      decoration: const InputDecoration(
                        labelText: 'Ancho real (cm)',
                      ),
                      validator: positive,
                    ),
                    TextFormField(
                      controller: height,
                      decoration: const InputDecoration(
                        labelText: 'Alto real (cm)',
                      ),
                      validator: positive,
                    ),
                  ],
                  if (error != null) Text(error!),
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
                        await Api.post('/api/compras/${widget.id}/receipts', {
                          'requestId': command,
                          'lines': [
                            {
                              'lineId': line['id'],
                              'quantity': int.parse(qty.text),
                              'location': location.text.trim(),
                              if (format?['kind'] == 'ALUMINIO')
                                'lengthM': double.parse(
                                  length.text.replaceAll(',', '.'),
                                ),
                              if (format?['kind'] == 'VIDRIO') ...{
                                'widthCm': double.parse(
                                  width.text.replaceAll(',', '.'),
                                ),
                                'heightCm': double.parse(
                                  height.text.replaceAll(',', '.'),
                                ),
                              },
                            },
                          ],
                        });
                        if (ctx.mounted) Navigator.pop(ctx, command);
                      } catch (e) {
                        if (ctx.mounted) {
                          set(() {
                            busy = false;
                            error = '$e';
                          });
                        }
                      }
                    },
              child: const Text('Registrar y aplicar'),
            ),
          ],
        ),
      ),
    );
    if (receipt != null && mounted) await _apply(receipt);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle de compra')),
    body: FutureBuilder<dynamic>(
      future: _future,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final p = s.data;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${p['supplier_name']} / ${p['state']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (final l in p['lines'])
              Card(
                child: ListTile(
                  title: Text('${l['product_code']} - ${l['product_name']}'),
                  subtitle: Text(
                    'Recibido ${l['received']} de ${l['quantity']}${l.containsKey('unit_cost') ? ' / USD ${l['unit_cost'] ?? 'sin costo'}' : ''}',
                  ),
                  trailing:
                      widget.permisos.usuario.can('STOCK_RECEIVE') &&
                          l['received'] < l['quantity']
                      ? TextButton(
                          onPressed: _busy
                              ? null
                              : () => _receive(Map<String, dynamic>.from(l)),
                          child: const Text('Recibir'),
                        )
                      : null,
                ),
              ),
            const Divider(),
            const Text('Recepciones registradas'),
            for (final r in p['receipts'])
              ListTile(
                title: Text('${r['state']}'),
                subtitle: Text('${r['created_at']}'),
                trailing:
                    widget.permisos.usuario.can('STOCK_RECEIVE') &&
                        r['state'] != 'APLICADO'
                    ? TextButton(
                        onPressed: _busy ? null : () => _apply('${r['id']}'),
                        child: const Text('Reintentar aplicacion'),
                      )
                    : null,
              ),
          ],
        );
      },
    ),
  );
}
