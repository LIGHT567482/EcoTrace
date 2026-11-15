import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/geo.dart';
import '../core/location.dart';
import '../core/map_layers.dart';
import '../core/models.dart';
import '../core/road_routing.dart';
import '../core/session.dart';
import '../core/widgets.dart';

class MapScreen extends StatefulWidget {
  final double? latitude;
  final double? longitude;
  final String? name;
  final int? pointId;
  final bool autoDirections;

  const MapScreen({
    super.key,
    this.latitude,
    this.longitude,
    this.name,
    this.pointId,
    this.autoDirections = false,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  List<DropOffPoint> points = [];
  List<LatLng> routePoints = [];
  List<String> routeSteps = [];
  int? selectedIndex;
  LatLng? origin;
  double? routeDistance;
  double? routeDuration;
  bool routeIsDirect = false;
  bool satellite = false;
  bool loading = true;
  bool gettingDirections = false;
  String error = '';

  DropOffPoint? get selected =>
      selectedIndex == null ? null : points[selectedIndex!];

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    loadPoints();
  }

  Future<void> loadPoints() async {
    try {
      final api = context.read<Session>().api;
      final data = await api.request('/dropoff-points/?page_size=100');
      final list = (data['results'] ?? data) as List<dynamic>;
      final parsed = list
          .map((item) => DropOffPoint.fromJson(item as Map<String, dynamic>))
          .where(
            (point) =>
                point.isActive &&
                point.town.trim().toLowerCase() == 'kansanga' &&
                point.latitude != null &&
                point.longitude != null &&
                isWithinKansanga(
                  latitude: point.latitude!,
                  longitude: point.longitude!,
                ),
          )
          .toList();
      if (!mounted) return;
      final requested = widget.pointId != null
          ? parsed.indexWhere((point) => point.id == widget.pointId)
          : widget.name == null
              ? -1
              : parsed.indexWhere((point) => point.name == widget.name);
      setState(() {
        points = parsed;
        selectedIndex = requested < 0 ? null : requested;
        error = '';
      });
      if (requested >= 0) {
        final point = parsed[requested];
        _mapController.move(
          LatLng(point.latitude!, point.longitude!),
          16,
        );
        if (widget.autoDirections) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) getDirections();
          });
        }
      }
    } catch (loadError) {
      if (mounted) setState(() => error = loadError.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void selectPoint(int index) {
    if (gettingDirections) return;
    final point = points[index];
    setState(() {
      selectedIndex = index;
      routePoints = [];
      routeSteps = [];
      origin = null;
      routeDistance = null;
      routeDuration = null;
      error = '';
    });
    _mapController.move(LatLng(point.latitude!, point.longitude!), 16);
  }

  Future<void> getDirections() async {
    final destination = selected;
    final destinationLatitude = destination?.latitude;
    final destinationLongitude = destination?.longitude;
    if (destination == null ||
        destinationLatitude == null ||
        destinationLongitude == null) {
      setState(() => error = 'Select a Kansanga drop-off point first.');
      return;
    }
    setState(() {
      gettingDirections = true;
      error = '';
      routeIsDirect = false;
      routePoints = [];
      routeSteps = [];
    });
    try {
      final position = await tryCurrentLocation();
      if (position == null) {
        throw Exception(
          'Could not get your location. Check location permissions and try again.',
        );
      }
      final current = LatLng(position.latitude, position.longitude);
      final originLocation = SimpleLocation(current.latitude, current.longitude);
      final destinationLocation = SimpleLocation(
        destinationLatitude,
        destinationLongitude,
      );
      RoadRoute directions;
      var direct = false;
      try {
        directions = await getShortestRoadRoute(
          originLocation,
          destinationLocation,
        );
      } catch (_) {
        directions = getDirectRouteGuide(originLocation, destinationLocation);
        direct = true;
      }
      if (!mounted) return;
      setState(() {
        origin = current;
        routeIsDirect = direct;
        routePoints = directions.points;
        routeSteps = directions.steps;
        routeDistance = directions.distanceMeters;
        routeDuration = directions.durationSeconds;
      });
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(directions.points),
          padding: const EdgeInsets.all(32),
        ),
      );
    } catch (routeError) {
      if (mounted) setState(() => error = routeError.toString());
    } finally {
      if (mounted) setState(() => gettingDirections = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kansanga drop-off map',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 4),
              Text(
                'Select a fixed station, then request directions from your current location.',
                style: TextStyle(color: kMuted, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ErrorBanner(message: error),
          ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              ChoiceChip(
                label: const Text('Kansanga view'),
                selected: selectedIndex == null,
                onSelected: (_) {
                  if (gettingDirections) return;
                  setState(() {
                    selectedIndex = null;
                    origin = null;
                    routePoints = [];
                    routeSteps = [];
                    routeDistance = null;
                    routeDuration = null;
                  });
                  _mapController.move(
                    const LatLng(kKansangaCentreLat, kKansangaCentreLng),
                    13.5,
                  );
                },
              ),
              ...points.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(entry.value.name),
                        selected: selectedIndex == entry.key,
                        onSelected: (_) => selectPoint(entry.key),
                      ),
                    ),
                  ),
            ],
          ),
        ),
        if (target != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: gettingDirections ? null : getDirections,
                    icon: gettingDirections
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.directions),
                    label: Text(
                      gettingDirections
                          ? 'Finding shortest road route…'
                          : 'Directions from my location',
                    ),
                  ),
                ),
                const Text(
                  'Your location is sent to the hosted routing service for this request. The route and steps stay in EcoTrace.',
                  style: TextStyle(color: kMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: const MapOptions(
                  initialCenter: LatLng(kKansangaCentreLat, kKansangaCentreLng),
                  initialZoom: 13.5,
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
              if (routePoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: routePoints,
                      color: const Color(0xFF1268A8),
                      strokeWidth: 5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  for (final entry in points.asMap().entries)
                    Marker(
                      point: LatLng(
                        entry.value.latitude!,
                        entry.value.longitude!,
                      ),
                      width: 44,
                      height: 48,
                      child: GestureDetector(
                        onTap: () => selectPoint(entry.key),
                        child: Icon(
                          Icons.location_pin,
                          size: 44,
                          color: selectedIndex == entry.key
                              ? const Color(0xFFF2A71B)
                              : const Color(0xFF128A52),
                        ),
                      ),
                    ),
                  if (origin != null)
                    Marker(
                      point: origin!,
                      width: 32,
                      height: 32,
                      child: const Icon(
                        Icons.my_location,
                        color: Color(0xFF2F80ED),
                        size: 28,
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
        if (routeDistance != null)
          SizedBox(
            height: 180,
            child: Card(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${routeIsDirect ? 'Direct in-app route' : 'Shortest available route'} to ${target!.name}: '
                      '${routeDistance! < 1000 ? '${routeDistance!.round()} m' : '${(routeDistance! / 1000).toStringAsFixed(1)} km'}'
                      ' · about ${((routeDuration ?? 0) / 60).round()} min',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (routeIsDirect)
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Text(
                          'Road routing is unavailable right now; EcoTrace is '
                          'guiding you directly without leaving the app.',
                          style: TextStyle(color: kBrandDark, fontSize: 11),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: ListView.builder(
                        itemCount: routeSteps.length,
                        itemBuilder: (_, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '${index + 1}. ${routeSteps[index]}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (target != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              '${target.name} · ${target.address}, Kansanga',
              style: const TextStyle(color: kMuted, fontSize: 12),
            ),
          )
        else if (points.isEmpty && !loading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: EmptyView(
              message: 'No active, located Kansanga drop-off points listed yet.',
            ),
          ),
      ],
    );
  }
}
