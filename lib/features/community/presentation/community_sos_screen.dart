import 'package:flutter/material.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../core/utils/phone_utils.dart';
import '../../donor_journey/data/donor_journey_service.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/models/blood_request.dart';

class CommunitySosScreen extends StatelessWidget {
  final BloodRequest request;
  final String hospitalName;
  final Future<void> Function(String, String, String)? submitLead;

  const CommunitySosScreen({
    super.key,
    required this.request,
    required this.hospitalName,
    this.submitLead,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Community SOS')),
      body: LifePulsePage(
        maxWidth: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'Together, we give hope',
              title: 'Know someone who can help?',
              subtitle:
                  'An introduction can make all the difference. Share a contact only with their permission.',
            ),
            LpEntrance(
              child: LpCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LpStatus(
                      label: 'Blood needed · ${request.bloodGroupLabel}',
                      icon: Icons.water_drop_outlined,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      hospitalName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${request.units} unit${request.units == 1 ? '' : 's'} requested',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'You do not need to be a match to refer someone. The hospital will assess donation eligibility.',
                    ),
                  ],
                ),
              ),
            ),
            const LpSection(
              title: 'Make an introduction',
              subtitle: 'Please check with them before sharing.',
            ),
            LpCard(
              child: _LeadSubmissionForm(
                request: request,
                submitLead: submitLead,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Their contact details are shared with the requesting hospital and remain visible to you. They are not posted publicly.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LeadSubmissionForm extends StatefulWidget {
  final BloodRequest request;

  final Future<void> Function(String, String, String)? submitLead;
  const _LeadSubmissionForm({required this.request, this.submitLead});

  @override
  State<_LeadSubmissionForm> createState() => _LeadSubmissionFormState();
}

class _LeadSubmissionFormState extends State<_LeadSubmissionForm> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;
  bool _submitting = false;
  bool _consent = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    if (!_consent) {
      setState(
        () => _error =
            'Please confirm their consent before sharing contact details.',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final submit = widget.submitLead ?? DonorJourneyService().submitOwnLead;
      await submit(
        widget.request.id,
        _nameController.text.trim(),
        normalizeIndianPhone(_phoneController.text),
      );
      if (!mounted) return;
      setState(() => _submitted = true);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            'Could not save the lead. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final success = AppStatusColors.foreground(scheme, AppColors.eligible);
    if (_submitted) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: success.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: success),
        ),
        child: Column(
          children: [
            Icon(Icons.check_circle, size: 48, color: success),
            const SizedBox(height: 12),
            Text(
              'Lead Submitted!',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: success,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The hospital will contact ${_nameController.text} directly. If they donate, they will be invited to register.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _nameController,
            enabled: !_submitting,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Their Name',
              prefixIcon: const Icon(Icons.person),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            validator: (value) {
              if (value == null ||
                  value.trim().length < 2 ||
                  value.trim().length > 100) {
                return 'Enter a name between 2 and 100 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phoneController,
            enabled: !_submitting,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Their Phone Number',
              prefixText: '+91 ',
              prefixIcon: const Icon(Icons.phone),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            validator: validateIndianPhone,
          ),
          CheckboxListTile(
            value: _consent,
            onChanged: _submitting
                ? null
                : (value) => setState(() => _consent = value ?? false),
            title: const Text(
              'They agreed to share their name and phone with this hospital for this request.',
            ),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: scheme.error)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.critical,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text(
                'Submit Lead — Help Save a Life',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
