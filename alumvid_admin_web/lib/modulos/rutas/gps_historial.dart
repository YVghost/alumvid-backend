import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../services/api_negocio.dart';
import '../../shared/mapa_selector.dart';

class GpsHistorial extends StatefulWidget {
  const GpsHistorial({super.key, required this.rutaId});
  final String rutaId;
  @override
  State<GpsHistorial> createState() => _GpsHistorialState();
}

class _GpsHistorialState extends State<GpsHistorial> {
  late Future<dynamic> _future;
  int _page = 0;
  void _load() {
    _future = Api.get('/api/v1/logistica/gps/history', {
      'routeId': widget.rutaId,
      'page': '$_page',
      'size': '200',
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Historial GPS real'),
      actions: [
        IconButton(
          onPressed: () {
            setState(_load);
          },
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<dynamic>(
      future: _future,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final rows = s.data['items'] as List;
        final points = [
          for (final r in rows)
            LatLng(
              (r['latitude'] as num).toDouble(),
              (r['longitude'] as num).toDouble(),
            ),
        ];
        if (points.isEmpty) {
          return const Center(
            child: Text('No hay observaciones GPS registradas para esta ruta.'),
          );
        }
        return Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Puntos capturados por el dispositivo. Una sincronizacion tardia conserva la hora original; no representa una ubicacion en vivo.',
              ),
            ),
            SizedBox(
              height: 260,
              child: FlutterMap(
                key: ValueKey(_page),
                options: MapOptions(
                  initialCameraFit: CameraFit.coordinates(
                    coordinates: points,
                    padding: const EdgeInsets.all(28),
                    maxZoom: 16,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: mapaTiles,
                    userAgentPackageName: mapaAgente,
                  ),
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: points,
                        strokeWidth: 4,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: points.first,
                        child: const Icon(
                          Icons.trip_origin,
                          color: Colors.green,
                        ),
                      ),
                      Marker(
                        point: points.last,
                        child: const Icon(Icons.location_on, color: Colors.red),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final r in rows)
                    ListTile(
                      title: Text('${r['observed_at']}'),
                      subtitle: Text(
                        '${r['latitude']}, ${r['longitude']} / precision ${r['accuracy_m']} m / ${r['speed_kmh']} km/h',
                      ),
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
                Text('${_page + 1} / ${s.data['total']} puntos'),
                IconButton(
                  onPressed: (_page + 1) * 200 >= (s.data['total'] as num)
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
