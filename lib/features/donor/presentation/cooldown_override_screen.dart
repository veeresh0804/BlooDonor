import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/models/blood_request.dart';
import '../logic/donor_provider.dart';
import '../../donor_journey/logic/donor_journey_provider.dart';
import 'journey_screen.dart';

class CooldownOverrideScreen extends StatefulWidget {
  final BloodRequest request;
  final String hospitalName;
  final int distanceKm;
  final int cooldownDaysRemaining;

  const CooldownOverrideScreen({
    super.key,
    required this.request,
    required this.hospitalName,
    required this.distanceKm,
    required this.cooldownDaysRemaining,
  });

  @override
  State<CooldownOverrideScreen> createState() => _CooldownOverrideScreenState();
}

class _CooldownOverrideScreenState extends State<CooldownOverrideScreen> {
  bool? _medicallyFit;
  bool _understandCooldown = false;

  bool get _canProceed => _medicallyFit == true && _understandCooldown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final caution = AppStatusColors.foreground(scheme, AppColors.urgent);
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency Override')),
      body: LifePulsePage(
        maxWidth: 760,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'EXTRA CARE REQUIRED',
              title: 'Pause. Review. Decide safely.',
              subtitle:
                  'A request does not remove your recovery needs. Contact the clinical team before proceeding.',
            ),
            const SizedBox(height: 24),
            // Warning header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: caution.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: caution),
              ),
              child: Column(
                children: [
                  Icon(Icons.warning_amber, size: 64, color: caution),
                  const SizedBox(height: 16),
                  Text(
                    'EMERGENCY OVERRIDE',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: caution,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'There are no available donors for ${widget.request.bloodGroupLabel} right now. '
                    '${widget.cooldownDaysRemaining > 0 ? 'You are currently in your cooldown period (${widget.cooldownDaysRemaining} days remaining).' : 'You are currently in your cooldown period.'}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Patient story
            if (widget.request.patientStory != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.favorite, color: scheme.primary, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          'Why we need you',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.request.patientStory!,
                      style: const TextStyle(
                        height: 1.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Medical fitness check
            Text(
              'Medical Fitness Confirmation',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  const Text(
                    'Donating during your cooldown period carries additional health risks. '
                    'Please confirm that you are medically fit to donate.',
                    style: TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _FitnessButton(
                          label: 'I Am Fit',
                          icon: Icons.check_circle,
                          color: AppColors.eligible,
                          isSelected: _medicallyFit == true,
                          onTap: () => setState(() => _medicallyFit = true),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _FitnessButton(
                          label: 'Not Sure',
                          icon: Icons.cancel,
                          color: AppColors.critical,
                          isSelected: _medicallyFit == false,
                          onTap: () => setState(() => _medicallyFit = false),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Understanding checkbox
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _understandCooldown,
                    onChanged: (v) =>
                        setState(() => _understandCooldown = v ?? false),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(
                        () => _understandCooldown = !_understandCooldown,
                      ),
                      child: const Text(
                        'I understand that I am donating during my cooldown period '
                        'and I accept full responsibility for my health decision.',
                        style: TextStyle(height: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Accept button
            ElevatedButton(
              onPressed: _canProceed ? _acceptOverride : null,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'I Will Donate Despite Cooldown',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 12),

            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Not this time',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _acceptOverride() async {
    final donorId = context.read<DonorProvider>().profile?.id;
    if (donorId == null) return;

    final success = await context.read<DonorJourneyProvider>().acceptRequest(
      requestId: widget.request.id,
      donorId: donorId,
      isCooldownOverride: true,
    );

    if (success && mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Override Accepted'),
          content: Text(
            'Thank you for stepping up during your cooldown. '
            'The hospital has been notified. Please take care of your health.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext); // Close dialog
                Navigator.of(context).popUntil((route) => route.isFirst);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => JourneyScreen(
                      request: widget.request,
                      hospitalName: widget.hospitalName,
                    ),
                  ),
                );
              },
              child: const Text('Continue to Journey'),
            ),
          ],
        ),
      );
    }
  }
}

class _FitnessButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _FitnessButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = isSelected
        ? AppStatusColors.foreground(scheme, color)
        : scheme.onSurfaceVariant;
    return LpChoiceSurface(
      selected: isSelected,
      accent: color,
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: foreground, size: 32),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
