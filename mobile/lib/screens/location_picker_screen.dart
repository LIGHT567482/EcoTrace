import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../core/location.dart';
import '../core/map_layers.dart';
import '../core/widgets.dart';

/// Interactive map used to drop a pin for a pickup location.
///
/// Returns a [SimpleLocation] via `Navigator.pop` when the user confirms.
class LocationPickerScreen extends StatefulWidget {
  final double? initialLatitude;
  final double? initialLongitude;
  final String title;
  final bool restrictToKansanga;

  const LocationPickerScreen({
    super.key,
    this.initialLatitude,
    this.initialLongitude,
    this.title = 'Pick pickup location',
    this.restrictToKansanga = false,
  });

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  LatLng? selected;
  bool locating = false;
  bool satellite = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      final initial = LatLng(widget.initialLatitude!, widget.initialLongitude!);
      if (!widget.restrictToKansanga ||
          isWithinKansanga(
            latitude: initial.latitude,
            longitude: initial.longitude,
          )) {
        selected = initial;
      } else {
        error = 'This station is outside Kansanga. Choose a location inside '
            'the shaded area.';
      }
    }
  }

  void choosePoint(LatLng point) {
    if (widget.restrictToKansanga &&
        !isWithinKansanga(
          latitude: point.latitude,
          longitude: point.longitude,
        )) {
      setState(() {
        error = 'Stations can only be placed within the 2.5 km Kansanga area.';
      });
      return;
    }
    setState(() {
      selected = point;
      error = '';
    });
  }

  Future<void> useMyLocation() async {
    setState(() {
      locating = true;
      error = '';
    });
    final loc = await tryCurrentLocation();
    if (!mounted) return;
    if (loc == null) {
      setState(() {
        locating = false;
        error = 'Could not get your location. Check permissions and try '
            'again, or tap the map to drop a pin.';
      });
      return;
    }
    final point = LatLng(loc.latitude, loc.longitude);
    if (widget.restrictToKansanga &&
        !isWithinKansanga(
          latitude: point.latitude,
          longitude: point.longitude,
        )) {
      setState(() {
        locating = false;
        error = 'Your location is outside Kansanga. Move the map and select '
            'a station location inside the shaded area.';
      });
      return;
    }
    setState(() {
      selected = point;
      locating = false;
    });
  }

  void confirm() {
    final pin = selected;
    if (pin == null) return;
    Navigator.pop(context, SimpleLocation(pin.latitude, pin.longitude));
  }

  @override
  Widget build(BuildContext context) {
    final pin = selected;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ErrorBanner(message: error),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    pin == null
                        ? widget.restrictToKansanga
                            ? 'Tap or long-press inside the shaded Kansanga '
                                'area to drop a pin.'
                            : 'Tap or long-press the map to drop a pin, or use '
                            'your live location.'
                        : 'Pinned: ${pin.latitude.toStringAsFixed(5)}, '
                            '${pin.longitude.toStringAsFixed(5)}',
                    style: const TextStyle(color: kMuted, fontSize: 13),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: locating ? null : useMyLocation,
                  icon: locating
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location, size: 16),
                  label: const Text('My location'),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  options: MapOptions(
                    initialCenter: pin ??
                        const LatLng(kKansangaCentreLat, kKansangaCentreLng),
                    initialZoom: pin == null ? 13.5 : 16,
                    onTap: (_, point) => choosePoint(point),
                    onLongPress: (_, point) => choosePoint(point),
                  ),
                  children: [
                    baseMapLayer(satellite: satellite),
                if (widget.restrictToKansanga)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: const LatLng(
                          kKansangaCentreLat,
                          kKansangaCentreLng,
                        ),
                        radius: kKansangaRadiusKm * 1000,
                        useRadiusInMeter: true,
                        color: const Color(0x33128A52),
                        borderColor: const Color(0xFF128A52),
                        borderStrokeWidth: 2,
                      ),
                    ],
                  ),
                if (pin != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: pin,
                        width: 44,
                        height: 44,
                        child: const Icon(
                          Icons.location_pin,
                          size: 44,
                          color: Color(0xFFD93A2B),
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
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: pin == null ? null : confirm,
                  child: const Text('Use this location'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
