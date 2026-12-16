import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/user.dart';
import '../../services/api_negocio.dart';
import '../../services/api_service.dart';
import '../../shared/gateway_client.dart';
import '../../shared/tema.dart';
import 'save_report.dart';

typedef DashboardLoader =
    Future<Map<String, dynamic>> Function(Map<String, String> filters);

/// Una sección del centro de control y los filtros que tienen sentido en ella.
class _Seccion {
  const _Seccion(this.titulo, this.icono, this.filtros);
  final String titulo;
  final IconData icono;
  final Set<String> filtros;
}

const _secciones = <String, _Seccion>{
  'resumen': _Seccion('Resumen', Icons.space_dashboard_outlined, {}),
  'inventario': _Seccion('Inventario y retazos', Icons.inventory_2_outlined, {
    'category',
    'space',
    'q',
  }),
  'pedidos': _Seccion('Pedidos y clientes', Icons.receipt_long_outlined, {
    'client',
    'category',
  }),
  'logistica': _Seccion('Logística y choferes', Icons.local_shipping_outlined, {
    'driver',
  }),
  'proveedores': _Seccion('Proveedores y compras', Icons.storefront_outlined, {
    'supplier',
    'category',
  }),
};

enum _Periodo { hoy, semana, mes, rango }

class DashboardsModulo extends StatefulWidget {
  const DashboardsModulo({super.key, required this.user, this.loader});
  final AppUser user;
  final DashboardLoader? loader;
  @override
  State<DashboardsModulo> createState() => _DashboardsModuloState();
}

