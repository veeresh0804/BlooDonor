import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/blood_group_badge.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../logic/hospital_provider.dart';
import 'leads_screen.dart';

class RequestDetailScreen extends StatelessWidget {
  const RequestDetailScreen({super.key, required this.request});
  final BloodRequest request;
  @override
  Widget build(BuildContext context) {
    final p = context.watch<HospitalProvider>();
    final current =
        p.requests.where((r) => r.id == request.id).firstOrNull ?? request;
    final open =
        current.status == RequestStatus.active ||
        current.status == RequestStatus.escalating;
    return Scaffold(
      appBar: AppBar(title: const Text('Request details')),
      body: LifePulsePage(
        maxWidth: 800,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LpHeader(
              eyebrow: 'Request record',
              title: 'Every unit matters.',
              subtitle:
                  'Review the request, its progress and recorded outcome.',
            ),
            LpCard(
              child: Column(
                children: [
                  Hero(
                    tag: 'request-blood-${request.id}',
                    child: BloodGroupBadge(
                      bloodGroup: current.bloodGroupLabel,
                      size: 80,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '${current.units} units requested',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      LpStatus(label: current.status.name.toUpperCase()),
                      LpStatus(
                        label: current.urgency.name.toUpperCase(),
                        icon: Icons.priority_high,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  LinearProgressIndicator(
                    value: current.units > 0
                        ? (current.unitsFulfilled / current.units).clamp(
                            0.0,
                            1.0,
                          )
                        : 0,
                    minHeight: 8,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${current.unitsFulfilled} of ${current.units} units recorded',
                  ),
                ],
              ),
            ),
            const LpSection(title: 'Request information'),
            LpCard(
              child: Column(
                children: [
                  _Info(
                    label: 'Posted',
                    value:
                        '${current.createdAt.day}/${current.createdAt.month}/${current.createdAt.year}',
                  ),
                  _Info(
                    label: 'Donors matched',
                    value: '${current.donorsNotified}',
                  ),
                  _Info(
                    label: 'Search radius',
                    value: '${current.currentRadiusKm} km',
                  ),
                  _Info(label: 'City', value: current.city),
                ],
              ),
            ),
            if (current.patientStory != null) ...[
              const LpSection(
                title: 'Patient context',
                subtitle: 'Handle this information confidentially.',
              ),
              LpCard(child: Text(current.patientStory!)),
            ],
            if (current.cancelReason != null) ...[
              const LpSection(title: 'Cancellation reason'),
              LpCard(child: Text(current.cancelReason!)),
            ],
            const SizedBox(height: 24),
            LpButton(
              label: 'View referrals',
              secondary: true,
              icon: Icons.people_outline,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => LeadsScreen(
                    requestId: current.id,
                    bloodGroup: current.bloodGroupLabel,
                  ),
                ),
              ),
            ),
            if (open) ...[
              const SizedBox(height: 24),
              LpButton(
                label: 'Cancel request',
                secondary: true,
                icon: Icons.cancel_outlined,
                onPressed: () => _cancel(context, p),
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Future<void> _cancel(BuildContext context, HospitalProvider p) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Why cancel this request?'),
        children: [
          for (final reason in [
            'Found blood elsewhere',
            'Patient condition changed',
            'Created by mistake',
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, reason),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(reason),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Keep request open'),
          ),
        ],
      ),
    );
    if (reason == null || !context.mounted) return;
    final cancelled = await p.cancelRequest(request.id, reason);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cancelled
              ? p.requestLoadError == null
                    ? 'Request cancelled.'
                    : 'Request cancelled. Refresh to see its latest status.'
              : 'Cancellation could not be confirmed. Refresh and try again.',
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    ),
  );
}
