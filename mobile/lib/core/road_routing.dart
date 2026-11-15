import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'location.dart';

class RoadRoute {
  final List<LatLng> points;
  final List<String> steps;
  final double distanceMeters;
  final double durationSeconds;
  final bool direct;

  const RoadRoute({
    required this.points,
    required this.steps,
    required this.distanceMeters,
    required this.durationSeconds,
    this.direct = false,
  });
}

/// In-app fallback used when the road-routing service cannot be reached.
/// It keeps the map and guidance inside EcoTrace instead of opening another
/// map application.
RoadRoute getDirectRouteGuide(
  SimpleLocation origin,
  SimpleLocation destination,
) {
  final km = haversineKm(
    startLat: origin.latitude,
    startLng: origin.longitude,
    endLat: destination.latitude,
    endLng: destination.longitude,
  );
  return RoadRoute(
    points: [
      LatLng(origin.latitude, origin.longitude),
      LatLng(destination.latitude, destination.longitude),
    ],
    steps: directionsSteps(
      startLat: origin.latitude,
      startLng: origin.longitude,
      endLat: destination.latitude,
      endLng: destination.longitude,
    ),
    distanceMeters: km * 1000,
    durationSeconds: (km / 18) * 3600,
    direct: true,
  );
}

Future<RoadRoute> getShortestRoadRoute(
  SimpleLocation origin,
  SimpleLocation destination,
) async {
  final coordinates = [
    '${origin.longitude},${origin.latitude}',
    '${destination.longitude},${destination.latitude}',
  ].join(';');
  final uri = Uri.https(
    'router.project-osrm.org',
    '/route/v1/driving/$coordinates',
    {
      'alternatives': '3',
      'steps': 'true',
      'overview': 'full',
      'geometries': 'geojson',
    },
  );
  final response = await http.get(uri).timeout(const Duration(seconds: 20));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Routing service failed (${response.statusCode}).');
  }
  final decoded = jsonDecode(response.body);
  if (decoded is! Map<String, dynamic> ||
      decoded['code'] != 'Ok' ||
      decoded['routes'] is! List ||
      (decoded['routes'] as List).isEmpty) {
    throw Exception('No road route found to this location.');
  }
  final routes = (decoded['routes'] as List)
      .whereType<Map<String, dynamic>>()
      .toList();
  if (routes.isEmpty) {
    throw Exception('The routing service returned no usable routes.');
  }
  routes.sort(
    (first, second) =>
        (first['distance'] as num).compareTo(second['distance'] as num),
  );
  final shortest = routes.first;
  final geometry = shortest['geometry'] as Map<String, dynamic>;
  final routePoints = (geometry['coordinates'] as List<dynamic>).map((pair) {
    final coords = pair as List<dynamic>;
    return LatLng(
      (coords[1] as num).toDouble(),
      (coords[0] as num).toDouble(),
    );
  }).toList();
  if (routePoints.isEmpty) {
    throw Exception('The routing service returned an empty route.');
  }

  final routeLegs = shortest['legs'] as List<dynamic>;
  final instructions = <String>[
    for (final leg in routeLegs)
      for (final step in leg['steps'] as List<dynamic>)
        _describeStep(step as Map<String, dynamic>),
  ];
  return RoadRoute(
    points: routePoints,
    steps: instructions,
    distanceMeters: (shortest['distance'] as num).toDouble(),
    durationSeconds: (shortest['duration'] as num).toDouble(),
  );
}

String _describeStep(Map<String, dynamic> step) {
  final maneuver = step['maneuver'] as Map<String, dynamic>? ?? {};
  final type = maneuver['type'] as String? ?? 'continue';
  final modifier = maneuver['modifier'] as String?;
  final roadName = (step['name'] as String? ?? '').trim();
  final road = roadName.isEmpty ? '' : ' onto $roadName';
  final action = switch (type) {
    'depart' => 'Head ${modifier ?? 'straight'}$road',
    'arrive' => 'Arrive at the destination',
    'roundabout' || 'rotary' =>
      'At the roundabout, take exit ${maneuver['exit'] ?? ''}$road',
    _ => '${_titleCase(type)}${modifier == null ? '' : ' $modifier'}$road',
  };
  final meters = (step['distance'] as num? ?? 0).round();
  final distance =
      meters < 1000 ? '$meters m' : '${(meters / 1000).toStringAsFixed(1)} km';
  return '$action · $distance';
}

String _titleCase(String value) => value.isEmpty
    ? 'Continue'
    : '${value[0].toUpperCase()}${value.substring(1)}';
