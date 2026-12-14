import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/widgets/live_workspace_connection.dart';
import '../data/hospital_insights.dart';
import '../logic/hospital_provider.dart';

class HospitalAnalytics extends StatefulWidget {
  const HospitalAnalytics({super.key});

  @override
  State<HospitalAnalytics> createState() => _HospitalAnalyticsState();
}

class _HospitalAnalyticsState extends State<HospitalAnalytics> {
  Future<HospitalInsights>? _insights;
  String? _hospitalId;
  int? _refreshRevision;
  int _days = 30;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hospital = context.watch<HospitalProvider>();
    final hospitalId = hospital.profile?.id;
    final revision = LiveWorkspaceConnection.refreshRevisionOf(context);
    if (_hospitalId == hospitalId && _refreshRevision == revision) return;
    _hospitalId = hospitalId;
    _refreshRevision = revision;
    _insights = hospitalId == null ? null : hospital.getInsights(_days);
  }

  void _refresh(int days) {
    final hospital = context.read<HospitalProvider>();
    setState(() {
      _days = days;
      _insights = hospital.getInsights(days);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LifePulsePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LpHeader(
            eyebrow: 'Hospital insights',
            title: 'See the impact\nof your response.',
            subtitle: 'Request counts and recorded units for your hospital.',
          ),
          const SizedBox(height: 16),
          if (_insights == null)
            const LpEmptyState(
              icon: Icons.local_hospital_outlined,
              title: 'Hospital profile required',
              message: 'Open a hospital profile to view request insights.',
            )
          else ...[
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final days in const [30, 90, 365])
                  ChoiceChip(
                    label: Text('$days days'),
                    selected: _days == days,
                    onSelected: (selected) {
                      if (selected && _days != days) _refresh(days);
                    },
                  ),
                IconButton(
                  tooltip: 'Refresh insights',
                  onPressed: () => _refresh(_days),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FutureBuilder<HospitalInsights>(
              future: _insights,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LpSkeleton(height: 180);
                }
                final insights = snapshot.data;
                if (insights == null) {
                  return LpEmptyState(
                    icon: Icons.sync_problem,
                    title: 'Could not load insights',
                    message:
                        'Reload the report to see your hospital’s outcomes.',
                    onRetry: () => _refresh(_days),
                  );
                }
                return _InsightsReport(insights: insights);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _InsightsReport extends StatelessWidget {
  const _InsightsReport({required this.insights});
  final HospitalInsights insights;

  @override
  Widget build(BuildContext context) {
    final sorted = insights.groups.entries.toList()
      ..sort((a, b) {
        final count = b.value.compareTo(a.value);
        return count == 0 ? a.key.compareTo(b.key) : count;
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final width = c.maxWidth >= 760
                ? (c.maxWidth - 48) / 4
                : (c.maxWidth - 16) / 2;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final metric in [
                  (
                    value: '${insights.total}',
                    label: 'Total requests',
                    icon: Icons.folder_outlined,
                  ),
                  (
                    value: '${insights.fulfilled}',
                    label: 'Fulfilled',
                    icon: Icons.check_circle_outline,
                  ),
                  (
                    value: '${insights.open}',
                    label: 'Open requests',
                    icon: Icons.radar,
                  ),
                  (
                    value: '${insights.unitsRecorded}',
                    label: 'Recorded units',
                    icon: Icons.bloodtype_outlined,
                  ),
                ])
                  SizedBox(
                    width: width,
                    child: LpMetric(
                      value: metric.value,
                      label: metric.label,
                      icon: metric.icon,
                    ),
                  ),
              ],
            );
          },
        ),
        const LpSection(
          title: 'Demand by blood group',
          subtitle: 'Number of requests per recipient blood group.',
        ),
        if (sorted.isEmpty)
          const LpEmptyState(
            icon: Icons.bar_chart,
            title: 'No requests in this period',
            message: 'Choose a longer date range to see earlier requests.',
          )
        else
          LpCard(
            child: Column(
              children: [
                for (final group in sorted)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 48,
                          child: Text(
                            group.key,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: group.value / sorted.first.value,
                              minHeight: 10,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          '${group.value}',
                          semanticsLabel: '${group.value} requests',
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        const LpSection(
          title: 'Request outcomes',
          subtitle: 'Includes requests that are still in progress.',
        ),
        LpCard(
          child: Column(
            children: [
              _Outcome(
                label: 'Fulfilled',
                count: insights.fulfilled,
                total: insights.total,
              ),
              _Outcome(
                label: 'Open',
                count: insights.open,
                total: insights.total,
              ),
              _Outcome(
                label: 'Cancelled',
                count: insights.cancelled,
                total: insights.total,
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome({
    required this.label,
    required this.count,
    required this.total,
  });
  final String label;
  final int count, total;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text('$count', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(width: 16),
        SizedBox(
          width: 72,
          child: Text(
            total == 0 ? '—' : '${(count / total * 100).round()}%',
            textAlign: TextAlign.end,
          ),
        ),
      ],
    ),
  );
}
