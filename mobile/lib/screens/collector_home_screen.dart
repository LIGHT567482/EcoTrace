import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/widgets.dart';
import 'request_detail_screen.dart';

const Set<String> _collectedStatuses = {
  'COLLECTED',
  'IN_TRANSIT',
  'RECEIVED',
  'PROCESSED',
  'REJECTED',
};

const Set<String> _activeStatuses = {'ASSIGNED', 'COLLECTED', 'IN_TRANSIT'};

/// Collector landing page: workload overview and analytics, separate from the
/// Activity tab which remains the searchable task list.
class CollectorHomeScreen extends StatefulWidget {
  final VoidCallback onBrowseAvailable;
  final VoidCallback onOpenActivity;
  final VoidCallback onOpenMap;

  const CollectorHomeScreen({
    super.key,
    required this.onBrowseAvailable,
    required this.onOpenActivity,
    required this.onOpenMap,
  });

  @override
  State<CollectorHomeScreen> createState() => _CollectorHomeScreenState();
}

class _CollectorHomeScreenState extends State<CollectorHomeScreen> {
  List<CollectionRequest> mine = [];
  int mineCount = 0;
  int availableCount = 0;
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final api = context.read<Session>().api;
      final responses = await Future.wait([
        api.request('/requests/list/?page_size=100'),
        api.request('/requests/list/?scope=available&page_size=100'),
      ]);
      final mineData = responses[0] as Map<String, dynamic>;
      final availableData = responses[1] as Map<String, dynamic>;
      final results = (mineData['results'] as List<dynamic>? ?? [])
          .map((e) => CollectionRequest.fromJson(e as Map<String, dynamic>))
          .toList();
      availableCount = (availableData['count'] as int?) ??
          (availableData['results'] as List<dynamic>? ?? []).length;
      if (!mounted) return;
      setState(() {
        mine = results;
        mineCount = (mineData['count'] as int?) ?? results.length;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  int _statusCount(String status) =>
      mine.where((request) => request.status == status).length;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    final ready = _statusCount('ASSIGNED');
    final collected = _statusCount('COLLECTED');
    final inTransit = _statusCount('IN_TRANSIT');
    final received = _statusCount('RECEIVED');
    final processed = _statusCount('PROCESSED');
    final completed = received + processed;
    final items = mine.fold<int>(0, (sum, request) => sum + request.itemCount);
    final collectedKg = mine
        .where((request) => _collectedStatuses.contains(request.status))
        .fold<double>(
          0,
          (sum, request) => sum + (request.measuredWeightKg ?? 0),
        );
    final active = mine
        .where((request) => _activeStatuses.contains(request.status))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Collector home${user?.fullName.isNotEmpty == true ? ', ${user!.fullName}' : ''}',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Your workload, pickup opportunities and collection analytics.',
            style: TextStyle(color: kMuted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (error.isNotEmpty) ErrorBanner(message: error),
          if (loading && mine.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!(loading && mine.isEmpty)) ...[
            _hero(context),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.75,
              children: [
                _MetricTile(
                  icon: Icons.assignment_turned_in_outlined,
                  label: 'Assigned requests',
                  value: '$mineCount',
                  tone: 0,
                ),
                _MetricTile(
                  icon: Icons.pending_actions_outlined,
                  label: 'Ready to collect',
                  value: '$ready',
                  accent: kAmber,
                  tone: 1,
                ),
                _MetricTile(
                  icon: Icons.local_shipping_outlined,
                  label: 'In progress',
                  value: '${collected + inTransit}',
                  accent: const Color(0xFF1F6FBD),
                  tone: 2,
                ),
                _MetricTile(
                  icon: Icons.search,
                  label: 'Available pickups',
                  value: '$availableCount',
                  accent: kBrand,
                  tone: 3,
                ),
                _MetricTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Items to collect',
                  value: '$items',
                  tone: 4,
                ),
                _MetricTile(
                  icon: Icons.scale_outlined,
                  label: 'E-waste collected',
                  value: '${collectedKg.toStringAsFixed(1)} kg',
                  tone: 5,
                ),
                _MetricTile(
                  icon: Icons.verified_outlined,
                  label: 'Completed',
                  value: '$completed',
                  accent: kBrandDark,
                  tone: 0,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _pipelineCard(ready, collected, inTransit, received, processed),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Active jobs',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onOpenActivity,
                  child: const Text('All activity'),
                ),
              ],
            ),
            if (active.isEmpty)
              toneCard(
                tone: 1,
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'No active jobs right now. Browse available pickups to '
                    'claim your next collection.',
                    style: TextStyle(color: kMuted, fontSize: 13),
                  ),
                ),
              )
            else
              ...active.take(5).toList().asMap().entries.map(
                    (entry) => _ActiveJobCard(
                      request: entry.value,
                      tone: entry.key,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RequestDetailScreen(
                              requestId: entry.value.id,
                            ),
                          ),
                        );
                        load();
                      },
                    ),
                  ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: widget.onBrowseAvailable,
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Browse pickups'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onOpenActivity,
                  icon: const Icon(Icons.timeline, size: 18),
                  label: const Text('Activity'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onOpenMap,
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Map'),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }

  Widget _hero(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [kBrandDark, kBrand],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Available pickups nearby',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$availableCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Waiting for a certified collector',
                  style: TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: kBrandDark,
                  ),
                  onPressed: widget.onBrowseAvailable,
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Browse pickups'),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.local_shipping_outlined,
            color: Colors.white24,
            size: 72,
          ),
        ],
      ),
    );
  }

  Widget _pipelineCard(
    int ready,
    int collected,
    int inTransit,
    int received,
    int processed,
  ) {
    final total = mine.isEmpty ? 1 : mine.length;
    return toneCard(
      tone: 1,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Collection pipeline',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            const Text(
              'Where your assigned jobs currently sit.',
              style: TextStyle(color: kMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            _PipelineRow(
              label: 'Ready to collect',
              value: ready,
              total: total,
              color: kAmber,
            ),
            _PipelineRow(
              label: 'Collected',
              value: collected,
              total: total,
              color: const Color(0xFF128A52),
            ),
            _PipelineRow(
              label: 'In transit',
              value: inTransit,
              total: total,
              color: const Color(0xFF1F6FBD),
            ),
            _PipelineRow(
              label: 'Received',
              value: received,
              total: total,
              color: const Color(0xFF0F5F8A),
            ),
            _PipelineRow(
              label: 'Processed',
              value: processed,
              total: total,
              color: const Color(0xFF0C6B3F),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final int tone;

  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    this.accent = kBrandDark,
    this.tone = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardColor(tone),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorderColor(tone)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 18, color: accent),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _PipelineRow extends StatelessWidget {
  final String label;
  final int value;
  final int total;
  final Color color;

  const _PipelineRow({
    required this.label,
    required this.value,
    required this.total,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = (value / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              Text(
                '$value',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              backgroundColor: kSurface,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveJobCard extends StatelessWidget {
  final CollectionRequest request;
  final VoidCallback onTap;
  final int tone;

  const _ActiveJobCard({
    required this.request,
    required this.onTap,
    this.tone = 0,
  });

  @override
  Widget build(BuildContext context) {
    return toneCard(
      tone: tone,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            request.reference,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusChip(
                          status: request.status,
                          label: request.statusLabel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${request.itemCount} item(s) · '
                      '${request.pickupAddress.isNotEmpty ? request.pickupAddress : (request.dropoffName ?? request.consumerName)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kMuted, fontSize: 12.5),
                    ),
                    if (request.measuredWeightKg != null)
                      Text(
                        '${request.measuredWeightKg!.toStringAsFixed(2)} kg recorded',
                        style: const TextStyle(color: kMuted, fontSize: 11.5),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: kMuted),
            ],
          ),
        ),
      ),
    );
  }
}
