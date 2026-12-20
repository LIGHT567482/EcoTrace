import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';

/// Admin screen: the most recent pickup requests, shown as cards.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  List<CollectionRequest> requests = [];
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
      final data = await api.request('/requests/list/?page_size=100');
      final results = (data['results'] as List<dynamic>? ?? [])
          .map((e) => CollectionRequest.fromJson(e as Map<String, dynamic>))
          .toList();
      // Newest first, then keep only the most recent 20.
      final sorted = [...results]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      setState(() => requests = sorted.take(20).toList());
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (error.isNotEmpty) ErrorBanner(message: error),
          if (loading && requests.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!loading && requests.isEmpty && error.isEmpty)
            const EmptyView(message: 'No recent activity to show.'),
          if (!loading && requests.isNotEmpty) ...[
            const Text('Recent activity',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              'Showing the ${requests.length} most recent request(s).',
              style: const TextStyle(color: kMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
          ],
          ...requests.asMap().entries.map((entry) {
            final r = entry.value;
            return toneCard(
              tone: entry.key,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.reference,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        StatusChip(
                          status: r.status,
                          label: r.statusLabel.isNotEmpty ? r.statusLabel : r.status,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${r.requestType} · ${r.itemCount} items',
                      style: const TextStyle(color: kMuted, fontSize: 13),
                    ),
                    Text(
                      r.pickupAddress.isNotEmpty
                          ? r.pickupAddress
                          : (r.dropoffName ?? ''),
                      style: const TextStyle(color: kMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatDate(r.createdAt),
                      style: const TextStyle(color: kMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
