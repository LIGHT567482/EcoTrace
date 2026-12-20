import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/widgets.dart';

/// One audit log entry (as returned by the /audit-logs/ API).
class _AuditEntry {
  final int id;
  final String actorName;
  final String actorPhone;
  final String action;
  final String method;
  final String path;
  final int statusCode;
  final String createdAt;

  const _AuditEntry({
    required this.id,
    required this.actorName,
    required this.actorPhone,
    required this.action,
    required this.method,
    required this.path,
    required this.statusCode,
    required this.createdAt,
  });

  factory _AuditEntry.fromJson(Map<String, dynamic> json) => _AuditEntry(
        id: json['id'] as int? ?? 0,
        actorName: json['actor_name'] as String? ?? '',
        actorPhone: json['actor_phone'] as String? ?? '',
        action: json['action'] as String? ?? '',
        method: json['method'] as String? ?? '',
        path: json['path'] as String? ?? '',
        statusCode: (json['status_code'] as num?)?.toInt() ?? 0,
        createdAt: json['created_at'] as String? ?? '',
      );
}

/// Admin screen: the audit trail of the system.
class AuditTrailScreen extends StatefulWidget {
  const AuditTrailScreen({super.key});

  @override
  State<AuditTrailScreen> createState() => _AuditTrailScreenState();
}

class _AuditTrailScreenState extends State<AuditTrailScreen> {
  List<_AuditEntry> entries = [];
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
      final data = await api.request('/audit-logs/?page=1&page_size=20');
      final results = (data['results'] as List<dynamic>? ?? [])
          .map((e) => _AuditEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      setState(() => entries = results);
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
          if (loading && entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!loading && entries.isEmpty && error.isEmpty)
            const EmptyView(message: 'No audit entries to show.'),
          ...entries.asMap().entries.map((entry) {
            final e = entry.value;
            final ok = e.statusCode < 400;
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
                            e.actorName.isNotEmpty ? e.actorName : 'Unauthenticated',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        StatusChip(
                          status: ok ? 'PROCESSED' : 'CANCELLED',
                          label: ok ? 'Completed' : 'Not completed',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${e.actorPhone.isNotEmpty ? e.actorPhone : 'Unauthenticated'} · ${e.action}',
                      style: const TextStyle(color: kMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${e.method} ${e.path} · ${e.statusCode}',
                      style: const TextStyle(color: kMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatDate(e.createdAt),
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
