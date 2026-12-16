import '../../shared/adaptable.dart';
import '../../shared/ui.dart' show fmtNum, aNum;
import '../inventario/inventario_modulo.dart' show categoriasProducto;
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import '../../services/api_negocio.dart';
import '../../services/api_service.dart';
import '../../models/producto.dart';
import '../../shared/permisos.dart';
import '../../shared/selector_producto.dart';
import '../inventario/producto_detalle.dart';
import '../inventario/producto_form.dart';

class CatalogoModulo extends StatefulWidget {
  const CatalogoModulo({super.key, required this.permisos});
  final Permisos permisos;
  @override
  State<CatalogoModulo> createState() => _CatalogoModuloState();
}

class _CatalogoModuloState extends State<CatalogoModulo> {
  late Future<dynamic> _future;
  final _search = TextEditingController();
  int _page = 0;
  bool _cards = true, _low = false;
  String _category = '', _state = 'ACTIVO';
  final _thumbnails = <String, Future<Uint8List?>>{};
  void _load() {
    _future = Api.get('/api/inventario/masters', {
      'q': _search.text,
      'category': _category,
      'state': _state,
      'lowStock': '$_low',
      'page': '$_page',
      'size': '25',
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openMaster(dynamic r, {bool manage = false}) async {
    try {
      Widget page = _MasterDetail(id: '${r['id']}', permisos: widget.permisos);
      if (!manage && r['variants'] == 1) {
        final master =
            await Api.get('/api/inventario/masters/${r['id']}') as Map;
        final variants = master['variants'] as List;
        if (variants.length == 1) {
          final product = Producto.fromJson(
            Map<String, dynamic>.from(
              await Api.get('/api/products/${variants.first['id']}'),
            ),
          );
          page = ProductoDetalle(producto: product, permisos: widget.permisos);
        }
      }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      if (mounted) setState(_load);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<Uint8List?> _thumb(String id) => _thumbnails.putIfAbsent(id, () async {
    try {
      final host = await ApiService.getBaseHost();
      final response = await ApiService.client.get(
        Uri.parse('$host/api/inventario/masters/$id/photo?thumbnail=true'),
      );
      return response.statusCode == 200 ? response.bodyBytes : null;
    } catch (_) {
      return null;
    }
  });
  Widget _image(dynamic r) => r['has_photo'] != true
      ? const Icon(Icons.category_outlined, size: 56)
      : FutureBuilder<Uint8List?>(
          future: _thumb('${r['id']}'),
          builder: (context, s) => s.data == null
              ? const Icon(Icons.image_outlined, size: 56)
              : Image.memory(s.data!, fit: BoxFit.contain),
        );
  Future<void> _new() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProductoForm()),
    );
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: barraModulo(
      context,
      titulo: 'Productos y existencias',
      actions: [
        IconButton(
          tooltip: _cards ? 'Vista de tabla' : 'Vista de tarjetas',
          onPressed: () => setState(() => _cards = !_cards),
          icon: Icon(
            _cards ? Icons.table_rows_outlined : Icons.grid_view_outlined,
          ),
        ),
      ],
    ),
    floatingActionButton: widget.permisos.usuario.can('CATALOG_CREATE')
        ? FloatingActionButton.extended(
            onPressed: _new,
            icon: const Icon(Icons.add),
            label: const Text('Nuevo producto'),
          )
        : null,
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _search,
            maxLength: 150,
            decoration: InputDecoration(
              labelText: 'Buscar SKU o nombre',
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _page = 0;
                    _load();
                  });
                },
                icon: const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) {
              setState(() {
                _page = 0;
                _load();
              });
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _category,
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Todas las categorias'),
                    ),
                    for (final c in categoriasProducto)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _category = v ?? '';
                      _page = 0;
                      _load();
                    });
                  },
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _state,
                  items: [
                    for (final v in ['TODOS', 'ACTIVO', 'INACTIVO'])
                      DropdownMenuItem(value: v, child: Text(v)),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _state = v!;
                      _page = 0;
                      _load();
                    });
                  },
                ),
              ),
              FilterChip(
                label: const Text('Stock bajo'),
                selected: _low,
                onSelected: (v) {
                  setState(() {
                    _low = v;
                    _page = 0;
                    _load();
                  });
                },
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
              final rows = s.data['items'] as List;
              return ListView(
                children: [
                  if (rows.isEmpty)
                    const ListTile(
                      title: Text('No hay productos con estos filtros'),
                    ),
                  if (_cards)
                    LayoutBuilder(
                      builder: (context, c) => Wrap(
                        children: [
                          for (final r in rows)
                            SizedBox(
                              width: c.maxWidth < 440
                                  ? c.maxWidth
                                  : c.maxWidth / (c.maxWidth / 220).floor(),
                              height: 292,
                              child: Card(
                                child: InkWell(
                                  onTap: () => _openMaster(r),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              _image(r),
                                              Positioned(
                                                top: 0,
                                                right: 0,
                                                child: IconButton(
                                                  tooltip:
                                                      'Ficha, variantes y foto',
                                                  icon: const Icon(
                                                    Icons.more_horiz,
                                                  ),
                                                  onPressed: () => _openMaster(
                                                    r,
                                                    manage: true,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          '${r['name']}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                        Text(
                                          'Existencia: ${fmtNum(aNum(r['stock']))} unid.',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: r['low_stock'] == true
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.error
                                                : Theme.of(
                                                    context,
                                                  ).colorScheme.primary,
                                          ),
                                        ),
                                        if (r['low_stock'] == true)
                                          const Text(
                                            'Stock bajo',
                                            style: TextStyle(fontSize: 12),
                                          ),
                                        Text(
                                          '${r['sku']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          '${r['category']} / ${r['variants']} variantes',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('Foto')),
                          DataColumn(label: Text('SKU')),
                          DataColumn(label: Text('Producto')),
                          DataColumn(label: Text('Categoria')),
                          DataColumn(label: Text('Existencia')),
                          DataColumn(label: Text('Variantes')),
                        ],
                        rows: [
                          for (final r in rows)
                            DataRow(
                              onSelectChanged: (_) => _openMaster(r),
                              cells: [
                                DataCell(
                                  SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: _image(r),
                                  ),
                                ),
                                DataCell(Text('${r['sku']}')),
                                DataCell(
                                  SizedBox(
                                    width: 220,
                                    child: Text(
                                      '${r['name']}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                DataCell(Text('${r['category']}')),
                                DataCell(
                                  Text('${fmtNum(aNum(r['stock']))} unid.'),
                                ),
                                DataCell(Text('${r['variants']}')),
                              ],
                            ),
                        ],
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

class _MasterDetail extends StatefulWidget {
  const _MasterDetail({required this.id, required this.permisos});
  final String id;
  final Permisos permisos;
  @override
  State<_MasterDetail> createState() => _MasterDetailState();
}

class _MasterDetailState extends State<_MasterDetail> {
  late Future<dynamic> _future;
  Uint8List? _photo;
  bool _busy = false;
  void _load() {
    _future = Api.get('/api/inventario/masters/${widget.id}');
    _photo = null;
    _loadPhoto();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _loadPhoto() async {
    try {
      final host = await ApiService.getBaseHost();
      final r = await ApiService.client.get(
        Uri.parse('$host/api/inventario/masters/${widget.id}/photo'),
      );
      if (r.statusCode == 200 && mounted) setState(() => _photo = r.bodyBytes);
    } catch (_) {}
  }

  Future<void> _photoFrom(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 3 * 1024 * 1024) {
        throw StateError('La imagen supera 3 MB');
      }
      final host = await ApiService.getBaseHost();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$host/api/inventario/masters/${widget.id}/photo'),
      );
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: picked.name),
      );
      final result = await ApiService.client.send(request);
      final text = await result.stream.bytesToString();
      if (result.statusCode != 200) {
        throw StateError(
          (jsonDecode(text) as Map)['message'] ?? 'No se pudo guardar',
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
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link() async {
    final product = await seleccionarProducto(context);
    if (product == null) return;
    try {
      await Api.post('/api/inventario/masters/${widget.id}/variants', {
        'productId': product['id'],
      });
      if (mounted) setState(_load);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _open(String id) async {
    try {
      final product = Producto.fromJson(
        Map<String, dynamic>.from(await Api.get('/api/products/$id')),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ProductoDetalle(producto: product, permisos: widget.permisos),
        ),
      );
      if (mounted) setState(_load);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Maestro y variantes')),
    body: FutureBuilder<dynamic>(
      future: _future,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final m = s.data;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${m['sku']} - ${m['name']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_photo != null)
              SizedBox(
                height: 220,
                child: Image.memory(_photo!, fit: BoxFit.contain),
              ),
            if (widget.permisos.usuario.can('PRODUCT_PHOTO_WRITE'))
              Wrap(
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _photoFrom(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Galeria'),
                  ),
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _photoFrom(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camara'),
                  ),
                ],
              ),
            if (widget.permisos.usuario.can('VARIANTS_MANAGE'))
              TextButton.icon(
                onPressed: _link,
                icon: const Icon(Icons.link),
                label: const Text(
                  'Vincular referencia existente como variante',
                ),
              ),
            if (widget.permisos.usuario.can('CATALOG_CREATE'))
              TextButton.icon(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProductoForm()),
                  );
                  if (mounted) setState(_load);
                },
                icon: const Icon(Icons.add),
                label: const Text('Crear referencia y luego vincularla'),
              ),
            const Divider(),
            for (final v in m['variants'])
              Card(
                child: ListTile(
                  title: Text('${v['code']} - ${v['name']}'),
                  subtitle: Text(
                    '${v['kind'] == 'ALUMINIO'
                        ? '${v['full_length_m']} m'
                        : v['kind'] == 'VIDRIO'
                        ? '${v['full_width_cm']} x ${v['full_height_cm']} cm'
                        : 'Formato sin definir / revisar'} / ${v['stock']} ${v['unit']}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open('${v['id']}'),
                ),
              ),
          ],
        );
      },
    ),
  );
}
