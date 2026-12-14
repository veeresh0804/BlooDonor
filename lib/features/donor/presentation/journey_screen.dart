import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/widgets/live_workspace_connection.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/enums.dart';
import '../../donor_journey/data/donor_journey_service.dart';
import '../../donor_journey/logic/donor_journey_provider.dart';
import '../logic/donor_provider.dart';
import 'family_sms_card.dart';

class JourneyScreen extends StatefulWidget {
  final BloodRequest request;
  final String hospitalName;

  const JourneyScreen({
    super.key,
    required this.request,
    required this.hospitalName,
  });

  static bool canResume(DonorResponseStatus? status) => const {
    DonorResponseStatus.accepted,
    DonorResponseStatus.on_the_way,
    DonorResponseStatus.delayed,
    DonorResponseStatus.arrived,
    DonorResponseStatus.confirmed,
    DonorResponseStatus.donated,
  }.contains(status);

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  late Future<DonorJourneyState?> _journey;

  @override
  void initState() {
    super.initState();
    _journey = _loadJourney();
  }

  @override
  void didUpdateWidget(covariant JourneyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.id != widget.request.id) _journey = _loadJourney();
  }

  Future<DonorJourneyState?> _loadJourney() async {
    final donorId = context.read<DonorProvider>().profile?.id;
    if (donorId == null) return null;
    return context.read<DonorJourneyProvider>().getJourney(
      requestId: widget.request.id,
      donorId: donorId,
    );
  }

  void _refresh() {
    final pending = _loadJourney();
    setState(() {
      _journey = pending;
    });
  }

  Future<void> _refreshAfterConnection(String userId) async {
    if (!mounted ||
        context.read<DonorProvider>().profile?.userId != userId ||
        context.read<DonorJourneyProvider>().isLoading) {
      return;
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Your Journey'),
      actions: [
        IconButton(
          tooltip: 'Refresh journey',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: LiveWorkspaceConnection(
      onRefresh: _refreshAfterConnection,
      child: FutureBuilder<DonorJourneyState?>(
        future: _journey,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          final journey = snapshot.data;
          if (loading && journey == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || journey == null) {
            return LpEmptyState(
              icon: Icons.sync_problem,
              title: 'Journey unavailable',
              message: snapshot.hasError
                  ? 'Could not load the saved response. Please try again.'
                  : 'There is no response for this request on your donor profile.',
              onRetry: _refresh,
            );
          }
          return IgnorePointer(
            ignoring: loading,
            child: _buildJourney(context, journey),
          );
        },
      ),
    ),
  );

  Widget _buildJourney(BuildContext context, DonorJourneyState journey) {
    final journeyProvider = context.watch<DonorJourneyProvider>();
    final scheme = Theme.of(context).colorScheme;
    final status = journey.status;
    final canUpdate =
        journey.requestStatus == RequestStatus.active ||
        journey.requestStatus == RequestStatus.escalating;
    final enRoute =
        status == DonorResponseStatus.on_the_way ||
        status == DonorResponseStatus.delayed;
    final canTravel =
        canUpdate && (status == DonorResponseStatus.accepted || enRoute);
    final canStepBack =
        canTravel || (canUpdate && status == DonorResponseStatus.arrived);
    // Hospital location comes from the blood request, not the donor
    final hospitalLat = widget.request.lat;
    final hospitalLng = widget.request.lng;
    final hasDirections =
        hospitalLat != null &&
        hospitalLng != null &&
        hospitalLat.isFinite &&
        hospitalLat.abs() <= 90 &&
        hospitalLng.isFinite &&
        hospitalLng.abs() <= 180;

    return IgnorePointer(
      ignoring: journeyProvider.isLoading,
      child: LifePulsePage(
        maxWidth: 760,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'YOUR DONATION JOURNEY',
              title: 'One step closer.',
              subtitle:
                  'Share updates with the hospital as your journey changes.',
            ),
            const SizedBox(height: 24),
            if (JourneyScreen.canResume(status))
              LpJourney(
                labels: const ['Accepted', 'Travelling', 'Arrived', 'Donated'],
                currentIndex: switch (status) {
                  DonorResponseStatus.on_the_way ||
                  DonorResponseStatus.delayed => 1,
                  DonorResponseStatus.arrived ||
                  DonorResponseStatus.confirmed => 2,
                  DonorResponseStatus.donated => 3,
                  _ => 0,
                },
              ),
            const SizedBox(height: 24),
            // Status header
            _StatusHeader(status: status),
            if (!canUpdate) ...[
              const SizedBox(height: 12),
              const Text('The hospital has closed this request.'),
            ],
            if (journeyProvider.isLoading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 24),

            if (canTravel ||
                (canUpdate && status == DonorResponseStatus.accident)) ...[
              FamilySmsCard(
                key: ValueKey(widget.request.id),
                requestId: widget.request.id,
              ),
              const SizedBox(height: 24),
            ],

            // Hospital info
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.local_hospital,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.hospitalName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: hasDirections
                          ? () => _openMaps(hospitalLat, hospitalLng)
                          : null,
                      icon: const Icon(Icons.directions),
                      label: const Text('Get Directions'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.normal,
                      ),
                    ),
                  ),
                  if (!hasDirections)
                    const Text('Hospital directions are unavailable.'),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Status update buttons
            if (canTravel) ...[
              Text(
                'Update Your Status',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              _StatusButton(
                icon: Icons.directions_car,
                label: 'On the Way',
                color: AppColors.normal,
                isSelected: status == DonorResponseStatus.on_the_way,
                onTap: status == DonorResponseStatus.on_the_way
                    ? null
                    : () => _updateStatus(
                        context,
                        DonorResponseStatus.on_the_way,
                      ),
              ),
              const SizedBox(height: 8),
              if (enRoute) ...[
                _StatusButton(
                  icon: Icons.access_time,
                  label: 'Delayed',
                  color: AppColors.urgent,
                  isSelected: status == DonorResponseStatus.delayed,
                  onTap: status == DonorResponseStatus.delayed
                      ? null
                      : () =>
                            _updateStatus(context, DonorResponseStatus.delayed),
                ),
                const SizedBox(height: 8),

                _StatusButton(
                  icon: Icons.location_on,
                  label: 'I Have Arrived',
                  color: AppColors.eligible,
                  isSelected: false,
                  onTap: () =>
                      _updateStatus(context, DonorResponseStatus.arrived),
                ),
              ],
              const SizedBox(height: 16),
            ],

            // Problem buttons
            if (canStepBack) ...[
              Text(
                'Having Problems?',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),

              _StatusButton(
                icon: Icons.sick,
                label: 'Feeling Unwell',
                color: AppColors.urgent,
                isSelected: false,
                onTap: () => _showProblemDialog(context, 'unwell'),
              ),
              const SizedBox(height: 8),

              _StatusButton(
                icon: Icons.car_crash,
                label: 'Vehicle Breakdown',
                color: AppColors.urgent,
                isSelected: false, // This is a momentary state
                onTap: () => _showProblemDialog(context, 'breakdown'),
              ),
              const SizedBox(height: 8),

              if (canTravel)
                _StatusButton(
                  icon: Icons.warning,
                  label: 'Accident',
                  color: AppColors.critical,
                  isSelected: false,
                  onTap: () => _showAccidentDialog(context),
                ),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }

  Future<bool> _updateStatus(
    BuildContext context,
    DonorResponseStatus status,
  ) async {
    final journeyProvider = context.read<DonorJourneyProvider>();
    if (journeyProvider.isLoading) return false;
    final donorId = context.read<DonorProvider>().profile?.id;
    if (donorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please load your donor profile and try again.'),
        ),
      );
      return false;
    }

    final success = await journeyProvider.updateStatus(
      requestId: widget.request.id,
      donorId: donorId,
      status: status,
    );

    if (!context.mounted) return false;
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your status. Please try again.'),
        ),
      );
    }
    _refresh();
    return success;
  }

  void _openMaps(double lat, double lng) async {
    final url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  void _showProblemDialog(BuildContext context, String type) {
    final label = type == 'unwell' ? 'Feeling Unwell' : 'Vehicle Breakdown';

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(label),
        content: Text(
          type == 'unwell'
              ? 'Your health comes first. This will record that you have stepped back from this request.'
              : 'This will record that you have stepped back because of a vehicle breakdown.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final success = await _updateStatus(
                context,
                DonorResponseStatus.stepped_back,
              );
              if (success && context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.urgent),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  void _showAccidentDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: AppColors.critical),
            SizedBox(width: 8),
            Text('Report Accident'),
          ],
        ),
        content: const Text(
          'This will save an accident status for the hospital to view. '
          'Your emergency contact will not be alerted automatically. Contact them directly if you need help.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _updateStatus(context, DonorResponseStatus.accident);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.critical,
            ),
            child: const Text('Report'),
          ),
        ],
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  final DonorResponseStatus status;

  const _StatusHeader({required this.status});

  @override
  Widget build(BuildContext context) {
    final (accent, icon, title, subtitle) = switch (status) {
      DonorResponseStatus.accepted => (
        AppColors.eligible,
        Icons.check_circle,
        'Request Accepted',
        'Head to the hospital when you are ready',
      ),
      DonorResponseStatus.on_the_way => (
        AppColors.normal,
        Icons.directions_car,
        'On the Way',
        'Your travel status has been saved',
      ),
      DonorResponseStatus.delayed => (
        AppColors.urgent,
        Icons.access_time,
        'Delayed',
        'Your delay has been recorded',
      ),
      DonorResponseStatus.arrived => (
        AppColors.eligible,
        Icons.location_on,
        'Arrived',
        'Please wait for hospital confirmation',
      ),
      DonorResponseStatus.stepped_back => (
        AppColors.cooldown,
        Icons.sick,
        'Stepped Back',
        'You have stepped back from this request',
      ),
      DonorResponseStatus.accident => (
        AppColors.critical,
        Icons.warning,
        'Accident Reported',
        'Accident status saved. Contact your emergency contact directly for help.',
      ),
      DonorResponseStatus.confirmed => (
        AppColors.eligible,
        Icons.verified,
        'Presence confirmed',
        'Waiting for the hospital to record the donation.',
      ),
      DonorResponseStatus.donated => (
        AppColors.eligible,
        Icons.task_alt,
        'Donation recorded',
        'Thank you for your contribution.',
      ),
      _ => (AppColors.textSecondary, Icons.info, 'Status', ''),
    };
    final scheme = Theme.of(context).colorScheme;
    final color = AppStatusColors.foreground(scheme, accent);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 48, color: color),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _StatusButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback? onTap;

  const _StatusButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectedColor = AppStatusColors.foreground(scheme, color);
    return LpChoiceSurface(
      selected: isSelected,
      accent: color,
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            icon,
            color: isSelected ? selectedColor : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? selectedColor : scheme.onSurface,
              ),
            ),
          ),
          if (isSelected) Icon(Icons.check_circle, color: selectedColor),
        ],
      ),
    );
  }
}
