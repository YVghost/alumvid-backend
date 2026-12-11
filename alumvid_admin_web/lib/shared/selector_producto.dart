import 'package:flutter/material.dart';
import '../services/api_negocio.dart';

Future<Map<String, dynamic>?> seleccionarProducto(BuildContext context) =>
    showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _ProductoDialog(),
    );

class _ProductoDialog extends StatefulWidget {
  const _ProductoDialog();
  @override
  State<_ProductoDialog> createState() => _ProductoDialogState();
}

class _ProductoDialogState extends State<_ProductoDialog> {
  final _q = TextEditingController();
  int _page = 0;
  late Future<dynamic> _future;
  void _load() {
    _future = Api.get('/api/products', {
      'q': _q.text.trim(),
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
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Seleccionar producto o variante'),
    content: SizedBox(
      width: 650,
      height: 460,
      child: Column(
        children: [
          TextField(
            controller: _q,
            decoration: InputDecoration(
              labelText: 'Nombre o codigo',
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
          Expanded(
            child: FutureBuilder<dynamic>(
              future: _future,
              builder: (c, s) {
                if (s.hasError) {
                  return Center(child: Text('No se pudo buscar: ${s.error}'));
                }
                if (!s.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final d = s.data as Map, rows = d['items'] as List;
                return Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (c, i) {
                          final p = Map<String, dynamic>.from(rows[i] as Map);
                          return ListTile(
                            title: Text('${p['code']} - ${p['name']}'),
                            subtitle: Text(
                              'Existencia: ${p['stock']} ${p['unit']}',
                            ),
                            onTap: () => Navigator.pop(context, p),
                          );
                        },
                      ),
                    ),
                    if (rows.isEmpty)
                      const Text('Sin productos para la busqueda'),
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
                        Text('${_page + 1}'),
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
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  );
}
