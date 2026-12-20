import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/widgets.dart';

/// Admin screen: view and update the reward policy.
class RewardPolicyScreen extends StatefulWidget {
  const RewardPolicyScreen({super.key});

  @override
  State<RewardPolicyScreen> createState() => _RewardPolicyScreenState();
}

class _RewardPolicyScreenState extends State<RewardPolicyScreen> {
  Map<String, dynamic> policy = {};
  bool loading = true;
  String error = '';
  String success = '';
  bool saving = false;

  final TextEditingController _minPoints = TextEditingController();
  final TextEditingController _ugxPerPoint = TextEditingController();
  final TextEditingController _pickupPercent = TextEditingController();
  final TextEditingController _dropoffPercent = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _minPoints.dispose();
    _ugxPerPoint.dispose();
    _pickupPercent.dispose();
    _dropoffPercent.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final api = context.read<Session>().api;
      final data = await api.request('/wallet/policy/');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      setState(() {
        policy = map;
        _minPoints.text = '${map['minimum_redemption_points'] ?? 1000}';
        _ugxPerPoint.text = '${map['ugx_per_point'] ?? 1}';
        _pickupPercent.text = '${map['pickup_points_percent'] ?? 50}';
        _dropoffPercent.text = '${map['dropoff_points_percent'] ?? 100}';
      });
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save() async {
    final min = int.tryParse(_minPoints.text.trim());
    final ugx = double.tryParse(_ugxPerPoint.text.trim());
    final pickup = int.tryParse(_pickupPercent.text.trim());
    final dropoff = int.tryParse(_dropoffPercent.text.trim());
    if (min == null ||
        ugx == null ||
        pickup == null ||
        dropoff == null ||
        min < 1 ||
        ugx <= 0 ||
        pickup < 0 ||
        pickup > 100 ||
        dropoff < 0 ||
        dropoff > 100 ||
        pickup >= dropoff) {
      setState(() => error = 'Check the values: points must be positive, '
          'rates between 0 and 100, and pickup below drop-off.');
      return;
    }
    setState(() {
      saving = true;
      error = '';
      success = '';
    });
    try {
      final api = context.read<Session>().api;
      await api.request('/wallet/policy/', method: 'PATCH', body: {
        'minimum_redemption_points': min,
        'ugx_per_point': ugx,
        'pickup_points_percent': pickup,
        'dropoff_points_percent': dropoff,
      });
      await _load();
      setState(() => success = 'Reward policy saved.');
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Rewards policy',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text(
          'Set the point value, the redemption minimum, and the '
          'collection method rates.',
          style: TextStyle(color: kMuted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        if (error.isNotEmpty) ErrorBanner(message: error),
        if (success.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFD8F3E3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(success, style: const TextStyle(color: kBrandDark)),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _minPoints,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Minimum points per redemption',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _ugxPerPoint,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'UGX value per point',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pickupPercent,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Pickup points rate (%)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _dropoffPercent,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Drop-off points rate (%)',
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: saving ? null : _save,
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save reward policy'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