class _DashboardsModuloState extends State<DashboardsModulo> {
  String _section = 'resumen';
  final Map<String, String> _filtros = {
    'category': '',
    'space': '',
    'supplier': '',
    'driver': '',
  };
  final _product = TextEditingController(), _client = TextEditingController();
  late DateTimeRange _range;
  _Periodo _periodo = _Periodo.mes;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true, _exporting = false;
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
    'category': _filtros['category']!,
    'q': _product.text.trim(),
    'supplier': _filtros['supplier']!,
    'space': _filtros['space']!,
    'client': _client.text.trim(),
    'driver': _filtros['driver']!,
    'state': '',
  };

  /// Filtros con valor, para el contador y para limpiar al cambiar de sección.
  Set<String> get _activos => {
    for (final e in _filtros.entries)
      if (e.value.isNotEmpty) e.key,
    if (_product.text.trim().isNotEmpty) 'q',
    if (_client.text.trim().isNotEmpty) 'client',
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
      if (mounted && revision == _revision) setState(() => _error = '$e');
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _cambiarPeriodo(_Periodo p) async {
    final d = _today;
    final DateTimeRange? r = switch (p) {
      _Periodo.hoy => DateTimeRange(start: d, end: d),
      _Periodo.semana => DateTimeRange(
        start: d.subtract(Duration(days: d.weekday - 1)),
        end: d,
      ),
      _Periodo.mes => DateTimeRange(start: DateTime(d.year, d.month), end: d),
      _Periodo.rango => await showDateRangePicker(
        context: context,
        firstDate: DateTime(d.year - 2),
        lastDate: d,
        initialDateRange: _range,
        helpText: 'Selecciona el período',
        saveText: 'Aplicar',
      ),
    };
    if (r == null || !mounted) return;
    setState(() {
      _periodo = p;
      _range = r;
    });
    _load();
  }

  void _cambiarSeccion(String key) {
    if (key == _section) return;
    final permitidos = _secciones[key]!.filtros;
    final sobran = _activos.difference(permitidos);
    setState(() {
      _section = key;
      for (final f in sobran) {
        if (f == 'q') {
          _product.clear();
        } else if (f == 'client') {
          _client.clear();
        } else {
          _filtros[f] = '';
        }
      }
    });
    // Los filtros de otra sección no deben afectar en silencio a esta.
    if (sobran.isNotEmpty) _load();
  }

  void _limpiarFiltros() {
    setState(() {
      _filtros.updateAll((_, _) => '');
      _product.clear();
      _client.clear();
    });
    _load();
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

  Future<void> _verRegistros(String kind, String title) => showDialog<void>(
    context: context,
    builder: (c) => _RecordsDialog(kind: kind, title: title, query: _query),
  );

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    if (!_allowed) {
      return const Center(
        child: Text('Dashboards exclusivos de administradores'),
      );
    }
    Theme.of(context); // Recalcula colores semánticos al cambiar el tema.
    final sections = (_data?['sections'] as Map?) ?? const {};
    final body = Map<String, dynamic>.from(
      (sections[_section] as Map?) ?? const {},
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, c) {
          final pad = c.maxWidth < 600 ? 14.0 : 24.0;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(pad, pad, pad, 32),
            children: [
              _cabecera(body),
              const SizedBox(height: 16),
              _navegacion(),
              const SizedBox(height: 12),
              _barraFiltros(c.maxWidth),
              SizedBox(
                height: 3,
                child: _loading && _data != null
                    ? const LinearProgressIndicator()
                    : null,
              ),
              const SizedBox(height: 12),
              if (_error != null) _avisoError(),
              if (_loading && _data == null)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_data != null) ..._contenido(body, c.maxWidth),
            ],
          );
        },
      ),
    );
  }

  Widget _cabecera(Map<String, dynamic> body) {
    final t = Theme.of(context).textTheme;
    final puedeExportar = !_exporting && !_loading && _data != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Centro de control',
                style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${body['description'] ?? 'Indicadores para decidir sobre el negocio.'}',
                style: TextStyle(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Actualizar indicadores',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'Exportar reporte',
          enabled: puedeExportar,
          onSelected: _export,
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'xlsx',
              child: ListTile(
                leading: Icon(Icons.table_chart_outlined),
                title: Text('Excel (.xlsx)'),
              ),
            ),
            PopupMenuItem(
              value: 'pdf',
              child: ListTile(
                leading: Icon(Icons.picture_as_pdf_outlined),
                title: Text('PDF'),
              ),
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: _exporting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.file_download_outlined,
                    color: puedeExportar ? null : AppColors.textDim,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _navegacion() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final e in _secciones.entries)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              key: ValueKey('dashboard-${e.key}'),
              avatar: Icon(
                e.value.icono,
                size: 18,
                color: _section == e.key
                    ? AppColors.primary
                    : AppColors.textMuted,
              ),
              label: Text(e.value.titulo),
              labelStyle: TextStyle(
                fontWeight: _section == e.key
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: _section == e.key ? AppColors.primary : AppColors.text,
              ),
              selected: _section == e.key,
              showCheckmark: false,
              onSelected: (_) => _cambiarSeccion(e.key),
            ),
          ),
      ],
    ),
  );

  Widget _barraFiltros(double ancho) {
    final filtros = _secciones[_section]!.filtros;
    final activos = _activos.length;
    final rango =
        '${DateFormat('dd/MM/yyyy').format(_range.start)} – ${DateFormat('dd/MM/yyyy').format(_range.end)}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<_Periodo>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                const ButtonSegment(value: _Periodo.hoy, label: Text('Hoy')),
                const ButtonSegment(
                  value: _Periodo.semana,
                  label: Text('Semana'),
                ),
                const ButtonSegment(value: _Periodo.mes, label: Text('Mes')),
                ButtonSegment(
                  value: _Periodo.rango,
                  // En teléfono el ícono haría que la etiqueta se parta.
                  icon: ancho < 480
                      ? null
                      : const Icon(Icons.date_range_outlined, size: 18),
                  label: const Text('Rango'),
                ),
              ],
              selected: {_periodo},
              onSelectionChanged: _loading
                  ? null
                  : (s) => _cambiarPeriodo(s.first),
            ),
            Text(
              rango,
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            if (filtros.contains('category'))
              _desplegable(
                'Categoría',
                'category',
                (_data?['categories'] as List?) ?? const [],
              ),
            if (filtros.contains('space'))
              _desplegable(
                'Espacio de bodega',
                'space',
                (_data?['spaces'] as List?) ?? const [],
              ),
            if (filtros.contains('supplier'))
              _desplegable(
                'Proveedor',
                'supplier',
                (_data?['suppliers'] as List?) ?? const [],
              ),
            if (filtros.contains('driver'))
              _desplegable(
                'Chofer',
                'driver',
                (_data?['drivers'] as List?) ?? const [],
                ids: true,
              ),
            if (filtros.contains('q'))
              _texto(_product, 'Producto o código', Icons.search),
            if (filtros.contains('client'))
              _texto(_client, 'Cliente', Icons.person_search_outlined),
            if (activos > 0)
              TextButton.icon(
                onPressed: _loading ? null : _limpiarFiltros,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: Text('Limpiar filtros ($activos)'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _desplegable(
    String label,
    String key,
    List<dynamic> options, {
    bool ids = false,
  }) {
    final value = _filtros[key]!;
    final choices = <String, String>{
      '': 'Todos',
      for (final raw in options)
        if (raw is Map)
          (ids ? '${raw['id']}' : '${raw['label']}'): '${raw['label']}',
    };
    if (value.isNotEmpty && !choices.containsKey(value)) choices[value] = value;
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<String>(
        key: ValueKey('$key:$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
        ),
        items: [
          for (final e in choices.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _loading
            ? null
            : (v) {
                setState(() => _filtros[key] = v ?? '');
                _load();
              },
      ),
    );
  }

  Widget _texto(TextEditingController ctrl, String label, IconData icon) =>
      SizedBox(
        width: 220,
        child: TextField(
          controller: ctrl,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _load(),
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            prefixIcon: Icon(icon, size: 20),
            helperText: 'Pulsa Enter para buscar',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
        ),
      );

  Widget _avisoError() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      color: AppColors.danger.withValues(alpha: .08),
      child: ListTile(
        leading: Icon(Icons.cloud_off_rounded, color: AppColors.danger),
        title: const Text('No se pudieron actualizar los indicadores'),
        subtitle: Text(
          _data == null
              ? _error!
              : 'Se muestran los últimos datos obtenidos. $_error',
        ),
        trailing: TextButton(onPressed: _load, child: const Text('Reintentar')),
      ),
    ),
  );

  List<Widget> _contenido(Map<String, dynamic> body, double ancho) {
    final metrics = [
      for (final m in (body['metrics'] as List?) ?? const [])
        if (m is Map) Map<String, dynamic>.from(m),
    ];
    final panels = [
      for (final p in (body['panels'] as List?) ?? const [])
        if (p is Map) Map<String, dynamic>.from(p),
    ];
    final alerts = [
      for (final a in (body['alerts'] as List?) ?? const [])
        if (a is Map) Map<String, dynamic>.from(a),
    ];
    final notes = (body['notes'] as List?) ?? const [];
    final columnasKpi = ancho >= 1200
        ? 4
        : ancho >= 720
        ? 3
        : 2;
    final dosColumnas = ancho >= 1000;
    return [
      _Rejilla(
        columnas: columnasKpi,
        espacio: 12,
        children: [
          for (final m in metrics)
            _KpiTile(metric: m, onTap: () => _detalleMetrica(m)),
        ],
      ),
      if (body.containsKey('alerts')) ...[
        const SizedBox(height: 16),
        _PanelAlertas(alertas: alerts, onAbrir: _verRegistros),
      ],
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final half = dosColumnas ? (w - 16) / 2 : w;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final p in panels)
                SizedBox(
                  // Las tablas usan todo el ancho para que sus columnas respiren.
                  width: _anchoCompleto(p) ? w : half,
                  child: _PanelGrafico(
                    panel: p,
                    desde: _range.start,
                    hasta: _range.end,
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 16),
      if (notes.isNotEmpty)
        Card(
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              leading: Icon(Icons.help_outline, color: AppColors.textMuted),
              title: const Text('Cómo se calculan estos indicadores'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                for (final n in notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  '),
                        Expanded(
                          child: Text(
                            '$n',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      Text(
        'Actualizado ${_hora(_data?['generatedAt'])} · se refresca cada minuto',
        style: TextStyle(color: AppColors.textDim, fontSize: 12),
      ),
    ];
  }

  bool _anchoCompleto(Map<String, dynamic> p) =>
      p['type'] == 'table' && ((p['columns'] as List?)?.length ?? 0) > 3;

  String _hora(Object? iso) {
    final d = DateTime.tryParse('${iso ?? ''}');
    if (d == null) return 'recientemente';
    final ec = d.toUtc().subtract(const Duration(hours: 5));
    return 'a las ${DateFormat('HH:mm').format(ec)}';
  }

  Future<void> _detalleMetrica(Map<String, dynamic> m) async {
    final records = m['records'] as String?;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${m['label']}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatoValor(m['value'], '${m['format'] ?? 'number'}'),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: colorTono(tonoMetrica(m)),
                ),
              ),
              if (m['target'] != null) ...[
                const SizedBox(height: 4),
                Text(
                  textoMeta(m),
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ],
              const SizedBox(height: 16),
              Text('${m['definition'] ?? ''}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cerrar'),
          ),
          if (records != null)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(c);
                _verRegistros(records, '${m['label']}');
              },
              icon: const Icon(Icons.list_alt_outlined),
              label: const Text('Ver registros'),
            ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- formato

final _entero = NumberFormat.decimalPattern('es');
final _decimal = NumberFormat.decimalPatternDigits(
  locale: 'es',
  decimalDigits: 1,
);
final _dinero = NumberFormat.currency(
  locale: 'es',
  symbol: r'$',
  decimalDigits: 2,
);

num? _numero(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');

String _fmtNum(num n) =>
    n == n.roundToDouble() ? _entero.format(n) : _decimal.format(n);

/// Valor de un indicador según su formato. Null significa "sin datos", nunca cero.
String formatoValor(Object? v, String format) {
  final n = _numero(v);
  if (v == null) return 'Sin datos';
  if (n == null) return '$v';
  switch (format) {
    case 'percent':
      return '${_fmtNum(n)} %';
    case 'money':
      return _dinero.format(n);
    case 'minutes':
      if (n >= 60) {
        final h = n ~/ 60, m = (n - h * 60).round();
        return m == 0 ? '$h h' : '$h h $m min';
      }
      return '${n.round()} min';
    case 'hours':
      if (n < 1) return '${(n * 60).round()} min';
      if (n >= 48) return '${_fmtNum((n / 24 * 10).round() / 10)} días';
      return '${_fmtNum(n)} h';
    default:
      return _fmtNum(n);
  }
}

enum Tono { bueno, atencion, malo, neutro }

/// Semáforo de un indicador según su meta (o su dirección deseable).
Tono tonoMetrica(Map<String, dynamic> m) {
  final v = _numero(m['value']);
  if (v == null) return Tono.neutro;
  final target = _numero(m['target']);
  final better = m['better'];
  if (target == null) {
    if (better == 'low') return v == 0 ? Tono.bueno : Tono.atencion;
    return Tono.neutro;
  }
  if (better == 'low') {
    if (v <= target) return Tono.bueno;
    if (target == 0 ? v <= 3 : v <= target * 2) return Tono.atencion;
    return Tono.malo;
  }
  if (v >= target) return Tono.bueno;
  if (v >= target * .85) return Tono.atencion;
  return Tono.malo;
}

Color colorTono(Tono t) => switch (t) {
  Tono.bueno => AppColors.success,
  Tono.atencion => AppColors.warning,
  Tono.malo => AppColors.danger,
  Tono.neutro => AppColors.text,
};

String textoMeta(Map<String, dynamic> m) {
  final signo = m['better'] == 'low' ? '≤' : '≥';
  return 'Meta $signo ${formatoValor(m['target'], '${m['format'] ?? 'number'}')}';
}

// --------------------------------------------------------------------- widgets

/// Rejilla de columnas iguales que crece en alto según el contenido.
class _Rejilla extends StatelessWidget {
  const _Rejilla({
    required this.columnas,
    required this.espacio,
    required this.children,
  });
  final int columnas;
  final double espacio;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final filas = <Widget>[];
    for (var i = 0; i < children.length; i += columnas) {
      final fila = children.sublist(i, math.min(i + columnas, children.length));
      filas.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columnas; j++) ...[
                if (j > 0) SizedBox(width: espacio),
                Expanded(
                  child: j < fila.length ? fila[j] : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
      if (i + columnas < children.length) filas.add(SizedBox(height: espacio));
    }
    return Column(children: filas);
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.metric, required this.onTap});
  final Map<String, dynamic> metric;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final m = metric;
    final format = '${m['format'] ?? 'number'}';
    final sinDatos = m['value'] == null;
    final tono = tonoMetrica(m);
    final color = colorTono(tono);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${m['label']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    m['records'] != null
                        ? Icons.chevron_right
                        : Icons.info_outline,
                    size: 18,
                    color: AppColors.textDim,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatoValor(m['value'], format),
                  style: TextStyle(
                    fontSize: sinDatos ? 18 : 28,
                    height: 1.1,
                    fontWeight: sinDatos ? FontWeight.w600 : FontWeight.w800,
                    color: sinDatos ? AppColors.textDim : color,
                  ),
                ),
              ),
              const Spacer(),
              const SizedBox(height: 6),
              if (sinDatos)
                Text(
                  'Aún no hay registros para calcularlo',
                  style: TextStyle(color: AppColors.textDim, fontSize: 12),
                )
              else if (m['target'] != null)
                _Pastilla(texto: textoMeta(m), color: color)
              else if (format == 'number')
                Text(
                  '${m['unit'] ?? ''}',
                  style: TextStyle(color: AppColors.textDim, fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pastilla extends StatelessWidget {
  const _Pastilla({required this.texto, required this.color});
  final String texto;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      texto,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

class _PanelAlertas extends StatelessWidget {
  const _PanelAlertas({required this.alertas, required this.onAbrir});
  final List<Map<String, dynamic>> alertas;
  final Future<void> Function(String kind, String title) onAbrir;

  static const _orden = {'critical': 0, 'warning': 1, 'info': 2};

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final activas =
        alertas.where((a) => (_numero(a['count']) ?? 0) > 0).toList()..sort(
          (a, b) => (_orden[a['severity']] ?? 3).compareTo(
            _orden[b['severity']] ?? 3,
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  activas.isEmpty
                      ? Icons.verified_outlined
                      : Icons.notifications_active_outlined,
                  color: activas.isEmpty
                      ? AppColors.success
                      : AppColors.warning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    activas.isEmpty
                        ? 'Todo en orden'
                        : 'Requiere atención (${activas.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (activas.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(34, 4, 0, 8),
                child: Text(
                  'No hay alertas pendientes con los filtros actuales.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            const SizedBox(height: 4),
            for (final a in activas)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  switch (a['severity']) {
                    'critical' => Icons.error_outline,
                    'warning' => Icons.warning_amber_rounded,
                    _ => Icons.info_outline,
                  },
                  color: switch (a['severity']) {
                    'critical' => AppColors.danger,
                    'warning' => AppColors.warning,
                    _ => AppColors.info,
                  },
                ),
                title: Text(
                  '${a['label']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('${a['hint'] ?? ''}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatoValor(a['count'], 'number'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: a['records'] == null
                    ? null
                    : () => onAbrir('${a['records']}', '${a['label']}'),
              ),
          ],
        ),
      ),
    );
  }
}

const _paleta = [
  Color(0xFF6C5BA8),
  Color(0xFF3E8E7E),
  Color(0xFFD08A3C),
  Color(0xFF4F7CB8),
  Color(0xFFB85C7A),
  Color(0xFF8A8F3C),
  Color(0xFF7B8794),
];

class _PanelGrafico extends StatelessWidget {
  const _PanelGrafico({
    required this.panel,
    required this.desde,
    required this.hasta,
  });
  final Map<String, dynamic> panel;
  final DateTime desde, hasta;

  List<Map<String, dynamic>> get _rows => [
    for (final r in (panel['rows'] as List?) ?? const [])
      if (r is Map) Map<String, dynamic>.from(r),
  ];

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final rows = _rows;
    final type = '${panel['type'] ?? 'bars'}';
    final unit = '${panel['unit'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${panel['title']}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if ('${panel['description'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                '${panel['description']}',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),
            if (rows.isEmpty ||
                (type != 'table' &&
                    rows.every((r) => (_numero(r['value']) ?? 0) == 0)))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Sin datos para este período y filtros',
                    style: TextStyle(color: AppColors.textDim),
                  ),
                ),
              )
            else
              switch (type) {
                'columns' => _Columnas(
                  rows: rows,
                  unit: unit,
                  desde: desde,
                  hasta: hasta,
                ),
                'donut' => _Dona(rows: rows, unit: unit),
                'table' => _Tabla(
                  rows: rows,
                  columns: [
                    for (final c in (panel['columns'] as List?) ?? const [])
                      if (c is Map) Map<String, dynamic>.from(c),
                  ],
                ),
                _ => _Barras(rows: rows, unit: unit),
              },
          ],
        ),
      ),
    );
  }
}

