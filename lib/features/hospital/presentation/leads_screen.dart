import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../data/referral_status.dart';
import '../logic/hospital_provider.dart';

class LeadsScreen extends StatefulWidget {
  const LeadsScreen({
    super.key,
    required this.requestId,
    required this.bloodGroup,
  });
  final String requestId, bloodGroup;
  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  final _savedLeads = <String, Map<String, dynamic>>{};
  @override
  void initState() {
    super.initState();
    _future = context.read<HospitalProvider>().getLeads(widget.requestId);
  }

  void _retry() => setState(() {
    _savedLeads.clear();
    _future = context.read<HospitalProvider>().getLeads(widget.requestId);
  });

  Future<void> _editLead(Map<String, dynamic> lead) async {
    final provider = context.read<HospitalProvider>();
    final hospitalId = provider.profile?.id;
    final leadId = lead['id'];
    final status = ReferralStatus.fromValue(lead['status']);
    if (hospitalId == null || leadId is! String || status == null) return;
    final requestId = widget.requestId;
    final saved = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReferralEditor(
        status: status,
        initialNotes: lead['hospital_notes'] as String? ?? '',
        onSave: (status, notes) async {
          if (!mounted || provider.profile?.id != hospitalId) return null;
          return provider.updateLead(
            requestId: requestId,
            leadId: leadId,
            status: status,
            notes: notes,
          );
        },
      ),
    );
    if (!mounted ||
        saved == null ||
        provider.profile?.id != hospitalId ||
        widget.requestId != requestId) {
      return;
    }
    setState(() => _savedLeads[leadId] = saved);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Referral updated.')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Community referrals'),
      actions: [
        IconButton(
          tooltip: 'Refresh referrals',
          onPressed: _retry,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: LifePulsePage(
      maxWidth: 850,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LpHeader(
            eyebrow: 'Community response · ${widget.bloodGroup}',
            title: 'A connection that could help.',
            subtitle:
                'Contacts shared with consent for this request. Keep their details confidential.',
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Column(children: [LpSkeleton(), LpSkeleton()]);
              }
              if (snapshot.hasError) {
                return LpEmptyState(
                  icon: Icons.cloud_off,
                  title: 'Referrals unavailable',
                  message: 'Check your connection and try again.',
                  onRetry: _retry,
                );
              }
              final leads = (snapshot.data ?? []).map(
                (lead) => _savedLeads[lead['id']] ?? lead,
              );
              if (leads.isEmpty) {
                return const LpEmptyState(
                  icon: Icons.people_outline,
                  title: 'No referrals yet',
                  message:
                      'Referred contacts will appear here after the community submits them.',
                );
              }
              return Column(
                children: [
                  for (final lead in leads)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: LpCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 16,
                              runSpacing: 12,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Icon(Icons.person_outline),
                                Text(
                                  lead['referred_name'] as String? ??
                                      'Referred contact',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                LpStatus(
                                  label:
                                      ReferralStatus.fromValue(
                                        lead['status'],
                                      )?.label ??
                                      'Status unavailable',
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SelectableText(
                              lead['referred_phone'] as String? ??
                                  'No phone provided',
                            ),
                            if (lead['hospital_notes'] case final String notes
                                when notes.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text('Coordination note: $notes'),
                            ],
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              children: [
                                LpButton(
                                  label: 'Call contact',
                                  secondary: true,
                                  icon: Icons.call_outlined,
                                  onPressed:
                                      (lead['referred_phone'] as String? ?? '')
                                          .isEmpty
                                      ? null
                                      : () => _call(
                                          lead['referred_phone'] as String,
                                        ),
                                ),
                                if (lead['id'] is String &&
                                    ReferralStatus.fromValue(lead['status']) !=
                                        null)
                                  LpButton(
                                    label: 'Update referral',
                                    secondary: true,
                                    icon: Icons.edit_outlined,
                                    onPressed: () => _editLead(lead),
                                  ),
                              ],
                            ),
                          ],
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
  Future<void> _call(String phone) async {
    final national = indianNationalNumber(phone);
    final hasOnlyPhoneCharacters = RegExp(
      r'^[+0-9() .-]+$',
    ).hasMatch(phone.trim());
    if (!hasOnlyPhoneCharacters ||
        national == null ||
        !RegExp(r'^[6-9]').hasMatch(national)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This referral does not have a valid dialable number.'),
        ),
      );
      return;
    }
    try {
      final launched = await launchUrl(
        Uri(scheme: 'tel', path: '+91$national'),
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Calling is unavailable on this device. You can copy the number above.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open the phone app. You can copy the number above.',
            ),
          ),
        );
      }
    }
  }
}

class _ReferralEditor extends StatefulWidget {
  const _ReferralEditor({
    required this.status,
    required this.initialNotes,
    required this.onSave,
  });

  final ReferralStatus status;
  final String initialNotes;
  final Future<Map<String, dynamic>?> Function(ReferralStatus, String?) onSave;

  @override
  State<_ReferralEditor> createState() => _ReferralEditorState();
}

class _ReferralEditorState extends State<_ReferralEditor> {
  late ReferralStatus _status = widget.status;
  late final _notes = TextEditingController(text: widget.initialNotes);
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final notes = _notes.text.trim();
    setState(() {
      _saving = true;
      _failed = false;
    });
    final saved = await widget.onSave(_status, notes.isEmpty ? null : notes);
    if (!mounted) return;
    if (saved != null) {
      Navigator.pop(context, saved);
      return;
    }
    setState(() {
      _saving = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Update referral'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<ReferralStatus>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Referral status'),
            items: [
              for (final status in ReferralStatus.values)
                DropdownMenuItem(value: status, child: Text(status.label)),
            ],
            onChanged: _saving
                ? null
                : (status) {
                    if (status != null) setState(() => _status = status);
                  },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            enabled: !_saving,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Coordination note'),
          ),
          const Text(
            'The person who referred this contact may be able to see this note. '
            'Leave out patient, medical and contact details.',
          ),
          if (_failed) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                'Could not confirm the referral update. Try again.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save changes'),
        ),
      ],
    ),
  );
}
