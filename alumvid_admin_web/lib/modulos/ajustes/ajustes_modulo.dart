import '../../shared/adaptable.dart';
import 'package:flutter/material.dart';
import '../../services/api_negocio.dart';
import '../../shared/permisos.dart';
import '../../shared/selector_producto.dart';

class AjustesModulo extends StatefulWidget {
  const AjustesModulo({super.key, required this.permisos});
  final Permisos permisos;
  @override
  State<AjustesModulo> createState() => _AjustesModuloState();
}

class _AjustesModuloState extends State<AjustesModulo> {
  String _state = 'PENDIENTE';
  int _page = 0;
  late Future<dynamic> _future;
  bool _working = false;
  bool get _admin => widget.permisos.usuario.can('STOCK_ADJUST');
  bool get _allowed =>
      _admin || widget.permisos.usuario.can('STOCK_ADJUST_REQUEST');
  void _load() {
    _future = Api.get('/api/ajustes/requests', {
      'state': _state,
      'page': '$_page',
      'size': '25',
    });
  }

  @override
  void initState() {
    super.initState();
    if (_allowed) _load();
  }

  Future<void> _new() async {
    final count = TextEditingController(),
        quantity = TextEditingController(text: '1'),
        length = TextEditingController(),
        width = TextEditingController(),
        height = TextEditingController(),
        location = TextEditingController(),
        reason = TextEditingController(),
        piece = TextEditingController();
    final requestId = Api.nuevoId(), form = GlobalKey<FormState>();
    Map<String, dynamic>? product, format;
    String kind = 'CONTEO_GENERAL';
    bool busy = false;
    String? error;
    String? positive(String? v) {
      final n = double.tryParse((v ?? '').replaceAll(',', '.'));
      return n == null || n <= 0 ? 'Indica una medida mayor que cero' : null;
    }

    final changed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Solicitar ajuste de inventario'),
          content: SizedBox(
            width: 570,
            child: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'La solicitud no cambia existencias. Un administrador revisara el motivo antes de aplicar cualquier cambio.',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final p = await seleccionarProducto(ctx);
                              if (p == null || !ctx.mounted) return;
                              set(() {
                                product = p;
                                format = null;
                                kind = p['piecesManaged'] == true
                                    ? 'PIEZA_ENCONTRADA'
                                    : 'CONTEO_GENERAL';
                                error = null;
                              });
                              if (p['piecesManaged'] == true) {
                                set(() => busy = true);
                                try {
                                  final f =
                                      await Api.get(
                                            '/api/retazos/products/${p['id']}/summary',
                                          )
                                          as Map;
                                  if (ctx.mounted) {
                                    set(
                                      () =>
                                          format = Map<String, dynamic>.from(f),
                                    );
                                  }
                                } catch (e) {
                                  if (ctx.mounted) set(() => error = '$e');
                                } finally {
                                  if (ctx.mounted) set(() => busy = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.search),
                      label: Text(
                        product == null
                            ? 'Seleccionar producto'
                            : '${product!['code']} - ${product!['name']}',
                      ),
                    ),
                    if (product != null)
                      Text(
                        'Existencia actual: ${product!['stock']} ${product!['unit']}',
                      ),
                    if (product?['piecesManaged'] == true) ...[
                      DropdownButtonFormField<String>(
                        initialValue: kind,
                        key: ValueKey('${product?['id']}:$kind'),
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                            value: 'PIEZA_ENCONTRADA',
                            child: Text('Piezas encontradas en conteo'),
                          ),
                          DropdownMenuItem(
                            value: 'DESCARTE_PIEZA',
                            child: Text('Descarte justificado de una pieza'),
                          ),
                        ],
                        onChanged: busy ? null : (v) => set(() => kind = v!),
                        decoration: const InputDecoration(
                          labelText: 'Tipo de solicitud',
                        ),
                      ),
                      if (kind == 'PIEZA_ENCONTRADA') ...[
                        TextFormField(
                          controller: quantity,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Cantidad de piezas (1-200) *',
                          ),
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            return n == null || n < 1 || n > 200
                                ? 'Ingresa un entero entre 1 y 200'
                                : null;
                          },
                        ),
                        if (format?['kind'] == 'ALUMINIO')
                          TextFormField(
                            controller: length,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            validator: positive,
                            decoration: const InputDecoration(
                              labelText: 'Largo real en metros *',
                            ),
                          ),
                        if (format?['kind'] == 'VIDRIO') ...[
                          TextFormField(
                            controller: width,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            validator: positive,
                            decoration: const InputDecoration(
                              labelText: 'Ancho real en cm *',
                            ),
                          ),
                          TextFormField(
                            controller: height,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            validator: positive,
                            decoration: const InputDecoration(
                              labelText: 'Alto real en cm *',
                            ),
                          ),
                        ],
                        TextFormField(
                          controller: location,
                          maxLength: 100,
                          decoration: const InputDecoration(
                            labelText: 'Espacio donde se encontro el material',
                          ),
                        ),
                      ] else
                        TextFormField(
                          controller: piece,
                          decoration: const InputDecoration(
                            labelText: 'ID de la pieza fisica *',
                            helperText:
                                'Disponible en la ficha de la pieza; no se cambia el saldo agregado',
                          ),
                          validator: (v) =>
                              RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(v ?? '')
                              ? null
                              : 'Copia el ID desde la ficha de la pieza',
                        ),
                    ] else if (product != null)
                      TextFormField(
                        controller: count,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Conteo fisico total de articulos *',
                        ),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          return n == null || n < 0
                              ? 'Ingresa un entero mayor o igual a cero'
                              : null;
                        },
                      ),
                    TextFormField(
                      controller: reason,
                      maxLength: 500,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Justificacion *',
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Explica por que se necesita el ajuste'
                          : null,
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (product == null) {
                        set(() => error = 'Selecciona el producto');
                        return;
                      }
                      if (!form.currentState!.validate()) return;
                      if (product!['piecesManaged'] == true && format == null) {
                        set(
                          () =>
                              error = 'Primero verifica el formato de la pieza',
                        );
                        return;
                      }
                      set(() => busy = true);
                      try {
                        final body = <String, dynamic>{
                          'requestId': requestId,
                          'productId': product!['id'],
                          'kind': kind,
                          'reason': reason.text.trim(),
                          'location': location.text.trim(),
                        };
                        if (kind == 'CONTEO_GENERAL') {
                          body['targetQuantity'] = int.parse(count.text);
                        }
                        if (kind == 'DESCARTE_PIEZA') {
                          body['pieceId'] = piece.text.trim();
                        }
                        if (kind == 'PIEZA_ENCONTRADA') {
                          body['quantity'] = int.parse(quantity.text);
                          if (format!['kind'] == 'ALUMINIO') {
                            body['lengthM'] = length.text.replaceAll(',', '.');
                          } else {
                            body['widthCm'] = width.text.replaceAll(',', '.');
                            body['heightCm'] = height.text.replaceAll(',', '.');
                          }
                        }
                        await Api.post('/api/ajustes/requests', body);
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
              child: Text(busy ? 'Enviando...' : 'Enviar a revision'),
            ),
          ],
        ),
      ),
    );
    for (final c in [
      count,
      quantity,
      length,
      width,
      height,
      location,
      reason,
      piece,
    ]) {
      c.dispose();
    }
    if (changed == true && mounted) setState(_load);
  }

  Future<void> _action(Map row, String action) async {
    String? reason;
    if (action != 'apply') {
      final ctrl = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            action == 'approve'
                ? 'Aprobar y aplicar ajuste'
                : 'Rechazar solicitud',
          ),
          content: TextField(
            controller: ctrl,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Motivo de la decision *',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isNotEmpty) {
                  Navigator.pop(c, ctrl.text.trim());
                }
              },
              child: const Text('Confirmar'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (reason == null || !mounted) return;
    }
    setState(() => _working = true);
    try {
      Map? result;
      if (action == 'apply') {
        result =
            await Api.post('/api/ajustes/requests/${row['id']}/apply', {})
                as Map;
      } else {
        await Api.post('/api/ajustes/requests/${row['id']}/$action', {
          'reason': reason,
        });
        if (action == 'approve') {
          result =
              await Api.post('/api/ajustes/requests/${row['id']}/apply', {})
                  as Map;
        }
      }
      if (mounted && result?['last_error'] != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Aprobado, pendiente de aplicacion: ${result!['last_error']}',
            ),
          ),
        );
      }
      if (mounted) setState(_load);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_allowed) return const Center(child: Text('Sin acceso a ajustes'));
    return Scaffold(
      appBar: barraModulo(
        context,
        titulo: 'Solicitudes de ajuste',
        actions: [
          IconButton(
            onPressed: _working
                ? null
                : () {
                    setState(_load);
                  },
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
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
              children: [
                for (final state in [
                  'PENDIENTE',
                  'APROBADO',
                  'RECHAZADO',
                  'APLICADO',
                  '',
                ])
                  ChoiceChip(
                    label: Text(
                      state.isEmpty
                          ? 'Todos'
                          : state == 'APROBADO'
                          ? 'Aprobados por aplicar'
                          : state,
                    ),
                    selected: _state == state,
                    onSelected: _working
                        ? null
                        : (_) {
                            setState(() {
                              _state = state;
                              _page = 0;
                              _load();
                            });
                          },
                  ),
                FilledButton.icon(
                  onPressed: _working ? null : _new,
                  icon: const Icon(Icons.add),
                  label: const Text('Solicitar ajuste'),
                ),
              ],
            ),
          ),
          if (_working) const LinearProgressIndicator(),
          Expanded(
            child: FutureBuilder<dynamic>(
              future: _future,
              builder: (c, s) {
                if (s.hasError) {
                  return Center(child: Text('No se pudo cargar: ${s.error}'));
                }
                if (!s.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final d = s.data as Map, rows = d['items'] as List;
                return Column(
                  children: [
                    Expanded(
                      child: rows.isEmpty
                          ? const Center(
                              child: Text('Sin solicitudes en este estado'),
                            )
                          : ListView(
                              children: rows.map((raw) {
                                final row = raw as Map;
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 6,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${row['product_code']} - ${row['product_name']}',
                                          style: Theme.of(
                                            c,
                                          ).textTheme.titleMedium,
                                        ),
                                        Text(
                                          '${row['kind']} | ${row['state']}',
                                        ),
                                        Text('${row['reason']}'),
                                        Text(
                                          'Solicitado por ${row['requester_name']}',
                                        ),
                                        if (row['decision_reason'] != null)
                                          Text(
                                            'Decision: ${row['decision_reason']}',
                                          ),
                                        if (row['last_error'] != null)
                                          Text(
                                            'Aplicacion pendiente: ${row['last_error']}',
                                          ),
                                        if (_admin &&
                                            row['state'] == 'PENDIENTE')
                                          Wrap(
                                            spacing: 8,
                                            children: [
                                              FilledButton(
                                                onPressed: _working
                                                    ? null
                                                    : () => _action(
                                                        row,
                                                        'approve',
                                                      ),
                                                child: const Text(
                                                  'Aprobar y aplicar',
                                                ),
                                              ),
                                              OutlinedButton(
                                                onPressed: _working
                                                    ? null
                                                    : () => _action(
                                                        row,
                                                        'reject',
                                                      ),
                                                child: const Text('Rechazar'),
                                              ),
                                            ],
                                          ),
                                        if (_admin &&
                                            row['state'] == 'APROBADO')
                                          FilledButton(
                                            onPressed: _working
                                                ? null
                                                : () => _action(row, 'apply'),
                                            child: const Text(
                                              'Reintentar aplicacion',
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _page > 0
                              ? () {
                                  setState(() {
                                    _page--;
                                    _load();
                                  });
                                }
                              : null,
                          child: const Text('Anterior'),
                        ),
                        TextButton(
                          onPressed: (_page + 1) * 25 < (d['total'] as num)
                              ? () {
                                  setState(() {
                                    _page++;
                                    _load();
                                  });
                                }
                              : null,
                          child: const Text('Siguiente'),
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
}
