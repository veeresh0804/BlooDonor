import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/widgets/lifepulse.dart';

class HospitalPushSummary extends StatefulWidget {
  const HospitalPushSummary({
    super.key,
    required this.requestId,
    required this.refreshGeneration,
  });

  final String requestId;
  final int refreshGeneration;

  @override
  State<HospitalPushSummary> createState() => _HospitalPushSummaryState();
}

class _HospitalPushSummaryState extends State<HospitalPushSummary> {
  late Future<Map<String, dynamic>> _summary = _load();

  @override
  void didUpdateWidget(covariant HospitalPushSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshGeneration != widget.refreshGeneration ||
        oldWidget.requestId != widget.requestId) {
      _summary = _load();
    }
  }

  Future<Map<String, dynamic>> _load() async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('Sign-in required');
    final data = await client.rpc(
      'get_hospital_push_summary',
      params: {'p_request_id': widget.requestId},
    );
    if (client.auth.currentUser?.id != userId) {
      throw StateError('Account changed');
    }
    return Map<String, dynamic>.from(data as Map);
  }

  void _refresh() => setState(() => _summary = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _summary,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LpSkeleton(height: 144);
      }
      final summary = snapshot.data;
      final timestamp = summary?['observed_at'];
      final observedAt = timestamp is String
          ? DateTime.tryParse(timestamp)?.toLocal()
          : null;
      return LpCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Push delivery',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh push delivery',
                  icon: const Icon(Icons.refresh),
                  onPressed: _refresh,
                ),
              ],
            ),
            if (summary == null)
              const Text(
                'Could not load the delivery summary. Refresh to try again.',
              )
            else if (summary['events'] == 0)
              const Text('No push events are retained for this request.')
            else ...[
              const Text(
                'Counts are per device for retained events. Provider acceptance does not confirm delivery to a donor.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  LpStatus(label: "${summary['accepted']} accepted"),
                  LpStatus(label: "${summary['pending']} queued"),
                  LpStatus(label: "${summary['failed']} failed"),
                  LpStatus(label: "${summary['skipped']} skipped"),
                  LpStatus(label: "${summary['expired']} expired"),
                ],
              ),
              if (summary['awaiting_recipients'] is int &&
                  (summary['awaiting_recipients'] as int) > 0) ...[
                const SizedBox(height: 12),
                Text(
                  "${summary['awaiting_recipients']} push events awaiting recipient selection",
                ),
              ],
              if (observedAt != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Refreshed at ${TimeOfDay.fromDateTime(observedAt).format(context)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ],
        ),
      );
    },
  );
}