class _Barras extends StatelessWidget {
  const _Barras({required this.rows, required this.unit});
  final List<Map<String, dynamic>> rows;
  final String unit;
  @override
  Widget build(BuildContext context) {
    final max = rows
        .map((r) => (_numero(r['value']) ?? 0).toDouble())
        .fold<double>(0, math.max);
    return Column(
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              label: '${r['label']}: ${r['value']} $unit',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${r['label']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatoValor(r['value'], 'number'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: max > 0
                          ? ((_numero(r['value']) ?? 0) / max)
                                .clamp(0, 1)
                                .toDouble()
                          : 0,
                      minHeight: 10,
                      color: AppColors.primary,
                      backgroundColor: AppColors.cardHigh,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Serie diaria en columnas; completa con cero los días sin registros.
class _Columnas extends StatelessWidget {
  const _Columnas({
    required this.rows,
    required this.unit,
    required this.desde,
    required this.hasta,
  });
  final List<Map<String, dynamic>> rows;
  final String unit;
  final DateTime desde, hasta;

  @override
  Widget build(BuildContext context) {
    final porDia = {
      for (final r in rows)
        '${r['label']}': (_numero(r['value']) ?? 0).toDouble(),
    };
    final dias = hasta.difference(desde).inDays + 1;
    final serie = <(DateTime, double)>[];
    if (dias <= 92) {
      for (var i = 0; i < dias; i++) {
        final d = DateTime(desde.year, desde.month, desde.day + i);
        final k =
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        serie.add((d, porDia[k] ?? 0));
      }
    } else {
      for (final e in porDia.entries) {
        final d = DateTime.tryParse(e.key);
        if (d != null) serie.add((d, e.value));
      }
    }
    final max = serie.map((e) => e.$2).fold<double>(0, math.max);
    final total = serie.fold<double>(0, (a, e) => a + e.$2);
    final fmt = DateFormat('dd/MM');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Total: ${formatoValor(total, 'number')} $unit · máximo diario ${formatoValor(max, 'number')}',
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final e in serie)
                Expanded(
                  child: Tooltip(
                    message:
                        '${fmt.format(e.$1)}: ${formatoValor(e.$2, 'number')} $unit',
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: serie.length > 40 ? .5 : 2,
                      ),
                      child: Container(
                        height: max > 0 ? math.max(2, 150 * e.$2 / max) : 2,
                        decoration: BoxDecoration(
                          color: e.$2 > 0
                              ? AppColors.primary
                              : AppColors.cardHigh,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (serie.isNotEmpty)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(fmt.format(serie.first.$1), style: _eje),
              if (serie.length > 2)
                Text(fmt.format(serie[serie.length ~/ 2].$1), style: _eje),
              Text(fmt.format(serie.last.$1), style: _eje),
            ],
          ),
      ],
    );
  }

  TextStyle get _eje => TextStyle(color: AppColors.textDim, fontSize: 11);
}

class _Dona extends StatelessWidget {
  const _Dona({required this.rows, required this.unit});
  final List<Map<String, dynamic>> rows;
  final String unit;
  @override
  Widget build(BuildContext context) {
    final values = [
      for (final r in rows) (_numero(r['value']) ?? 0).toDouble(),
    ];
    final total = values.fold<double>(0, (a, b) => a + b);
    final leyenda = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: _paleta[i % _paleta.length],
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${rows[i]['label']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  formatoValor(values[i], 'number'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(
                  width: 54,
                  child: Text(
                    total > 0
                        ? '${_fmtNum((values[i] / total * 1000).round() / 10)} %'
                        : '',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    final dona = SizedBox(
      width: 140,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(140, 140),
            painter: _DonutPainter(values, AppColors.cardHigh),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatoValor(total, 'number'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                unit,
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 380
          ? Column(children: [dona, const SizedBox(height: 12), leyenda])
          : Row(
              children: [
                dona,
                const SizedBox(width: 20),
                Expanded(child: leyenda),
              ],
            ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.fondo);
  final List<double> values;
  final Color fondo;
  @override
  void paint(Canvas canvas, Size size) {
    const grosor = 20.0;
    final rect = Rect.fromLTWH(
      grosor / 2,
      grosor / 2,
      size.width - grosor,
      size.height - grosor,
    );
    final base = Paint()
      ..color = fondo
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final total = values.fold<double>(0, (a, b) => a + (b > 0 ? b : 0));
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        // Pequeña separación entre segmentos para distinguirlos.
        values.where((v) => v > 0).length > 1 ? sweep - .03 : sweep,
        false,
        Paint()
          ..color = _paleta[i % _paleta.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = grosor,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.fondo != fondo || old.values.join(',') != values.join(',');
}

String _celda(Object? v, String format) {
  if (v == null || '$v'.isEmpty) return '—';
  switch (format) {
    case 'money':
    case 'percent':
    case 'number':
      return formatoValor(v, format);
    case 'date':
      final d = DateTime.tryParse('$v');
      return d == null ? '$v' : DateFormat('dd/MM/yyyy').format(d);
    case 'unit':
      return _unidad('$v');
    default:
      return '$v';
  }
}

String _unidad(String u) => switch (u.toUpperCase()) {
  'UNIDAD' => 'unidades',
  'METRO' => 'm',
  'METRO_CUADRADO' || 'M2' => 'm²',
  'KILOGRAMO' => 'kg',
  _ => u.toLowerCase(),
};

class _Tabla extends StatelessWidget {
  const _Tabla({required this.rows, required this.columns});
  final List<Map<String, dynamic>> rows;
  final List<Map<String, dynamic>> columns;

  bool _numerica(Map<String, dynamic> c) =>
      const {'number', 'money', 'percent'}.contains(c['format']);

  @override
  Widget build(BuildContext context) {
    final cols = columns.isNotEmpty
        ? columns
        : [
            for (final k in rows.first.keys)
              {'key': k, 'label': k, 'format': 'text'},
          ];
    return LayoutBuilder(
      builder: (context, c) {
        // En pantallas angostas cada fila se muestra como una ficha.
        if (c.maxWidth < 520) {
          return Column(
            children: [
              for (final r in rows)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.cardHigh.withValues(alpha: .5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _celda(r[cols.first['key']], '${cols.first['format']}'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          for (final col in cols.skip(1))
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${col['label']}: ',
                                    style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  TextSpan(
                                    text: _celda(
                                      r[col['key']],
                                      '${col['format']}',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          );
        }
        return Table(
          columnWidths: {
            0: const FlexColumnWidth(2.4),
            for (var i = 1; i < cols.length; i++) i: const FlexColumnWidth(1),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              children: [
                for (final col in cols)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 8, 8),
                    child: Text(
                      '${col['label']}',
                      textAlign: _numerica(col)
                          ? TextAlign.right
                          : TextAlign.left,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            for (final r in rows)
              TableRow(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: AppColors.border.withValues(alpha: .6),
                    ),
                  ),
                ),
                children: [
                  for (final col in cols)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 8, 10),
                      child: Text(
                        _celda(r[col['key']], '${col['format']}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: _numerica(col)
                            ? TextAlign.right
                            : TextAlign.left,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: col == cols.first
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------------- listados

const _nombresColumna = {
  'codigo': 'Código',
  'producto': 'Producto',
  'categoria': 'Categoría',
  'existencia': 'Existencia',
  'minimo': 'Mínimo',
  'unidad': 'Unidad',
  'espacio': 'Espacio',
  'largo_m': 'Largo (m)',
  'ancho_cm': 'Ancho (cm)',
  'alto_cm': 'Alto (cm)',
  'registrado': 'Registrado',
  'numero': 'N.º',
  'cliente': 'Cliente',
  'estado': 'Estado',
  'modalidad': 'Modalidad',
  'vencimiento': 'Vence',
  'retiro': 'Retiro',
  'ruta': 'Ruta',
  'chofer': 'Chofer',
  'inicio': 'Inicio',
  'asignada': 'Asignada',
  'tipo': 'Tipo',
  'solicitante': 'Solicitante',
  'solicitado': 'Solicitado',
  'proveedor': 'Proveedor',
  'registrada': 'Registrada',
};

String _humanizar(String s) {
  if (s.isEmpty) return s;
  const especiales = {
    'POR_PREPARAR': 'Por preparar',
    'RESERVADO': 'Por preparar',
    'EN_PREPARACION': 'En preparación',
    'RETIRO': 'Retiro en local',
    'ENTREGA': 'Entrega a domicilio',
    'CONTEO_GENERAL': 'Conteo general',
    'PIEZA_ENCONTRADA': 'Pieza encontrada',
    'DESCARTE_PIEZA': 'Descarte de pieza',
  };
  if (especiales.containsKey(s)) return especiales[s]!;
  final t = s.replaceAll('_', ' ').toLowerCase();
  return t[0].toUpperCase() + t.substring(1);
}

String _valorRegistro(String key, Object? v) {
  if (v == null || '$v'.trim().isEmpty) return '—';
  if (const {'estado', 'modalidad', 'tipo'}.contains(key)) {
    return _humanizar('$v');
  }
  if (key == 'unidad') return _unidad('$v');
  if (v is num) return _fmtNum(v);
  final texto = '$v';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(texto)) {
    final d = DateTime.tryParse(texto);
    if (d != null) {
      return texto.length <= 10
          ? DateFormat('dd/MM/yyyy').format(d)
          : DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());
    }
  }
  return texto;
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

  void _ir(int page) => setState(() {
    _page = page;
    _load();
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: math.min(900, size.width - 48),
        height: math.min(520, size.height * .65),
        child: FutureBuilder<dynamic>(
          future: _future,
          builder: (c, s) {
            if (s.hasError) {
              return Center(child: Text('No se pudo consultar: ${s.error}'));
            }
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final d = s.data as Map;
            final rows = [
              for (final r in (d['items'] as List?) ?? const [])
                if (r is Map) Map<String, dynamic>.from(r),
            ];
            final total = _numero(d['total']) ?? 0;
            final paginas = math.max(1, (total / 25).ceil());
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_fmtNum(total)} registros',
                  style: TextStyle(color: AppColors.textMuted),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: rows.isEmpty
                      ? const Center(child: Text('Sin registros'))
                      : ListView.separated(
                          itemCount: rows.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (_, i) {
                            final r = rows[i];
                            final keys = r.keys.toList();
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    keys
                                        .take(2)
                                        .map((k) => _valorRegistro(k, r[k]))
                                        .join(' · '),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 16,
                                    runSpacing: 4,
                                    children: [
                                      for (final k in keys.skip(2))
                                        if (r[k] != null &&
                                            '${r[k]}'.trim().isNotEmpty)
                                          Text.rich(
                                            TextSpan(
                                              children: [
                                                TextSpan(
                                                  text:
                                                      '${_nombresColumna[k] ?? _humanizar(k)}: ',
                                                  style: TextStyle(
                                                    color: AppColors.textMuted,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                TextSpan(
                                                  text: _valorRegistro(k, r[k]),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                if (paginas > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Anterior',
                        onPressed: _page > 0 ? () => _ir(_page - 1) : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('Página ${_page + 1} de $paginas'),
                      IconButton(
                        tooltip: 'Siguiente',
                        onPressed: _page + 1 < paginas
                            ? () => _ir(_page + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right),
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
}
