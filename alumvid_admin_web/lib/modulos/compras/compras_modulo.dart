import '../../shared/adaptable.dart';
import '../proveedores/proveedores_modulo.dart' show mostrarFormularioProveedor;
import 'package:flutter/material.dart';
import '../../services/api_negocio.dart';
import '../../shared/permisos.dart';
import '../../shared/selector_producto.dart';
import '../../shared/tema.dart';
import '../../shared/ui.dart';

/// Estados de compra y de recepción en lenguaje del negocio.
String estadoCompra(String s) => switch (s) {
  'PENDIENTE' => 'Por recibir',
  'PARCIAL' => 'Recibida en parte',
  'RECIBIDA' => 'Recibida',
  'APLICADO' => 'Aplicada al inventario',
  _ => humanizar(s),
};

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
      String? supplier, error, purchaseId, supplierError, linesError;
      bool busy = false;
      final lines = <Map<String, dynamic>>[];
      final command = Api.nuevoId();
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: const Text('Nueva compra'),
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
                      onChanged: (v) => set(() {
                        supplier = v;
                        supplierError = null;
                      }),
                      decoration: InputDecoration(
                        labelText: 'Proveedor *',
                        errorText: supplierError,
                      ),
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
                                  supplierError = null;
                                });
                              },
                      ),
                    TextField(
                      controller: reference,
                      maxLength: 150,
                      decoration: const InputDecoration(
                        labelText: 'N.º de comprobante o referencia',
                      ),
                    ),
                    TextField(
                      controller: notes,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Observaciones',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Productos *',
                        style: TextStyle(
                          color: linesError != null
                              ? AppColors.danger
                              : AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    for (final line in lines)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${line['name']}'),
                        subtitle: Text(
                          '${line['quantity']} unidades'
                          '${line['unitCost'] != null ? ' · ${fmtDinero(line['unitCost'] as num)} c/u' : ''}',
                        ),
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
                              String? qtyError, costError;
                              final added = await showDialog<bool>(
                                context: ctx,
                                builder: (sub) => StatefulBuilder(
                                  builder: (sub, setSub) => AlertDialog(
                                    title: Text('${product['name']}'),
                                    content: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextField(
                                          controller: qty,
                                          autofocus: true,
                                          keyboardType: TextInputType.number,
                                          decoration: InputDecoration(
                                            labelText:
                                                'Cantidad (piezas enteras) *',
                                            errorText: qtyError,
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
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Costo unitario USD (opcional)',
                                              errorText: costError,
                                            ),
                                          ),
                                      ],
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(sub),
                                        child: const Text('Cancelar'),
                                      ),
                                      FilledButton(
                                        onPressed: () {
                                          final n = int.tryParse(
                                            qty.text.trim(),
                                          );
                                          final c = cost.text.trim().isEmpty
                                              ? 0
                                              : double.tryParse(
                                                  cost.text.replaceAll(
                                                    ',',
                                                    '.',
                                                  ),
                                                );
                                          setSub(() {
                                            qtyError = n == null || n < 1
                                                ? 'Escribe un número entero mayor a 0'
                                                : null;
                                            costError = c == null || c < 0
                                                ? 'Escribe un valor válido, por ejemplo 12.50'
                                                : null;
                                          });
                                          if (qtyError == null &&
                                              costError == null) {
                                            Navigator.pop(sub, true);
                                          }
                                        },
                                        child: const Text('Agregar'),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              if (added == true && ctx.mounted) {
                                set(() {
                                  linesError = null;
                                  lines.add({
                                    'productId': product['id'],
                                    'name': product['name'],
                                    'quantity': int.parse(qty.text),
                                    if (cost.text.isNotEmpty)
                                      'unitCost': double.tryParse(
                                        cost.text.replaceAll(',', '.'),
                                      ),
                                  });
                                });
                              }
                            },
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar producto'),
                    ),
                    if (linesError != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          linesError!,
                          style: TextStyle(
                            color: AppColors.danger,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: TextStyle(color: AppColors.danger),
                        ),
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
                        set(() {
                          supplierError = supplier == null
                              ? 'Selecciona el proveedor'
                              : null;
                          linesError = lines.isEmpty
                              ? 'Agrega al menos un producto'
                              : null;
                          error = null;
                        });
                        if (supplierError != null || linesError != null) {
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
                              error = limpiarError(e);
                            });
                          }
                        }
                      },
                child: const Text('Guardar y recibir material'),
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
      if (mounted) avisoError(context, e);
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
    appBar: barraModulo(
      context,
      titulo: 'Recepciones e historial',
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: widget.permisos.usuario.can('PURCHASES_CREATE')
        ? FloatingActionButton.extended(
            onPressed: _new,
            icon: const Icon(Icons.add),
            label: const Text('Nueva compra'),
          )
        : null,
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
        final rows = s.data['items'] as List;
        final total = (s.data['total'] as num?) ?? rows.length;
        if (rows.isEmpty && _page == 0) {
          return const VistaVacia(
            icono: Icons.move_to_inbox_outlined,
            titulo: 'Aún no hay compras registradas',
            mensaje:
                'Registra una compra para ingresar material al inventario.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    title: Text(
                      'Compra N.º ${r['number']} · ${r['supplier_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      [
                        if ('${r['reference'] ?? ''}'.isNotEmpty)
                          'Ref. ${r['reference']}',
                        if (r['created_at'] != null)
                          fmtFecha(aFecha(r['created_at'])),
                      ].join(' · '),
                    ),
                    trailing: EstadoChip(
                      '${r['state']}',
                      texto: estadoCompra('${r['state']}'),
                    ),
                    onTap: () => _open('${r['id']}'),
                  ),
                ),
              ),
            if (total > 25)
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
                  Text('Página ${_page + 1} de ${(total / 25).ceil()}'),
                  IconButton(
                    onPressed: (_page + 1) * 25 >= total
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

/// Detalle de una compra con sus recepciones (lo abren también los avisos).
class CompraDetalle extends StatelessWidget {
  const CompraDetalle({super.key, required this.id, required this.permisos});
  final String id;
  final Permisos permisos;
  @override
  Widget build(BuildContext context) =>
      _PurchaseDetail(id: id, permisos: permisos);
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
      if (result['state'] == 'APLICADO') {
        avisoOk(context, 'Material ingresado al inventario');
      } else {
        avisoError(
          context,
          'La recepción quedó pendiente: ${pending.map((l) => l['last_error'] ?? 'sin confirmar').join('; ')}',
        );
      }
      setState(_load);
    } catch (e) {
      if (mounted) avisoError(context, e);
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
      if (mounted) avisoError(context, e);
      return;
    }
    if (!mounted) return;
    final command = Api.nuevoId();
    bool busy = false;
    String? error;
    String? positive(String? v) =>
        (double.tryParse((v ?? '').replaceAll(',', '.')) ?? 0) > 0
        ? null
        : 'Escribe una medida mayor a 0';
    final receipt = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Recibir material'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${line['product_name']} · faltan ${line['quantity'] - line['received']} por recibir',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: qty,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad recibida (máx. 200 por lote) *',
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 200
                          ? 'Escribe un número entero de 1 a 200'
                          : null;
                    },
                  ),
                  TextFormField(
                    controller: location,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Ubicación en bodega *',
                      hintText: 'Ej.: A1',
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'Indica dónde se guardará el material'
                        : null,
                  ),
                  if (format != null && format['kind'] == 'ALUMINIO')
                    TextFormField(
                      controller: length,
                      decoration: const InputDecoration(
                        labelText: 'Largo real (m) *',
                      ),
                      validator: positive,
                    ),
                  if (format != null && format['kind'] == 'VIDRIO') ...[
                    TextFormField(
                      controller: width,
                      decoration: const InputDecoration(
                        labelText: 'Ancho real (cm) *',
                      ),
                      validator: positive,
                    ),
                    TextFormField(
                      controller: height,
                      decoration: const InputDecoration(
                        labelText: 'Alto real (cm) *',
                      ),
                      validator: positive,
                    ),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error!,
                        style: TextStyle(color: AppColors.danger),
                      ),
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
                            error = limpiarError(e);
                          });
                        }
                      }
                    },
              child: const Text('Registrar ingreso'),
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
        if (s.hasError) {
          return VistaError(
            mensaje: limpiarError(s.error!),
            onReintentar: () => setState(_load),
          );
        }
        if (!s.hasData) return const CargandoLista(items: 3);
        final p = s.data;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p['supplier_name']}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if ('${p['reference'] ?? ''}'.isNotEmpty)
                        Text(
                          'Ref. ${p['reference']}',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                    ],
                  ),
                ),
                EstadoChip(
                  '${p['state']}',
                  texto: estadoCompra('${p['state']}'),
                ),
              ],
            ),
            const SeccionTitulo('Productos'),
            for (final l in p['lines'])
              Card(
                child: ListTile(
                  title: Text('${l['product_code']} · ${l['product_name']}'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: (l['quantity'] as num) > 0
                            ? ((l['received'] as num) / (l['quantity'] as num))
                                  .clamp(0, 1)
                                  .toDouble()
                            : 0,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(4),
                        color: AppColors.success,
                        backgroundColor: AppColors.cardHigh,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Recibido ${l['received']} de ${l['quantity']}'
                        '${l.containsKey('unit_cost') ? ' · ${l['unit_cost'] == null ? 'sin costo' : '${fmtDinero(aNum(l['unit_cost']))} c/u'}' : ''}',
                      ),
                    ],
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
            const SeccionTitulo('Ingresos registrados'),
            if ((p['receipts'] as List).isEmpty)
              Text(
                'Todavía no se ha recibido material de esta compra.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            for (final r in p['receipts'])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: EstadoChip(
                  '${r['state']}',
                  texto: estadoCompra('${r['state']}'),
                ),
                title: Text(fmtFecha(aFecha(r['created_at']))),
                trailing:
                    widget.permisos.usuario.can('STOCK_RECEIVE') &&
                        r['state'] != 'APLICADO'
                    ? TextButton(
                        onPressed: _busy ? null : () => _apply('${r['id']}'),
                        child: const Text('Reintentar ingreso'),
                      )
                    : null,
              ),
          ],
        );
      },
    ),
  );
}
