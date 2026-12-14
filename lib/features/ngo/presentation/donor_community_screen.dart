import 'package:flutter/material.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../data/ngo_service.dart';
import 'ngo_camp_card.dart';
import 'ngo_forms.dart';

class DonorCommunityScreen extends StatefulWidget {
  const DonorCommunityScreen({super.key});

  @override
  State<DonorCommunityScreen> createState() => _DonorCommunityScreenState();
}

class _DonorCommunityScreenState extends State<DonorCommunityScreen> {
  final _actions = NgoActions();
  late Future<DonorCommunity> _community = _actions.loadCommunity();
  bool _leaving = false;

  void _refresh() => setState(() => _community = _actions.loadCommunity());

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _join() async {
    final joined = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DonorInvitationDialog(actions: _actions),
    );
    if (!mounted || joined != true) return;
    _message('You joined the organization.');
    _refresh();
  }

  Future<void> _leave(NgoMembership membership) async {
    if (_leaving) return;
    final confirmed = await confirmNgoAction(
      context,
      title: 'Leave ${membership.name}?',
      message: 'You’ll need a new invitation to join again.',
      confirmLabel: 'Leave organization',
    );
    if (!mounted || !confirmed) return;
    setState(() => _leaving = true);
    try {
      await _actions.leaveOrganization(membership.ngoId);
      if (!mounted) return;
      _message('You left the organization.');
      _refresh();
    } catch (_) {
      if (mounted) _message('Could not leave the organization. Try again.');
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Community organizations'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _leaving ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<DonorCommunity>(
      future: _community,
      builder: (context, snapshot) => LifePulsePage(
        maxWidth: 800,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'Community',
              title: 'Organizations and camps',
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LpSkeleton(height: 112)
            else if (snapshot.data case final community?) ...[
              const LpSection(title: 'My memberships'),
              LpButton(
                label: 'Use an invitation',
                onPressed: _leaving ? null : _join,
                icon: Icons.person_add_outlined,
              ),
              const SizedBox(height: 12),
              if (community.memberships.isEmpty)
                const LpEmptyState(
                  icon: Icons.groups_outlined,
                  title: 'No memberships yet',
                  message: 'Use the invitation code an organization gives you.',
                ),
              for (final membership in community.memberships)
                LpCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        membership.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (!membership.hasConsent)
                        const Text(
                          'Recorded membership. Accept a new invitation to confirm it.',
                        )
                      else if (membership.joinedAt case final joined?)
                        Text(
                          'Joined ${MaterialLocalizations.of(context).formatMediumDate(joined.toLocal())}',
                        ),
                      TextButton(
                        onPressed: _leaving ? null : () => _leave(membership),
                        child: const Text('Leave organization'),
                      ),
                    ],
                  ),
                ),
              const LpSection(title: 'Upcoming donation camps'),
              if (community.camps.isEmpty)
                const LpEmptyState(
                  icon: Icons.event_outlined,
                  title: 'No upcoming camps',
                  message:
                      'Published camps from verified organizations appear here.',
                ),
              for (final camp in community.camps) NgoCampCard(camp: camp),
            ] else
              LpEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load community organizations',
                message: 'Check your connection and try again.',
                onRetry: _refresh,
              ),
          ],
        ),
      ),
    ),
  );
}

class _DonorInvitationDialog extends StatefulWidget {
  const _DonorInvitationDialog({required this.actions});

  final NgoActions actions;

  @override
  State<_DonorInvitationDialog> createState() => _DonorInvitationDialogState();
}

class _DonorInvitationDialogState extends State<_DonorInvitationDialog> {
  static final _codeFormat = RegExp(
    r'^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$',
    caseSensitive: false,
  );

  String _code = '';
  String? _error;
  NgoInvitation? _invitation;
  bool _working = false;

  Future<void> _submit() async {
    if (_working) return;
    final invitation = _invitation;
    if (invitation == null && !_codeFormat.hasMatch(_code)) {
      setState(() => _error = 'Enter the full invitation code.');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      if (invitation == null) {
        final result = await widget.actions.getInvitation(_code);
        if (!mounted) return;
        setState(() {
          _invitation = result;
          if (result == null)
            _error = 'This invitation is no longer available.';
        });
      } else {
        await widget.actions.acceptInvitation(invitation.ngoId, _code);
        if (mounted) Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not confirm the invitation. Check the code and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_working,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Organization invitation'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            decoration: const InputDecoration(labelText: 'Invitation code'),
            autocorrect: false,
            enableSuggestions: false,
            readOnly: _working,
            onChanged: (value) => setState(() {
              _code = value.trim();
              _error = null;
              _invitation = null;
            }),
          ),
          if (_invitation case final invitation?) ...[
            const SizedBox(height: 16),
            Text(
              invitation.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'By joining, you share your display name and join date with the organization owner. You can leave at any time.',
            ),
          ],
          if (_error case final message?) ...[
            const SizedBox(height: 12),
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _working ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _working ? null : _submit,
          child: Text(
            _working
                ? 'Please wait…'
                : (_invitation == null
                      ? 'Find organization'
                      : 'Join organization'),
          ),
        ),
      ],
    ),
  );
}
