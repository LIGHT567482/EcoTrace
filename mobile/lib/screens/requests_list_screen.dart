import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../core/widgets.dart';
import 'request_detail_screen.dart';

class RequestsListScreen extends StatefulWidget {
  final String scope;

  /// Shown instead of the plain empty-state text when there is nothing to
  /// list — used to give the home tabs useful default content.
  final Widget? placeholder;

  const RequestsListScreen({
    super.key,
    this.scope = 'mine',
    this.placeholder,
  });

  @override
  State<RequestsListScreen> createState() => _RequestsListScreenState();
}

class _RequestsListScreenState extends State<RequestsListScreen> {
  List<CollectionRequest> requests = [];
  bool loading = true;
  String error = '';
  String status = '';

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
      final params = <String, String>{'page_size': '100'};
      if (status.isNotEmpty) params['status'] = status;
      if (widget.scope == 'available') params['scope'] = 'available';
      if (widget.scope == 'incoming') params['status'] = 'IN_TRANSIT';
      if (widget.scope == 'all') params['status'] = '';
      final query = params.entries
          .where((e) => e.value.isNotEmpty)
          .map((e) => '${e.key}=${e.value}')
          .join('&');
      final data = await api.request('/requests/list/${query.isEmpty ? '' : '?$query'}');
      final results = (data['results'] as List<dynamic>? ?? [])
          .map((e) => CollectionRequest.fromJson(e as Map<String, dynamic>))
          .toList();
      setState(() => requests = results);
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
            widget.placeholder ??
                const EmptyView(message: 'No requests to show.'),
          ...requests.asMap().entries.map((entry) => _RequestCard(
                request: entry.value,
                tone: entry.key,
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          RequestDetailScreen(requestId: entry.value.id),
                    ),
                  );
                  load();
                },
              )),
        ],
      ),
    );
  }
}

class _RequestCard extends StatefulWidget {
  final CollectionRequest request;
  final VoidCallback onTap;
  final int tone;

  const _RequestCard({
    required this.request,
    required this.onTap,
    this.tone = 0,
  });

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return toneCard(
      tone: widget.tone,
      margin: const EdgeInsets.only(bottom: 10),
      // The card is one solid color. The info under the card is only
      // shown after the card is clicked (expanded).
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => expanded = !expanded),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: expanded
                        ? InkWell(
                            onTap: widget.onTap,
                            child: Text(
                              request.reference,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          )
                        : Text(
                            request.reference,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                  if (expanded)
                    StatusChip(
                      status: request.status,
                      label: request.statusLabel.isNotEmpty
                          ? request.statusLabel
                          : request.status,
                    ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 6),
                Text(
                  '${request.requestType} · ${request.itemCount} items',
                  style: const TextStyle(color: kMuted, fontSize: 13),
                ),
                Text(
                  request.pickupAddress.isNotEmpty
                      ? request.pickupAddress
                      : (request.dropoffName ?? ''),
                  style: const TextStyle(color: kMuted, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  formatDate(request.createdAt),
                  style: const TextStyle(color: kMuted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
