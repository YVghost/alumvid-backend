import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/user.dart';
import '../../services/api_service.dart';
import '../../services/api_negocio.dart';
import '../../shared/gateway_client.dart';
import 'save_report.dart';

typedef DashboardLoader =
    Future<Map<String, dynamic>> Function(Map<String, String> filters);

class DashboardsModulo extends StatefulWidget {
  const DashboardsModulo({super.key, required this.user, this.loader});
  final AppUser user;
  final DashboardLoader? loader;
  @override
  State<DashboardsModulo> createState() => _DashboardsModuloState();
}

class _DashboardsModuloState extends State<DashboardsModulo> {
  static const sections = {
    'general': 'General',
    'inventario': 'Inventario',
    'retazos': 'Retazos',
    'clientes': 'Clientes',
    'proveedores': 'Proveedores',
    'pedidos': 'Pedidos',
    'logistica': 'Logistica',
  };
  String _section = 'general',
      _category = '',
      _supplier = '',
      _space = '',
      _driver = '',
      _state = '';
  final _product = TextEditingController(), _client = TextEditingController();
  late DateTimeRange _range;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true, _exporting = false, _showAll = false;
  int _revision = 0;
  Timer? _timer;
  bool get _allowed => widget.user.isAdmin && widget.user.can('DASHBOARD_READ');
  DateTime get _today {
    final d = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    return DateTime(d.year, d.month, d.day);
  }

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  Map<String, String> get _query => {
    'from': _date(_range.start),
    'to': _date(_range.end),
    'category': _category,
    'q': _product.text.trim(),
    'supplier': _supplier,
    'space': _space,
    'client': _client.text.trim(),
    'driver': _driver,
    'state': _state,
  };
  @override
  void initState() {
    super.initState();
    final d = _today;
    _range = DateTimeRange(start: DateTime(d.year, d.month), end: d);
    if (_allowed) {
      _load();
      _timer = Timer.periodic(const Duration(seconds: 60), (_) {
        if (!_loading && !_exporting) _load();
      });
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _product.dispose();
    _client.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_allowed) return;
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = widget.loader != null
          ? await widget.loader!(_query)
          : Map<String, dynamic>.from(
              await Api.get('/api/pedidos/dashboards', _query) as Map,
            );
      if (mounted && revision == _revision) setState(() => _data = data);
    } catch (e) {
      if (mounted && revision == _revision) {
        setState(() {
          _error = '$e';
          _data = null;
        });
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _period(String name) async {
    final d = _today;
    DateTimeRange? r;
    if (name == 'Hoy') {
      r = DateTimeRange(start: d, end: d);
    } else if (name == 'Semana') {
      r = DateTimeRange(
        start: d.subtract(Duration(days: d.weekday - 1)),
        end: d,
      );
    } else if (name == 'Mes') {
      r = DateTimeRange(start: DateTime(d.year, d.month), end: d);
    } else {
      r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(d.year - 5),
        lastDate: d.add(const Duration(days: 365)),
        initialDateRange: _range,
      );
    }
    if (r != null && mounted) {
      setState(() => _range = r!);
      _load();
    }
  }

  String _value(Object? v) {
    if (v == null) return 'Sin datos';
    if (v is num) {
      if (v == v.roundToDouble()) return v.toInt().toString();
      return v.toStringAsFixed(2);
    }
    return '$v';
  }

  Future<void> _export(String format) async {
    setState(() => _exporting = true);
    try {
      final host = await ApiService.getBaseHost();
      final uri = Uri.parse(
        '$host/api/pedidos/dashboards/export/$format',
      ).replace(queryParameters: {..._query, 'section': _section});
      final response = await ApiService.client.get(uri);
      if (response.statusCode != 200) {
        throw StateError(httpMessage(response.statusCode));
      }
      if (response.bodyBytes.length > 20 * 1024 * 1024) {
        throw StateError('Reporte demasiado grande');
      }
      final result = await saveReport(
        response.bodyBytes,
        'AlumVid-$_section-${_date(_range.start)}-${_date(_range.end)}.$format',
        format == 'pdf'
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted && result != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _filter(
    String label,
    String value,
    List<dynamic> options,
    ValueChanged<String> changed, {
    bool ids = false,
  }) {
    final choices = <String, String>{
      '': 'Todos',
      for (final raw in options)
        (ids ? '${raw['id']}' : '${raw['label']}'): '${raw['label']}',
    };
    if (value.isNotEmpty && !choices.containsKey(value)) {
      choices[value] = value;
    }
    return SizedBox(
      width: 210,
      child: DropdownButtonFormField<String>(
        initialValue: choices.containsKey(value) ? value : '',
        key: ValueKey('$label:$value'),
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: choices.entries
            .map(
              (e) => DropdownMenuItem(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: _loading
            ? null
            : (v) {
                setState(() => changed(v ?? ''));
                _load();
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_allowed) {
      return const Center(
        child: Text('Dashboards exclusivos de administradores'),
      );
    }
    final theme = Theme.of(context), color = theme.colorScheme;
    final sectionsData = (_data?['sections'] as Map?) ?? {};
    final body = Map<String, dynamic>.from(
      (sectionsData[_section] as Map?) ?? {},
    );
    final allMetrics = (body['metrics'] as List?) ?? [];
    final metrics = _showAll ? allMetrics : allMetrics.take(4).toList();
    final charts = Map<String, dynamic>.from((body['charts'] as Map?) ?? {});
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 20,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Centro de control',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Indicadores del negocio, inventario y operaciones',
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: 'Actualizar indicadores',
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh),
                    ),
                    OutlinedButton.icon(
                      onPressed: _exporting || _data == null || _loading
                          ? null
                          : () => _export('xlsx'),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: const Text('Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _exporting || _data == null || _loading
                          ? null
                          : () => _export('pdf'),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Áreas del negocio',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const Text(
              'Elige qu? área quieres revisar. Los filtros se ajustan por separado.',
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: sections.entries
                  .map(
                    (e) => SizedBox(
                      width: 155,
                      child: Card(
                        color: _section == e.key
                            ? color.primaryContainer
                            : color.surfaceContainerLow,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() {
                              _section = e.key;
                              _showAll = false;
                              _state = '';
                              if (![
                                'clientes',
                                'pedidos',
                                'logistica',
                              ].contains(e.key)) {
                                _client.clear();
                              }
                              if (e.key != 'logistica') {
                                _driver = '';
                              }
                            });
                            if (_data != null) _load();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  switch (e.key) {
                                    'inventario' => Icons.inventory_2_outlined,
                                    'retazos' => Icons.content_cut_outlined,
                                    'clientes' => Icons.people_outline,
                                    'proveedores' => Icons.storefront_outlined,
                                    'pedidos' => Icons.receipt_long_outlined,
                                    'logistica' =>
                                      Icons.local_shipping_outlined,
                                    _ => Icons.space_dashboard_outlined,
                                  },
                                  color: _section == e.key
                                      ? color.primary
                                      : color.onSurfaceVariant,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  e.value,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _section == e.key
                                      ? 'Viendo esta área'
                                      : 'Ver indicadores',
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            ),
            const SizedBox(height: 16),
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.tune),
                title: const Text('Filtros y período'),
                subtitle: Text(
                  '${_date(_range.start)} al ${_date(_range.end)}',
                ),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final p in [
                                'Hoy',
                                'Semana',
                                'Mes',
                                'Personalizado',
                              ])
                                OutlinedButton(
                                  onPressed: _loading ? null : () => _period(p),
                                  child: Text(p),
                                ),
                              Text(
                                '${_date(_range.start)} al ${_date(_range.end)} | Ecuador',
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _filter(
                                'Categoria',
                                _category,
                                (_data?['categories'] as List?) ?? [],
                                (v) => _category = v,
                              ),
                              _filter(
                                'Proveedor',
                                _supplier,
                                (_data?['suppliers'] as List?) ?? [],
                                (v) => _supplier = v,
                              ),
                              _filter(
                                'Espacio',
                                _space,
                                (_data?['spaces'] as List?) ?? [],
                                (v) => _space = v,
                              ),
                              SizedBox(
                                width: 230,
                                child: TextField(
                                  controller: _product,
                                  onSubmitted: (_) => _load(),
                                  decoration: const InputDecoration(
                                    labelText: 'Producto o codigo',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              if ([
                                'clientes',
                                'pedidos',
                                'logistica',
                              ].contains(_section))
                                SizedBox(
                                  width: 210,
                                  child: TextField(
                                    controller: _client,
                                    onSubmitted: (_) => _load(),
                                    decoration: const InputDecoration(
                                      labelText: 'Nombre de cliente',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              if (_section == 'logistica')
                                _filter(
                                  'Chofer',
                                  _driver,
                                  (_data?['drivers'] as List?) ?? [],
                                  (v) => _driver = v,
                                  ids: true,
                                ),
                              if (['pedidos', 'logistica'].contains(_section))
                                _filter(
                                  'Estado',
                                  _state,
                                  (_section == 'logistica'
                                          ? [
                                              'PENDIENTE',
                                              'EN_CURSO',
                                              'COMPLETADA',
                                              'CANCELADA',
                                            ]
                                          : [
                                              'BORRADOR',
                                              'PENDIENTE_MATERIAL',
                                              'POR_PREPARAR',
                                              'EN_PREPARACION',
                                              'RESERVADO',
                                              'PARCIAL',
                                              'LISTO',
                                              'EN_REPARTO',
                                              'ENTREGADO',
                                              'CANCELADO',
                                              'VENCIDO',
                                              'RETRASADO',
                                            ])
                                      .map((v) => {'label': v})
                                      .toList(),
                                  (v) => _state = v,
                                ),
                              FilledButton(
                                onPressed: _loading ? null : _load,
                                child: const Text('Aplicar filtros'),
                              ),
                              TextButton(
                                onPressed: _loading
                                    ? null
                                    : () {
                                        setState(() {
                                          _category = _supplier = _space =
                                              _driver = _state = '';
                                          _product.clear();
                                          _client.clear();
                                        });
                                        _load();
                                      },
                                child: const Text('Limpiar'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Periodo para eventos e historicos. Existencias y estados activos reflejan la situacion actual. Los filtros de cliente y chofer se aplican a sus operaciones.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_error != null)
              Card(
                color: color.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('No se pudieron actualizar los indicadores'),
                      Text(_error!),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            if (!_loading && _data != null) ...[
              const SizedBox(height: 18),
              Text(
                '${sections[_section]} · resumen',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) {
                  final width = c.maxWidth;
                  final columns = width >= 1100
                      ? 3
                      : width >= 600
                      ? 2
                      : 1;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: metrics.map((raw) {
                      final m = Map<String, dynamic>.from(raw as Map);
                      return SizedBox(
                        width: (width - 12 * (columns - 1)) / columns,
                        child: Card(
                          color: color.secondaryContainer.withValues(
                            alpha: .38,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _metric(m),
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${m['label']}',
                                          style: theme.textTheme.titleSmall,
                                        ),
                                      ),
                                      const Icon(Icons.info_outline, size: 18),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _value(m['value']),
                                    style: theme.textTheme.headlineLarge
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: color.primary,
                                        ),
                                  ),
                                  Text(
                                    '${m['unit']}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  if (m['value'] == null)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 6),
                                      child: Text('Informacion insuficiente'),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, c) {
                  final width = c.maxWidth;
                  final columns = width >= 1000 ? 2 : 1;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children:
                        (_showAll ? charts.entries : charts.entries.take(2))
                            .map(
                              (e) => SizedBox(
                                width: (width - 16 * (columns - 1)) / columns,
                                child: _chart(
                                  e.key,
                                  (e.value as List)
                                      .map(
                                        (r) =>
                                            Map<String, dynamic>.from(r as Map),
                                      )
                                      .toList(),
                                ),
                              ),
                            )
                            .toList(),
                  );
                },
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showAll = !_showAll),
                icon: Icon(_showAll ? Icons.unfold_less : Icons.unfold_more),
                label: Text(
                  _showAll
                      ? 'Volver al resumen'
                      : 'Ver todos los indicadores y gráficos',
                ),
              ),
              const SizedBox(height: 20),
              Card(
                child: ExpansionTile(
                  title: const Text('Como interpretar estos indicadores'),
                  initiallyExpanded: false,
                  children: [
                    for (final note in (body['notes'] as List?) ?? [])
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text('$note', style: theme.textTheme.bodySmall),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Actualizado: ${_data!['generatedAt']} UTC | Refresco cada 60 s',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chart(String title, List<Map<String, dynamic>> rows) {
    final theme = Theme.of(context);
    final valid = rows.map((r) => (r['value'] as num?)?.toDouble() ?? 0);
    final maximum = valid.fold<double>(0, (a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title.toLowerCase().contains('estado')
                  ? 'Distribución por estado · cantidades registradas'
                  : 'Comparación por categoría · cada barra conserva su unidad',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            if (title.toLowerCase().contains('estado') && maximum > 0)
              Center(
                child: SizedBox(
                  width: 170,
                  height: 170,
                  child: CustomPaint(
                    painter: _DonutPainter(
                      rows
                          .map((r) => (r['value'] as num?)?.toDouble() ?? 0)
                          .toList(),
                    ),
                  ),
                ),
              ),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  'Sin datos para el periodo y filtros seleccionados',
                ),
              ),
            for (final r in rows.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${r['label']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            r.containsKey('used')
                                ? 'Usado ${_value(r['used'])} | Merma ${_value(r['waste'])}'
                                : _value(r['value']),
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    if (r['value'] is num &&
                        !title.contains('magnitud') &&
                        !title.contains('unidad')) ...[
                      const SizedBox(height: 6),
                      Semantics(
                        label: '${r['label']}: ${r['value']}',
                        child: LinearProgressIndicator(
                          value: maximum > 0
                              ? ((r['value'] as num).toDouble() / maximum)
                                    .clamp(0, 1)
                              : 0,
                          color:
                              _chartColors[rows.indexOf(r) %
                                  _chartColors.length],
                          minHeight: 14,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                    if (r.containsKey('used'))
                      Text(
                        ((r['used'] as num).toDouble() +
                                    (r['waste'] as num).toDouble()) >
                                0
                            ? 'Merma: ${(((r['waste'] as num).toDouble() / ((r['used'] as num).toDouble() + (r['waste'] as num).toDouble())) * 100).toStringAsFixed(2)} %'
                            : 'Merma: Sin datos',
                      ),
                  ],
                ),
              ),
            if (rows.isNotEmpty)
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text(title),
                    content: SizedBox(
                      width: 700,
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: rows
                              .map(
                                (r) => ListTile(
                                  title: Text('${r['label']}'),
                                  subtitle: Text(
                                    r.entries
                                        .where((e) => e.key != 'label')
                                        .map(
                                          (e) => '${e.key}: ${_value(e.value)}',
                                        )
                                        .join(' | '),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Cerrar'),
                      ),
                    ],
                  ),
                ),
                child: Text('Ver detalle (${rows.length})'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _metric(Map<String, dynamic> m) async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${m['label']}'),
        content: Text('${m['definition']}'),
        actions: [
          if (const {
            'products',
            'low-stock',
            'empty',
            'unlocated',
            'remnants',
            'unreserved',
            'active-orders',
            'expiring',
            'expired',
            'active-routes',
          }.contains(m['key']))
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                _records('${m['key']}', '${m['label']}');
              },
              child: const Text('Ver registros'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _records(String kind, String title) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => _RecordsDialog(kind: kind, title: title, query: _query),
    );
  }
}

class _RecordsDialog extends StatefulWidget {
  const _RecordsDialog({
    required this.kind,
    required this.title,
    required this.query,
  });
  final String kind, title;
  final Map<String, String> query;
  @override
  State<_RecordsDialog> createState() => _RecordsDialogState();
}

class _RecordsDialogState extends State<_RecordsDialog> {
  int _page = 0;
  late Future<dynamic> _future;
  void _load() {
    _future = Api.get('/api/pedidos/dashboards/records/${widget.kind}', {
      ...widget.query,
      'page': '$_page',
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 900,
      height: 440,
      child: FutureBuilder<dynamic>(
        future: _future,
        builder: (c, s) {
          if (s.hasError) return Text('No se pudo consultar: ${s.error}');
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final d = s.data as Map;
          final rows = d['items'] as List;
          return Column(
            children: [
              Text('${d['total']} registros | Pagina ${_page + 1}'),
              Expanded(
                child: rows.isEmpty
                    ? const Center(child: Text('Sin registros'))
                    : SingleChildScrollView(
                        child: Column(
                          children: rows
                              .map(
                                (r) => Card(
                                  child: ListTile(
                                    title: Text(
                                      '${r.values.take(2).join(' | ')}',
                                    ),
                                    subtitle: Text(
                                      r.entries
                                          .map(
                                            (e) =>
                                                '${e.key}: ${e.value ?? "Sin datos"}',
                                          )
                                          .join(' | '),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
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
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  );
}

const _chartColors = [
  Color(0xFF588E9B),
  Color(0xFF8D81AC),
  Color(0xFFD09E66),
  Color(0xFF72A28B),
  Color(0xFFBF7C8E),
  Color(0xFF7A98C0),
];

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values);
  final List<double> values;
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (a, b) => a + (b > 0 ? b : 0));
    if (total <= 0) return;
    final rect = Rect.fromLTWH(15, 15, size.width - 30, size.height - 30);
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = _chartColors[i % _chartColors.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.values.toString() != values.toString();
}
