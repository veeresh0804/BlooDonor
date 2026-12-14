import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared/widgets/appearance_action.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/widgets/live_workspace_connection.dart';
import '../../../shared/widgets/request_card.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/enums.dart';
import '../../auth/logic/auth_provider.dart';
import '../../auth/logic/demo_provider.dart';
import '../../auth/presentation/demo_portal.dart';
import '../../emergency_contact/presentation/emergency_contact_consent_screen.dart';
import '../../organization_review/data/organization_review_service.dart';
import '../../organization_review/presentation/organization_review_queue.dart';
import '../../organization_review/presentation/organization_status_screen.dart';
import '../logic/hospital_provider.dart';
import 'hospital_profile_setup.dart';
import 'create_request_screen.dart';
import 'request_detail_screen.dart';
import 'request_live_tracker.dart';
import 'hospital_analytics.dart';

class HospitalHome extends StatefulWidget {
  const HospitalHome({super.key});
  @override
  State<HospitalHome> createState() => _HospitalHomeState();
}

class _HospitalHomeState extends State<HospitalHome> {
  int _index = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  void _load() {
    if (context.read<DemoProvider?>()?.isDemoMode == true) return;
    try {
      final id = Supabase.instance.client.auth.currentUser?.id;
      if (id != null) context.read<HospitalProvider>().loadProfile(id);
    } catch (_) {
      /* Demo provider supplies its own data. */
    }
  }

