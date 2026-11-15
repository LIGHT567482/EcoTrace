import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'widgets.dart';

const String kStreetTileUrl =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const String kSatelliteTileUrl =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
const String kStreetAttribution = 'OpenStreetMap contributors';
const String kSatelliteAttribution =
    'Esri, Maxar, Earthstar Geographics, and the GIS User Community';

/// One base layer at a time: street map for street names, satellite imagery
/// for seeing individual houses and compounds.
TileLayer baseMapLayer({required bool satellite}) {
  if (satellite) {
    return TileLayer(
      urlTemplate: kSatelliteTileUrl,
      userAgentPackageName: 'com.ecotrace.ecotrace',
      maxZoom: 19,
      maxNativeZoom: 19,
    );
  }
  return TileLayer(
    urlTemplate: kStreetTileUrl,
    userAgentPackageName: 'com.ecotrace.ecotrace',
  );
}

String baseMapAttribution({required bool satellite}) =>
    satellite ? kSatelliteAttribution : kStreetAttribution;

class MapTypeToggle extends StatelessWidget {
  final bool satellite;
  final ValueChanged<bool> onChanged;

  const MapTypeToggle({
    super.key,
    required this.satellite,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => onChanged(!satellite),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                satellite ? Icons.map_outlined : Icons.satellite_alt_outlined,
                size: 18,
                color: kBrandDark,
              ),
              const SizedBox(width: 6),
              Text(
                satellite ? 'Street map' : 'Satellite',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kBrandDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
