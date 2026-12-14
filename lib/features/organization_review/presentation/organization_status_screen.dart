import 'package:flutter/material.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../data/organization_review_service.dart';
import 'organization_review_dialog.dart';

class OrganizationStatusScreen extends StatefulWidget {
  const OrganizationStatusScreen({
    super.key,
    required this.kind,
    required this.organizationId,
  });

  final OrganizationKind kind;
  final String organizationId;

  @override
  State<OrganizationStatusScreen> createState() =>
      _OrganizationStatusScreenState();
}

class _OrganizationStatusScreenState extends State<OrganizationStatusScreen> {
  final _service = const OrganizationReviewService();
  late Future<OrganizationReviewStatus> _status = _load();
  bool _saving = false;

  Future<OrganizationReviewStatus> _load() =>
      _service.loadStatus(widget.kind, widget.organizationId);

  void _refresh() => setState(() => _status = _load());

  Future<void> _submit(OrganizationReviewStatus status) async {
    if (_saving) return;
    final reference = await showOrganizationReviewInput(
      context,
      title: 'Submit organization for review',
      explanation:
          'Enter the registration or license reference from your organization’s official record. '
          'Only include an organization reference here.',
      label: 'Registration reference',
      action: 'Submit for review',
      maximumLength: 120,
      initialValue: status.reference,
    );
    if (!mounted || reference == null || _saving) return;
    setState(() => _saving = true);
    var message = 'Application submitted for review.';
    try {
      await _service.submit(widget.kind, widget.organizationId, reference);
    } catch (_) {
      message =
          'Could not confirm the application was saved. Refresh and try again.';
    }
    if (!mounted) return;
    setState(() {
      _status = _load();
      _saving = false;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.kind.label} verification'),
      actions: [
        IconButton(
          tooltip: 'Refresh verification',
          onPressed: _saving ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: LifePulsePage(
      maxWidth: 680,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LpHeader(
            eyebrow: 'Organization verification',
            title: 'Confirm your organization.',
            subtitle:
                'A reviewer checks your organization’s official registration.',
          ),
          const SizedBox(height: 20),
          FutureBuilder<OrganizationReviewStatus>(
            future: _status,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LpSkeleton();
              }
              final data = snapshot.data;
              if (data == null) {
                return LpEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Could not load verification',
                  message: 'Reload to check the current review status.',
                  onRetry: _refresh,
                );
              }
              final (label, description) = switch (data.status) {
                'approved' => (
                  'Verified',
                  'Your organization can use features that require verification.',
                ),
                'pending' when data.identityChanged => (
                  'Details changed',
                  'Submit again so the reviewer receives your current organization details.',
                ),
                'pending' => (
                  'Awaiting review',
                  'Your application is ready for a reviewer.',
                ),
                'rejected' => (
                  'Changes requested',
                  'Review the feedback before submitting another application.',
                ),
                'revoked' => (
                  'Verification revoked',
                  'You can submit again when your organization is ready for review.',
                ),
                _ => (
                  'Not submitted',
                  'Submit your organization details for review.',
                ),
              };
              return LpCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LpStatus(
                      label: label,
                      icon: data.status == 'approved'
                          ? Icons.verified_outlined
                          : Icons.info_outline,
                    ),
                    const SizedBox(height: 12),
                    Text(description),
                    if (data.updatedAt case final updated?) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Updated ${MaterialLocalizations.of(context).formatMediumDate(updated)}',
                      ),
                    ],
                    if (data.decisionNote case final note?) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Reviewer note',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(note),
                    ],
                    if (data.status != 'approved') ...[
                      const SizedBox(height: 16),
                      LpButton(
                        label: _saving
                            ? 'Submitting…'
                            : data.status == 'pending' && !data.identityChanged
                            ? 'Update registration reference'
                            : 'Submit for review',
                        icon: Icons.fact_check_outlined,
                        onPressed: _saving ? null : () => _submit(data),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    ),
  );
}
