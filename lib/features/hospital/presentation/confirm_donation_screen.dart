import '../../../shared/widgets/lifepulse.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../config/theme/app_theme.dart';
import '../../../config/constants/app_constants.dart';
import '../../../shared/models/enums.dart';
import '../logic/hospital_provider.dart';
import 'rate_donor_screen.dart';

class ConfirmDonationScreen extends StatefulWidget {
  final String donorId;
  final String donorName;
  final String bloodGroup;
  final String requestId;

  const ConfirmDonationScreen({
    super.key,
    required this.donorId,
    required this.donorName,
    required this.bloodGroup,
    required this.requestId,
  });

  @override
  State<ConfirmDonationScreen> createState() => _ConfirmDonationScreenState();
}

class _ConfirmDonationScreenState extends State<ConfirmDonationScreen> {
  DonationType _donationType = DonationType.whole_blood;
  int _units = 1;

  @override
  Widget build(BuildContext context) {
    final saving = context.watch<HospitalProvider>().isLoading;
    final scheme = Theme.of(context).colorScheme;
    final success = AppStatusColors.foreground(scheme, AppColors.eligible);
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Donation')),
      body: LifePulsePage(
        maxWidth: 760,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'Donation record',
              title: 'Confirm a completed donation.',
              subtitle:
                  'Record the actual units collected. The server checks arrival, screening and eligibility before saving.',
            ),
            // Donor info
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: success),
              ),
              child: Column(
                children: [
                  Icon(Icons.check_circle, size: 64, color: success),
                  const SizedBox(height: 12),
                  Text(
                    widget.donorName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Blood Group: ${widget.bloodGroup}',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Donation type
            Text(
              'Donation Type',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...DonationType.values.map((type) {
              final label = switch (type) {
                DonationType.whole_blood => 'Whole Blood',
                DonationType.platelets => 'Platelets',
                DonationType.plasma => 'Plasma',
                DonationType.double_red_cells => 'Double Red Cells',
              };
              final cooldown =
                  AppConstants.donationCooldownDays[type.name] ?? 90;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _DonationTypeCard(
                  label: label,
                  cooldownDays: cooldown,
                  isSelected: _donationType == type,
                  onTap: () => setState(() => _donationType = type),
                ),
              );
            }),
            const SizedBox(height: 16),

            // Units
            Text(
              'Units Donated',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  onPressed: _units > 1 ? () => setState(() => _units--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.outline),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$_units',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _units < 5 ? () => setState(() => _units++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 32),

            ElevatedButton(
              onPressed: saving ? null : _confirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.eligible,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Confirm Donation Complete',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirm() async {
    final success = await context.read<HospitalProvider>().confirmDonation(
      requestId: widget.requestId,
      donorId: widget.donorId,
      donationType: _donationType,
      units: _units,
    );

    if (!success && mounted) {
      // Previously a failed confirm was silent. It now also covers the server
      // rejecting a confirm because the request is no longer active.
      final err = context.read<HospitalProvider>().error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err != null && err.toLowerCase().contains('not active')
                ? 'This request is already fulfilled or cancelled.'
                : 'Could not confirm donation. Please try again.',
          ),
          backgroundColor: AppColors.critical,
        ),
      );
      return;
    }

    if (success && mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Donation Confirmed!'),
          content: Text('${widget.donorName}\'s donation has been recorded.'),
          actions: [
            TextButton(
              onPressed: () {
                // Close dialog, then return to the tracker (not the app root)
                // so other donors can still be confirmed.
                Navigator.of(dialogContext).pop();
                if (mounted) Navigator.of(context).pop();
              },
              child: const Text('Done'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                if (!mounted) return;
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => RateDonorScreen(
                      donorId: widget.donorId,
                      donorName: widget.donorName,
                      requestId: widget.requestId,
                    ),
                  ),
                );
                if (mounted) Navigator.of(context).pop();
              },
              child: const Text('Rate Donor'),
            ),
          ],
        ),
      );
    }
  }
}

class _DonationTypeCard extends StatelessWidget {
  final String label;
  final int cooldownDays;
  final bool isSelected;
  final VoidCallback onTap;

  const _DonationTypeCard({
    required this.label,
    required this.cooldownDays,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final success = AppStatusColors.foreground(scheme, AppColors.eligible);
    return LpChoiceSurface(
      selected: isSelected,
      accent: AppColors.eligible,
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            isSelected
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: isSelected ? success : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isSelected ? success : scheme.onSurface,
                  ),
                ),
                Text(
                  'Cooldown: $cooldownDays days',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
