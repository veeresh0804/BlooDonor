import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/appearance_action.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../../auth/logic/auth_provider.dart';
import '../../emergency_contact/presentation/emergency_contact_consent_screen.dart';
import '../../organization_review/data/organization_review_service.dart';
import '../../organization_review/presentation/organization_review_queue.dart';
import '../../organization_review/presentation/organization_status_screen.dart';
import '../data/ngo_service.dart';
import 'ngo_camp_card.dart';
import 'ngo_forms.dart';

class NgoHome extends StatefulWidget {
  const NgoHome({super.key, this.service});

  final NgoService? service;

  @override
  State<NgoHome> createState() => _NgoHomeState();
}

class _NgoHomeState extends State<NgoHome> {
  late final NgoService _service = widget.service ?? NgoService();
  final _actions = NgoActions();
  late Future<NgoWorkspace?> _workspace = _service.loadWorkspace();
  bool _working = false;

  Future<void> _refresh() async {
    final pending = _service.loadWorkspace();
    setState(() {
      _workspace = pending;
    });
    try {
      await pending;
    } catch (_) {
      // FutureBuilder presents the failure and retry action.
    }
  }

  Future<void> _signOut() async {
    try {
      await context.read<AuthProvider>().signOut();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Try again.')),
      );
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _enroll() async {
    if (await showNgoEnrollment(context, _actions) == true && mounted) {
      _message('Organization profile saved.');
      await _refresh();
    }
  }

  Future<void> _openVerification(String id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => OrganizationStatusScreen(
          kind: OrganizationKind.ngo,
          organizationId: id,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _publish(NgoWorkspace workspace, String ngoId) async {
    if (await showNgoCampForm(context, _actions, workspace, ngoId) == true &&
        mounted) {
      _message('Camp published.');
      await _refresh();
    }
  }

  Future<void> _mutate(
    Future<void> Function() action,
    String success,
    String failure,
  ) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action();
      if (!mounted) return;
      _message(success);
      await _refresh();
    } catch (_) {
      if (mounted) _message(failure);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _cancelCamp(String ngoId, NgoCamp camp) async {
    final accepted = await confirmNgoAction(
      context,
      title: 'Cancel this camp?',
      message: '“${camp.title}” will be removed from the upcoming camps list.',
      confirmLabel: 'Cancel camp',
    );
    if (!accepted || !mounted) return;
    await _mutate(
      () => _actions.cancelCamp(ngoId, camp.id!),
      'Camp cancelled.',
      'Could not cancel the camp. Try again.',
    );
  }

  Future<void> _removeMember(String ngoId, NgoMember member) async {
    final accepted = await confirmNgoAction(
      context,
      title: 'Remove member?',
      message:
          '${member.name ?? 'This donor'} will be removed from your organization.',
      confirmLabel: 'Remove member',
    );
    if (!accepted || !mounted) return;
    await _mutate(
      () => _actions.removeMember(ngoId, member.donorId),
      'Member removed.',
      'Could not remove the member. Try again.',
    );
  }

  Future<void> _invite(String ngoId) async {
    if (_working) return;
    final confirmed = await confirmNgoAction(
      context,
      title: 'Create a member invitation?',
      message:
          'This replaces any unused invitation. Share the new code only with the donor you want to invite.',
      confirmLabel: 'Create invitation',
    );
    if (!confirmed || !mounted) return;
    setState(() => _working = true);
    try {
      final code = await _actions.createInvitation(ngoId);
      if (!mounted) return;
      final copied = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Member invitation'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('A donor can use this code once within 24 hours.'),
              const SizedBox(height: 12),
              SelectableText(code),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Copy code'),
            ),
          ],
        ),
      );
      if (copied == true && mounted) {
        await Clipboard.setData(ClipboardData(text: code));
        if (mounted) _message('Invitation code copied.');
      }
    } catch (_) {
      if (mounted) _message('Could not finish sharing the invitation.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('NGO workspace'),
      actions: [
        const AppearanceAction(),
        const OrganizationReviewerAction(),
        const EmergencyContactConsentAction(),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _working ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Sign out',
          onPressed: _signOut,
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: FutureBuilder<NgoWorkspace?>(
      future: _workspace,
      builder: (context, snapshot) => LifePulsePage(
        maxWidth: 800,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'Community organizations',
              title: 'Your organization',
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LpSkeleton(height: 112)
            else if (snapshot.hasError)
              LpEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load your organization',
                message: 'Check your connection and try again.',
                onRetry: _refresh,
              )
            else if (snapshot.data case final workspace?) ...[
              LpCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workspace.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (workspace.city case final city?) Text(city),
                    const SizedBox(height: 12),
                    LpStatus(
                      label: workspace.verified ? 'Verified' : 'Not verified',
                      icon: workspace.verified
                          ? Icons.verified_outlined
                          : Icons.info_outline,
                    ),
                    if (!workspace.verified) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Publication and member invitations open once your organization is verified.',
                      ),
                    ],
                    if (workspace.id case final id?) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _working
                            ? null
                            : () => _openVerification(id),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('Verification status'),
                      ),
                    ],
                  ],
                ),
              ),
              const LpSection(title: 'Camp records'),
              if (workspace.verified && workspace.id != null) ...[
                LpButton(
                  label: 'Publish a camp',
                  icon: Icons.add,
                  onPressed: _working
                      ? null
                      : () => _publish(workspace, workspace.id!),
                ),
                const SizedBox(height: 12),
              ],
              if (workspace.camps.isEmpty)
                const LpEmptyState(
                  icon: Icons.event_outlined,
                  title: 'No camps recorded',
                  message: 'Camp records for your organization appear here.',
                ),
              for (final camp in workspace.camps) ...[
                NgoCampCard(
                  camp: camp,
                  organizationVerified: workspace.verified,
                  onCancel:
                      !_working &&
                          workspace.id != null &&
                          camp.id != null &&
                          camp.cancelledAt == null &&
                          !camp.date.isBefore(
                            DateUtils.dateOnly(DateTime.now()),
                          )
                      ? () => _cancelCamp(workspace.id!, camp)
                      : null,
                ),
                const SizedBox(height: 12),
              ],
              if (workspace.id case final ngoId?) ...[
                const LpSection(title: 'Organization members'),
                if (workspace.verified) ...[
                  LpButton(
                    label: 'Create donor invitation',
                    icon: Icons.person_add_outlined,
                    onPressed: _working ? null : () => _invite(ngoId),
                  ),
                  const SizedBox(height: 12),
                ],
                if (workspace.members.isEmpty)
                  const LpEmptyState(
                    icon: Icons.people_outline,
                    title: 'No members yet',
                    message:
                        'Donors appear here after they accept an invitation.',
                  ),
                for (final member in workspace.members)
                  LpCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.hasConsent
                              ? (member.name ?? 'Donor')
                              : 'Unconfirmed membership',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (member.hasConsent && member.joinedAt != null)
                          Text(
                            'Joined ${MaterialLocalizations.of(context).formatMediumDate(member.joinedAt!.toLocal())}',
                          ),
                        TextButton(
                          onPressed: _working
                              ? null
                              : () => _removeMember(ngoId, member),
                          child: const Text('Remove member'),
                        ),
                      ],
                    ),
                  ),
              ],
            ] else
              LpCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No organization profile linked',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Set up an organization profile for this account.',
                    ),
                    const SizedBox(height: 12),
                    LpButton(
                      label: 'Create profile',
                      icon: Icons.groups_outlined,
                      onPressed: _enroll,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
