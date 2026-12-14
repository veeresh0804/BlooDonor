import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/widgets/lifepulse.dart';

class EmergencyContactConsentAction extends StatelessWidget {
  const EmergencyContactConsentAction({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Emergency contact permissions',
    icon: const Icon(Icons.contact_phone_outlined),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const EmergencyContactConsentScreen()),
    ),
  );
}

class EmergencyContactConsentScreen extends StatefulWidget {
  const EmergencyContactConsentScreen({super.key});

  @override
  State<EmergencyContactConsentScreen> createState() =>
      _EmergencyContactConsentScreenState();
}

class _EmergencyContactConsentScreenState
    extends State<EmergencyContactConsentScreen> {
  final _entry = TextEditingController();
  late Future<Map<String, dynamic>> _overview = _load();
  bool _busy = false;
  ({String value, String expiresAt})? _generatedCode;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;

  Future<Map<String, dynamic>> _load() async {
    final response = await _client.rpc('get_emergency_contact_consents');
    return Map<String, dynamic>.from(response as Map);
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _overview = _load());
  }

  Future<void> _createInvitation() => _update(
    () async {
      final invitation = await _client.rpc('create_emergency_contact_invite');
      if (invitation is! Map ||
          invitation['code'] is! String ||
          invitation['expires_at'] is! String) {
        throw StateError('Missing invitation');
      }
      _generatedCode = (
        value: invitation['code'] as String,
        expiresAt: invitation['expires_at'] as String,
      );
      return 'Invitation created. Share the code privately with your contact.';
    },
    'Could not create an invitation. Check that both phone numbers are valid and different, then try again.',
  );

  Future<void> _cancelInvitation() => _update(() async {
    final cancelled = await _client.rpc('cancel_emergency_contact_invite');
    _generatedCode = null;
    return cancelled == true
        ? 'Invitation cancelled.'
        : 'This invitation is no longer active.';
  }, 'Could not cancel the invitation.');

  Future<void> _revoke(String id) => _update(() async {
    final result = await _client.rpc(
      'revoke_emergency_contact_consent',
      params: {'p_consent_id': id},
    );
    _generatedCode = null;
    return result == true
        ? 'SMS permission withdrawn.'
        : 'This permission is no longer active.';
  }, 'Could not withdraw SMS permission.');

  Future<void> _reviewInvitation() async {
    final code = _entry.text.trim().toLowerCase();
    if (!RegExp(
      r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
    ).hasMatch(code)) {
      setState(() => _message = 'Enter the full invitation code.');
      return;
    }
    await _update(() async {
      final preview = await _client.rpc(
        'preview_emergency_contact_invite',
        params: {'p_code': code},
      );
      if (preview is! Map || preview['donor_name'] is! String) {
        return 'This invitation has expired or is for a different verified phone number.';
      }
      if (!mounted) return null;
      final name = preview['donor_name'] as String;
      final decision = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Accept emergency contact SMS?'),
          content: Text(
            '$name is asking for permission to text your verified number '
            'during a donation journey. Permission lasts up to 180 days, and '
            'you can withdraw it here at any time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Allow SMS'),
            ),
          ],
        ),
      );
      if (decision != true || !mounted) return null;
      final result = await _client.rpc(
        'accept_emergency_contact_invite',
        params: {'p_code': code},
      );
      if (result != true) return 'This invitation is no longer available.';
      if (mounted) _entry.clear();
      return 'SMS permission granted.';
    }, 'Could not review this invitation.');
  }

  Future<void> _update(
    Future<String?> Function() action,
    String failureMessage,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      message = await action();
    } catch (_) {
      message = failureMessage;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _message = message;
        _overview = _load();
      });
    }
  }

  String? _displayDate(Object? date) {
    if (date is! String) return null;
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return null;
    return MaterialLocalizations.of(context).formatMediumDate(parsed.toLocal());
  }

  Widget _myContact(Map contact) {
    final lastFour = contact['last_four'];
    final consent = contact['consent_id'];
    final invite = _displayDate(contact['invite_expires_at']);
    final generated = _generatedCode;
    final code = generated?.expiresAt == contact['invite_expires_at']
        ? generated?.value
        : null;
    if (lastFour is! String) {
      return const Text(
        'Add a valid mobile number as your emergency contact in your donor profile.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Saved number ending in $lastFour'),
        const SizedBox(height: 8),
        if (consent is String) ...[
          Text(
            'SMS permission active through ${_displayDate(contact['consent_expires_at']) ?? 'its expiration date'}.',
          ),
          TextButton(
            onPressed: _busy ? null : () => _revoke(consent),
            child: const Text('Withdraw SMS permission'),
          ),
        ] else ...[
          Text(
            invite == null
                ? 'Your contact needs to accept an invitation from their account.'
                : 'Invitation active through $invite.',
          ),
          if (code != null && invite != null) ...[
            const SizedBox(height: 8),
            SelectableText(code),
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => Clipboard.setData(ClipboardData(text: code)),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copy invitation code'),
            ),
          ],
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              LpButton(
                label: invite == null
                    ? 'Create invitation'
                    : 'Replace invitation',
                icon: Icons.link,
                onPressed: _busy ? null : _createInvitation,
              ),
              if (invite != null)
                TextButton(
                  onPressed: _busy ? null : _cancelInvitation,
                  child: const Text('Cancel invitation'),
                ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Emergency contact permissions')),
    body: LifePulsePage(
      maxWidth: 720,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LpHeader(
            eyebrow: 'Your contact choices',
            title: 'Manage emergency contact SMS',
            subtitle:
                'Review an invitation you received or manage permission for your own saved contact.',
          ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          if (_message case final message?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Semantics(liveRegion: true, child: Text(message)),
            ),
          LpCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Review an invitation',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _entry,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Invitation code',
                  ),
                  onSubmitted: (_) {
                    if (!_busy) _reviewInvitation();
                  },
                ),
                const SizedBox(height: 12),
                LpButton(
                  label: 'Review invitation',
                  icon: Icons.contact_phone_outlined,
                  onPressed: _busy ? null : _reviewInvitation,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FutureBuilder<Map<String, dynamic>>(
            future: _overview,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LpSkeleton();
              }
              final overview = snapshot.data;
              if (overview == null) {
                return LpEmptyState(
                  icon: Icons.sync_problem,
                  title: 'Could not load permissions',
                  message: 'Refresh to try again.',
                  onRetry: _reload,
                );
              }
              final contact = overview['my_contact'];
              final accepted = (overview['accepted_invitations'] as List)
                  .whereType<Map>()
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (contact is Map) ...[
                    const LpSection(title: 'Your emergency contact'),
                    LpCard(child: _myContact(contact)),
                  ],
                  const LpSection(title: 'Permissions you granted'),
                  if (accepted.isEmpty)
                    const Text(
                      'You have no active emergency contact invitations.',
                    )
                  else
                    for (final item in accepted)
                      LpCard(
                        child: ListTile(
                          title: Text(item['donor_name'] as String),
                          subtitle: Text(
                            'Expires ${_displayDate(item['expires_at']) ?? 'on its recorded date'}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Withdraw SMS permission',
                            onPressed: _busy
                                ? null
                                : () => _revoke(item['id'] as String),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
