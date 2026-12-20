import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/geo.dart';
import '../core/models.dart';
import '../core/location.dart';
import '../core/session.dart';
import '../core/widgets.dart';
import 'directions_screen.dart';
import 'location_picker_screen.dart';
import 'map_screen.dart';

class DropOffsScreen extends StatefulWidget {
  const DropOffsScreen({super.key});

  @override
  State<DropOffsScreen> createState() => _DropOffsScreenState();
}

class _DropOffsScreenState extends State<DropOffsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _townController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();
  final _phoneController = TextEditingController();
  final _hoursController = TextEditingController();
  List<DropOffPoint> points = [];
  String error = '';
  String success = '';
  int? busyPointId;
  int? editingId;
  bool loading = true;
  bool saving = false;
  bool isActive = true;
  String query = '';
  String town = 'Kansanga';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final api = context.read<Session>().api;
      final data = await api.request(
        '/dropoff-points/?page_size=100',
      );
      final list = (data['results'] ?? data) as List<dynamic>;
      if (!mounted) return;
      setState(
        () {
          points = list
              .map((e) => DropOffPoint.fromJson(e as Map<String, dynamic>))
              .toList();
          town = 'Kansanga';
          error = '';
        },
      );
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _townController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _phoneController.dispose();
    _hoursController.dispose();
    super.dispose();
  }

  void startEdit(DropOffPoint point) {
    setState(() {
      editingId = point.id;
      _nameController.text = point.name;
      _addressController.text = point.address;
      _townController.text = point.town;
      _latitudeController.text = point.latitude?.toString() ?? '';
      _longitudeController.text = point.longitude?.toString() ?? '';
      _phoneController.text = point.phone;
      _hoursController.text = point.openingHours;
      isActive = point.isActive;
      error = '';
      success = '';
    });
  }

  void cancelEdit() {
    setState(() {
      editingId = null;
      _nameController.clear();
      _addressController.clear();
      _townController.clear();
      _latitudeController.clear();
      _longitudeController.clear();
      _phoneController.clear();
      _hoursController.clear();
      isActive = true;
      error = '';
    });
  }

  Future<void> pickStationLocation() async {
    final latitude = double.tryParse(_latitudeController.text);
    final longitude = double.tryParse(_longitudeController.text);
    final location = await Navigator.push<SimpleLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLatitude: latitude,
          initialLongitude: longitude,
          title: 'Pick station location',
          restrictToKansanga: true,
        ),
      ),
    );
    if (location == null || !mounted) return;
    setState(() {
      _latitudeController.text = location.latitude.toStringAsFixed(7);
      _longitudeController.text = location.longitude.toStringAsFixed(7);
      error = '';
    });
  }

  Future<void> savePoint() async {
    if (!_formKey.currentState!.validate()) return;
    final latitude = double.tryParse(_latitudeController.text);
    final longitude = double.tryParse(_longitudeController.text);
    if (latitude == null ||
        longitude == null ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      setState(() => error = 'Enter a valid latitude and longitude.');
      return;
    }
    if (!isWithinKansanga(latitude: latitude, longitude: longitude)) {
      setState(
        () => error = 'Drop-off points can only be added within Kansanga.',
      );
      return;
    }
    setState(() {
      error = '';
      success = '';
      saving = true;
    });
    try {
      final api = context.read<Session>().api;
      await api.request(
        editingId == null ? '/dropoff-points/' : '/dropoff-points/$editingId/',
        method: editingId == null ? 'POST' : 'PATCH',
        body: {
          'name': _nameController.text.trim(),
          'address': _addressController.text.trim(),
          'town': 'Kansanga',
          'latitude': latitude,
          'longitude': longitude,
          'phone': _phoneController.text.trim(),
          'opening_hours': _hoursController.text.trim(),
          'is_active': isActive,
        },
      );
      if (!mounted) return;
      setState(() {
        success = editingId == null
            ? 'Drop-off station added.'
            : 'Drop-off station updated.';
      });
      cancelEdit();
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> toggleActive(DropOffPoint point) async {
    setState(() {
      error = '';
      success = '';
      busyPointId = point.id;
    });
    try {
      final api = context.read<Session>().api;
      await api.request(
        '/dropoff-points/${point.id}/',
        method: 'PATCH',
        body: {'is_active': !point.isActive},
      );
      if (!mounted) return;
      setState(() => success =
          '${point.name} ${point.isActive ? 'deactivated' : 'activated'}.');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busyPointId = null);
    }
  }

  Future<void> deletePoint(DropOffPoint point) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${point.name}?'),
        content: const Text(
          'The station will be removed from every map and list. Past requests '
          'keep their history without a linked station.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF9B2F1C),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      error = '';
      success = '';
      busyPointId = point.id;
    });
    try {
      final api = context.read<Session>().api;
      await api.request('/dropoff-points/${point.id}/', method: 'DELETE');
      if (!mounted) return;
      if (editingId == point.id) cancelEdit();
      setState(() => success = '${point.name} deleted.');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busyPointId = null);
    }
  }

  Future<void> notifyRecyclers(DropOffPoint point) async {
    setState(() {
      error = '';
      success = '';
      busyPointId = point.id;
    });
    try {
      final api = context.read<Session>().api;
      final result = await api.request(
        '/dropoff-points/${point.id}/capacity-alert/',
        method: 'POST',
        body: {},
      ) as Map<String, dynamic>;
      if (!mounted) return;
      final count = result['notified'] as int? ?? 0;
      setState(() => success = '$count recycler(s) notified.');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busyPointId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (loading) return const Center(child: CircularProgressIndicator());
    final visible = points
        .where(
          (p) => query.trim().isEmpty ||
              '${p.name} ${p.address} ${p.phone}'
                  .toLowerCase()
                  .contains(query.trim().toLowerCase()),
        )
        .toList();
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            user?.isAdmin == true
                ? 'Manage drop-off stations'
                : '$town drop-off points',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Fixed, certified locations where e-waste can be handed over.',
            style: TextStyle(color: kMuted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (error.isNotEmpty) ErrorBanner(message: error),
          if (success.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(success, style: const TextStyle(color: kBrandDark)),
            ),
          if (user?.isAdmin == true) _stationForm(),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Search stations',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
            onChanged: (value) => setState(() => query = value),
          ),
          const SizedBox(height: 12),
          ...visible.asMap().entries.map((entry) {
            final p = entry.value;
            return toneCard(
              tone: entry.key,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${p.address} · ${p.town}',
                      style: const TextStyle(color: kMuted, fontSize: 13),
                    ),
                    if (p.latitude != null && p.longitude != null)
                      Text(
                        'Fixed map position: '
                        '${p.latitude!.toStringAsFixed(5)}, '
                        '${p.longitude!.toStringAsFixed(5)}',
                        style: const TextStyle(color: kMuted, fontSize: 11.5),
                      ),
                    if (!p.isActive)
                      const Text('Inactive', style: TextStyle(color: kMuted)),
                    if (p.openingHours.isNotEmpty)
                      Text(
                        'Hours: ${p.openingHours}',
                        style: const TextStyle(color: kMuted, fontSize: 13),
                      ),
                    if (p.phone.isNotEmpty)
                      Text(
                        'Phone: ${p.phone}',
                        style: const TextStyle(color: kMuted, fontSize: 13),
                      ),
                    if (p.isActive &&
                        p.latitude != null &&
                        p.longitude != null &&
                        p.town.trim().toLowerCase() == 'kansanga' &&
                        isWithinKansanga(
                          latitude: p.latitude!,
                          longitude: p.longitude!,
                        ))
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 4,
                          children: [
                            TextButton.icon(
                              icon: const Icon(Icons.map_outlined, size: 18),
                              label: const Text('Open in map'),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(title: Text(p.name)),
                                    body: MapScreen(
                                      pointId: p.id,
                                      latitude: p.latitude,
                                      longitude: p.longitude,
                                      name: p.name,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.directions, size: 18),
                              label: const Text('Directions'),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DirectionsScreen(
                                    destinationLatitude: p.latitude!,
                                    destinationLongitude: p.longitude!,
                                    destinationLabel: p.name,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (p.town.trim().toLowerCase() != 'kansanga' ||
                        (p.latitude != null &&
                            p.longitude != null &&
                            !isWithinKansanga(
                              latitude: p.latitude!,
                              longitude: p.longitude!,
                            )))
                      const Text(
                        'Outside Kansanga map coverage',
                        style: TextStyle(color: kMuted, fontSize: 12),
                      )
                    else if (p.isActive)
                      const Text(
                        'No fixed map location yet - set one in the station form.',
                        style: TextStyle(color: kMuted, fontSize: 12),
                      ),
                    if (user?.isAdmin == true) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => startEdit(p),
                            child: const Text('Edit'),
                          ),
                          OutlinedButton(
                            onPressed: busyPointId == p.id
                                ? null
                                : () => toggleActive(p),
                            child: Text(p.isActive ? 'Deactivate' : 'Activate'),
                          ),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF9B2F1C),
                            ),
                            onPressed: busyPointId == p.id
                                ? null
                                : () => deletePoint(p),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                    if (user?.isCollector == true) ...[
                      if (user!.town.toLowerCase() != p.town.toLowerCase())
                        const SizedBox.shrink()
                      else ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: busyPointId == p.id
                                ? null
                                : () => notifyRecyclers(p),
                            icon: const Icon(Icons.local_shipping_outlined),
                            label: Text(
                              busyPointId == p.id
                                  ? 'Sending alert…'
                                  : 'Notify recyclers: point is full',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            );
          }),
          if (visible.isEmpty && error.isEmpty)
            EmptyView(
              message: points.isEmpty
                  ? 'No drop-off points listed yet.'
                  : 'No stations match your search.',
            ),
        ],
      ),
    );
  }

  Widget _stationForm() {
    return toneCard(
      tone: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                editingId == null
                    ? 'Add drop-off station'
                    : 'Edit drop-off station',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 8),
              _input(_nameController, 'Station name'),
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('Town: Kansanga'),
                ),
              ),
              _input(_addressController, 'Address'),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: pickStationLocation,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    _latitudeController.text.isEmpty
                        ? 'Choose fixed position on map'
                        : 'Change fixed position on map',
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Saved stations keep this exact position for every user on '
                  'the in-app Kansanga map.',
                  style: TextStyle(color: kMuted, fontSize: 11.5),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _input(
                      _latitudeController,
                      'Latitude',
                      readOnly: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _input(
                      _longitudeController,
                      'Longitude',
                      readOnly: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                    ),
                  ),
                ],
              ),
              _input(_phoneController, 'Phone', isRequired: false),
              _input(_hoursController, 'Opening hours', isRequired: false),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active on public maps and lists'),
                value: isActive,
                onChanged: (value) => setState(() => isActive = value ?? true),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: saving ? null : savePoint,
                    child: Text(
                      saving
                          ? 'Saving…'
                          : editingId == null
                              ? 'Add station'
                              : 'Save changes',
                    ),
                  ),
                  if (editingId != null)
                    TextButton(
                      onPressed: cancelEdit,
                      child: const Text('Cancel'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    bool isRequired = true,
    TextInputType? keyboardType,
    bool readOnly = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: readOnly,
        decoration: InputDecoration(labelText: label, isDense: true),
        validator: isRequired
            ? (value) => value == null || value.trim().isEmpty ? 'Required' : null
            : null,
      ),
    );
  }
}
