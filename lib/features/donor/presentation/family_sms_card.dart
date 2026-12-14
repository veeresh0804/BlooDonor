import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../../emergency_contact/presentation/emergency_contact_consent_screen.dart';

class FamilySmsCard extends StatefulWidget {
  const FamilySmsCard({super.key, required this.requestId});

  final String requestId;

  @override
  State<FamilySmsCard> createState() => _FamilySmsCardState();
}

class _FamilySmsCardState extends State<FamilySmsCard> {
  late Future<Map<String, dynamic>> _contact = _loadContact();
  bool _sending = false;
  String? _feedback;

  Future<Map<String, dynamic>> _loadContact() async {
    final response = await Supabase.instance.client.rpc(
      'get_family_sms_status',
      params: {'p_request_id': widget.requestId},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  void _reload() => setState(() => _contact = _loadContact());

  Future<void> _confirmSend(String recipient, String lastFour) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ask your emergency contact to check in?'),
        content: Text(
          'An SMS will ask your contact ending in $lastFour to call you. '
          'Only send this if they have agreed to receive your alerts.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I have consent. Send SMS'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _sending) return;
    setState(() {
      _sending = true;
      _feedback = null;
    });
    var feedback = 'Could not confirm the SMS request.';
    try {
      final result = await Supabase.instance.client.functions.invoke(
        'send-sms',
        body: {
          'request_id': widget.requestId,
          'recipient_id': recipient,
          'consent': true,
        },
      );
      final data = result.data;
      if (data is Map) {
        feedback = switch (data['status']) {
          'submitted' => 'The SMS provider accepted your request.',
          'limited' => 'The daily SMS limit has been reached.',
          'already_requested' =>
            'An SMS was already requested for this journey.',
          'rejected' => 'The provider rejected the SMS request.',
          'unavailable' => 'This contact is no longer available for SMS.',
          _ => feedback,
        };
      }
    } catch (_) {
      // Re-read the saved attempt even when the response was lost.
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _feedback = feedback;
      _contact = _loadContact();
    });
  }

  @override
  Widget build(BuildContext context) => LpCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Emergency contact SMS',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'If you need urgent help, call your local emergency service.',
        ),
        const SizedBox(height: 12),
        FutureBuilder<Map<String, dynamic>>(
          future: _contact,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LpSkeleton(height: 48);
            }
            if (snapshot.hasError) {
              return TextButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry loading SMS options'),
              );
            }
            final data = snapshot.data;
            final recipient = data?['recipient_id'];
            final lastFour = data?['last_four'];
            final status = data?['status'];
            if (status == 'ready' &&
                recipient is String &&
                lastFour is String) {
              return LpButton(
                label: _sending
                    ? 'Submitting…'
                    : 'Text contact ending in $lastFour',
                icon: Icons.sms_outlined,
                onPressed: _sending
                    ? null
                    : () => _confirmSend(recipient, lastFour),
              );
            }
            final summary = switch (status) {
              'submitted' =>
                'SMS accepted by the provider. Delivery is unconfirmed.',
              'sending' => 'An SMS request is being processed.',
              'rejected' => 'The SMS provider rejected the request.',
              'unconfirmed' =>
                'SMS submission could not be confirmed. Call your contact directly if needed.',
              _ =>
                'SMS requires an opted-in emergency contact on your profile.',
            };
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(summary),
                if (status == 'unavailable')
                  TextButton(
                    onPressed: () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const EmergencyContactConsentScreen(),
                        ),
                      );
                      if (mounted) _reload();
                    },
                    child: const Text('Manage emergency contact permissions'),
                  ),
                if (status == 'sending')
                  TextButton(
                    onPressed: _reload,
                    child: const Text('Refresh SMS status'),
                  ),
              ],
            );
          },
        ),
        if (_feedback case final message?) ...[
          const SizedBox(height: 8),
          Semantics(liveRegion: true, child: Text(message)),
        ],
      ],
    ),
  );
}
