import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/blood_group_badge.dart';
import '../../../shared/widgets/urgency_badge.dart';
import '../../community/presentation/community_sos_screen.dart';
import '../../donor_journey/logic/donor_journey_provider.dart';
import '../logic/donor_provider.dart';
import 'cooldown_override_screen.dart';
import 'health_check_screen.dart';
import 'journey_screen.dart';

class EmergencyCardScreen extends StatefulWidget {
  final BloodRequest request;
  final String hospitalName;
  final int distanceKm;
  final DonorResponseStatus? initialResponseStatus;

  const EmergencyCardScreen({
    super.key,
    required this.request,
    required this.hospitalName,
    required this.distanceKm,
    this.initialResponseStatus,
  });

  @override
  State<EmergencyCardScreen> createState() => _EmergencyCardScreenState();
}

class _EmergencyCardScreenState extends State<EmergencyCardScreen> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;
  bool _opening = false;

  @override
  void initState() {
    super.initState();

    // Elapsed time timer
    _elapsed = DateTime.now().difference(widget.request.createdAt);
    _timer = Timer.periodic(const Duration(seconds: 30), (timer) {
      setState(() {
        _elapsed = DateTime.now().difference(widget.request.createdAt);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatElapsed() {
    if (_elapsed.inMinutes < 1) return 'Just now';
    if (_elapsed.inMinutes < 60) return '${_elapsed.inMinutes}m ago';
    if (_elapsed.inHours < 24) {
      return '${_elapsed.inHours}h ${_elapsed.inMinutes % 60}m ago';
    }
    return '${_elapsed.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isOpen =
        request.status == RequestStatus.active ||
        request.status == RequestStatus.escalating;
    final canResume = JourneyScreen.canResume(widget.initialResponseStatus);
    final urgencyAccent = switch (request.urgency) {
      Urgency.critical => AppColors.critical,
      Urgency.urgent => AppColors.urgent,
      Urgency.normal => AppColors.normal,
    };
    final urgencyColor = AppStatusColors.foreground(scheme, urgencyAccent);
    final infoColor = AppStatusColors.foreground(scheme, AppColors.normal);

    return Scaffold(
      backgroundColor: Color.alphaBlend(
        urgencyColor.withValues(alpha: 0.05),
        theme.scaffoldBackgroundColor,
      ),
      body: SafeArea(
        child: LifePulsePage(
          maxWidth: 760,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const LpHeader(
                eyebrow: 'HOSPITAL REQUEST',
                title: 'You could make a difference.',
                subtitle:
                    'Review the details. Your health and choice come first.',
              ),
              const SizedBox(height: 24),

              // Emergency header with pulse
              LpEntrance(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: urgencyColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.bloodtype, size: 64, color: urgencyColor),
                ),
              ),
              const SizedBox(height: 16),

              // EMERGENCY label
              Text(
                'EMERGENCY REQUEST',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: urgencyColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 24),

              // Blood group + urgency
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 16,
                children: [
                  BloodGroupBadge(
                    bloodGroup: request.bloodGroupLabel,
                    size: 72,
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${request.units} unit${request.units > 1 ? 's' : ''} needed',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      UrgencyBadge(urgency: request.urgency),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Hospital + distance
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
                  children: [
                    Row(
                      children: [
                        Icon(Icons.local_hospital, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            widget.hospitalName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(Icons.location_on, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Text(
                          widget.distanceKm > 0
                              ? '${widget.distanceKm} km away'
                              : 'Distance unavailable',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Posted ${_formatElapsed()}',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Patient story
              if (request.patientStory != null &&
                  request.patientStory!.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: urgencyColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.favorite, color: urgencyColor, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            "Patient's Story",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: urgencyColor,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        request.patientStory!,
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.6,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 32),

              // Action buttons
              ElevatedButton(
                onPressed: _opening || (!isOpen && !canResume)
                    ? null
                    : _openDonorAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.eligible,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  _opening
                      ? 'Checking request…'
                      : canResume
                      ? 'View Donation Journey'
                      : 'I Can Donate',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              OutlinedButton(
                onPressed: isOpen ? () => _showKnowSomeoneSheet(context) : null,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: BorderSide(color: infoColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  'I Know Someone',
                  style: TextStyle(fontSize: 16, color: infoColor),
                ),
              ),
              const SizedBox(height: 16),

              // Decline
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Not available right now',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDonorAction() async {
    if (_opening) return;
    final profile = context.read<DonorProvider?>()?.profile;
    final provider = context.read<DonorJourneyProvider?>();
    if (profile == null || provider == null) {
      _showActionMessage(
        'Your donor profile is unavailable. Please try again.',
      );
      return;
    }
    final request = widget.request;
    setState(() => _opening = true);
    try {
      final journey = await provider.getJourney(
        requestId: request.id,
        donorId: profile.id,
      );
      if (!mounted ||
          context.read<DonorProvider?>()?.profile?.id != profile.id) {
        return;
      }
      if (journey == null) {
        _showActionMessage('This request is no longer available to you.');
        return;
      }
      final Widget screen;
      if (JourneyScreen.canResume(journey.status)) {
        screen = JourneyScreen(
          request: request,
          hospitalName: widget.hospitalName,
        );
      } else if (journey.status == DonorResponseStatus.notified &&
          (journey.requestStatus == RequestStatus.active ||
              journey.requestStatus == RequestStatus.escalating)) {
        screen = journey.isCooldownOverride
            ? CooldownOverrideScreen(
                request: request,
                hospitalName: widget.hospitalName,
                distanceKm: widget.distanceKm,
                cooldownDaysRemaining: 0,
              )
            : HealthCheckScreen(
                request: request,
                hospitalName: widget.hospitalName,
                distanceKm: widget.distanceKm,
              );
      } else {
        _showActionMessage('This request is no longer open for acceptance.');
        return;
      }
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => screen),
      );
    } catch (_) {
      if (mounted) {
        _showActionMessage('Could not check your response. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _showActionMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _showKnowSomeoneSheet(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CommunitySosScreen(
          request: widget.request,
          hospitalName: widget.hospitalName,
        ),
      ),
    );
  }
}