  Future<void> _openVerification(String hospitalId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => OrganizationStatusScreen(
          kind: OrganizationKind.hospital,
          organizationId: hospitalId,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _refreshWorkspace(String userId) async {
    if (!mounted) return;
    final provider = context.read<HospitalProvider>();
    if (provider.isLoading) return;
    final profile = provider.profile;
    if (profile == null) {
      await provider.loadProfile(userId);
    } else if (profile.userId == userId && _index != 2) {
      await provider.loadRequests(profile.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<DemoProvider?>()?.isDemoMode == true) {
      return const DemoPortal(hospital: true);
    }
    final p = context.watch<HospitalProvider>();
    if (!p.hasProfile) {
      if (p.isLoading) {
        return const Scaffold(
          body: LifePulsePage(
            child: Column(
              children: [LpSkeleton(height: 180), LpSkeleton(), LpSkeleton()],
            ),
          ),
        );
      }
      if (p.error != null) {
        return Scaffold(
          body: LiveWorkspaceConnection(
            onRefresh: _refreshWorkspace,
            child: LifePulsePage(
              child: LpEmptyState(
                icon: Icons.cloud_off,
                title: 'Hospital unavailable',
                message:
                    'We could not load your hospital. Try again to continue.',
                onRetry: _load,
              ),
            ),
          ),
        );
      }
      return const HospitalProfileSetup();
    }
    final hospital = p.profile!;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final content = _index == 2
        ? const HospitalAnalytics()
        : _Operations(
            provider: p,
            archive: _index == 1,
            onVerification: () => _openVerification(hospital.id),
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(hospital.hospitalName),
        actions: [
          const AppearanceAction(),
          const OrganizationReviewerAction(),
          const EmergencyContactConsentAction(),
          IconButton(
            tooltip: 'Edit hospital profile and location',
            icon: const Icon(Icons.edit_location_alt_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => HospitalProfileSetup(initialProfile: hospital),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              try {
                await context.read<AuthProvider>().signOut();
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not sign out. Please try again.'),
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: LiveWorkspaceConnection(
        onRefresh: _refreshWorkspace,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (wide)
              NavigationRail(
                extended: true,
                selectedIndex: _index,
                onDestinationSelected: (v) => setState(() => _index = v),
                leading: const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'BLOODONOR',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.space_dashboard_outlined),
                    label: Text('Overview'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.folder_outlined),
                    label: Text('Requests'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.insights),
                    label: Text('Insights'),
                  ),
                ],
              ),
            Expanded(child: content),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (v) => setState(() => _index = v),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  label: 'Overview',
                ),
                NavigationDestination(
                  icon: Icon(Icons.folder_outlined),
                  label: 'Requests',
                ),
                NavigationDestination(
                  icon: Icon(Icons.insights),
                  label: 'Insights',
                ),
              ],
            ),
    );
  }
}

class _Operations extends StatelessWidget {
  const _Operations({
    required this.provider,
    required this.archive,
    required this.onVerification,
  });
  final HospitalProvider provider;
  final bool archive;
  final VoidCallback onVerification;
  @override
  Widget build(BuildContext context) {
    final requests = archive ? provider.requests : provider.activeRequests;
    final units = provider.requests.fold<int>(
      0,
      (n, r) => n + r.unitsFulfilled,
    );
    final verified = provider.profile!.verified;
    return RefreshIndicator(
      onRefresh: () => provider.loadRequests(provider.profile!.id),
      child: LifePulsePage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LpEntrance(
              child: LpHeader(
                eyebrow: 'Hospital workspace',
                title: archive
                    ? 'Every request, in view.'
                    : 'Coordinate care.\nMake every response count.',
                subtitle: archive
                    ? 'Review live requests and donation outcomes.'
                    : 'A clear view of your hospital’s blood requests and donor response.',
              ),
            ),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                LpStatus(
                  label: verified
                      ? 'Hospital verified'
                      : 'Verification required',
                  icon: verified
                      ? Icons.verified_outlined
                      : Icons.hourglass_top,
                ),
                LpButton(
                  label: 'Verification status',
                  icon: Icons.fact_check_outlined,
                  secondary: true,
                  onPressed: onVerification,
                ),
                LpButton(
                  label: 'Create request',
                  icon: Icons.add,
                  onPressed: verified
                      ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CreateRequestScreen(),
                          ),
                        )
                      : null,
                ),
                LpButton(
                  label: 'Refresh',
                  icon: Icons.refresh,
                  secondary: true,
                  onPressed: () => provider.loadRequests(provider.profile!.id),
                ),
              ],
            ),
            if (!verified)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text(
                  'Hospital verification is required before you can create a blood request.',
                ),
              ),
            const SizedBox(height: 24),
            LayoutBuilder(
              builder: (context, c) {
                final width = c.maxWidth >= 650
                    ? (c.maxWidth - 32) / 3
                    : (c.maxWidth - 16) / 2;
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    SizedBox(
                      width: width,
                      child: LpMetric(
                        value: '${provider.activeRequests.length}',
                        label: 'Open requests',
                        icon: Icons.radar,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: LpMetric(
                        value: '$units',
                        label: 'Units recorded',
                        icon: Icons.water_drop_outlined,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: LpMetric(
                        value:
                            '${provider.requests.where((r) => r.status == RequestStatus.fulfilled).length}',
                        label: 'Fulfilled requests',
                        icon: Icons.task_alt,
                      ),
                    ),
                  ],
                );
              },
            ),
            if (provider.requestLoadError != null)
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: LpEmptyState(
                  icon: Icons.sync_problem,
                  title: 'Refresh incomplete',
                  message:
                      'Your last loaded requests remain below. Please retry.',
                  onRetry: () => provider.loadRequests(provider.profile!.id),
                ),
              ),
            LpSection(
              title: archive ? 'Request history' : 'Live requests',
              subtitle: archive
                  ? 'All loaded hospital requests'
                  : 'Open a request to follow donor progress.',
            ),
            if (requests.isEmpty && provider.requestLoadError == null)
              LpEmptyState(
                icon: Icons.bloodtype_outlined,
                title: archive
                    ? 'Your request history starts here'
                    : 'No open requests',
                message: archive
                    ? 'Created requests and completed outcomes will appear here.'
                    : 'Create a verified hospital request when blood is needed.',
              ),
            for (var i = 0; i < requests.length; i++)
              LpEntrance(
                order: i,
                child: RequestCard(
                  request: requests[i],
                  onTap: () => _open(context, requests[i]),
                ),
              ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, BloodRequest r) {
    final open =
        r.status == RequestStatus.active ||
        r.status == RequestStatus.escalating;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => open
            ? RequestLiveTracker(request: r)
            : RequestDetailScreen(request: r),
      ),
    );
  }
}
