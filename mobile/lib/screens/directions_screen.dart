import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../core/location.dart';
import '../core/map_layers.dart';
import '../core/road_routing.dart';
import '../core/widgets.dart';

class DirectionsScreen extends StatefulWidget {
  final double destinationLatitude;
  final double destinationLongitude;
  final String destinationLabel;

  const DirectionsScreen({
    super.key,
    required this.destinationLatitude,
    required this.destinationLongitude,
    required this.destinationLabel,
  });

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen> {
  final MapController _mapController = MapController();
  SimpleLocation? origin;
  RoadRoute? route;
  bool loading = false;
  bool satellite = false;
  String error = '';
  String notice = '';

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadDirections();
  }

  Future<void> loadDirections() async {
    setState(() {
      loading = true;
      error = '';
      notice = '';
      route = null;
    });
    try {
      final current = await tryCurrentLocation();
      if (current == null) {
        throw Exception(
          'Could not get your location. Allow location access and try again.',
        );
      }
      final destination = SimpleLocation(
        widget.destinationLatitude,
        widget.destinationLongitude,
      );
      RoadRoute directions;
      try {
        directions = await getShortestRoadRoute(current, destination);
      } catch (_) {
        directions = getDirectRouteGuide(current, destination);
        notice =
            'Road routing is unavailable right now, so EcoTrace is showing '
            'direct in-app guidance. The map and steps stay inside the app.';
      }
      if (!mounted) return;
      setState(() {
        origin = current;
        route = directions;
      });
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(directions.points),
          padding: const EdgeInsets.all(32),
        ),
      );
    } catch (routeError) {
      if (mounted) {
        setState(() => error = routeError.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = route;
    final end = LatLng(widget.destinationLatitude, widget.destinationLongitude);
    return Scaffold(
      appBar: AppBar(title: Text('Directions to ${widget.destinationLabel}')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (error.isNotEmpty) ErrorBanner(message: error),
                if (notice.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      notice,
                      style: const TextStyle(
                        color: kBrandDark,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (path != null)
                  Text(
                    '${path.direct ? 'Direct in-app guidance' : 'Shortest available road route'} · '
                    '${path.distanceMeters < 1000 ? '${path.distanceMeters.round()} m' : '${(path.distanceMeters / 1000).toStringAsFixed(1)} km'}'
                    ' · about ${(path.durationSeconds / 60).round()} min',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                const SizedBox(height: 4),
                const Text(
                  'Your location is sent to the hosted routing service for this request. The route and steps stay in EcoTrace.',
                  style: TextStyle(color: kMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: loading ? null : loadDirections,
                  icon: loading
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: Text(
                    loading ? 'Finding route…' : 'Refresh from my location',
                  ),
                ),
              ],
            ),
          ),
          if (path != null)
            SizedBox(
              height: 150,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: path.steps.length,
                itemBuilder: (_, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text('${index + 1}. ${path.steps[index]}'),
                ),
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: end,
                    initialZoom: 15,
                  ),
                  children: [
                    baseMapLayer(satellite: satellite),
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: const LatLng(
                        kKansangaCentreLat,
                        kKansangaCentreLng,
                      ),
                      radius: kKansangaRadiusKm * 1000,
                      useRadiusInMeter: true,
                      color: const Color(0x1A128A52),
                      borderColor: const Color(0xCC128A52),
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
                if (path != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: path.points,
                        color: const Color(0xFF1268A8),
                        strokeWidth: 5,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (origin != null)
                      Marker(
                        point: LatLng(origin!.latitude, origin!.longitude),
                        width: 32,
                        height: 32,
                        child: const Icon(
                          Icons.my_location,
                          color: Color(0xFF2F80ED),
                          size: 28,
                        ),
                      ),
                    Marker(
                      point: end,
                      width: 44,
                      height: 48,
                      child: const Icon(
                        Icons.location_pin,
                        color: Color(0xFF128A52),
                        size: 44,
                      ),
                    ),
                    Marker(
                      point: const LatLng(
                        kKansangaCentreLat,
                        kKansangaCentreLng,
                      ),
                      width: 190,
                      height: 28,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xE6128A52),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Kansanga · 2.5 km service area',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                    RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution(
                          baseMapAttribution(satellite: satellite),
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: MapTypeToggle(
                    satellite: satellite,
                    onChanged: (value) => setState(() => satellite = value),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
