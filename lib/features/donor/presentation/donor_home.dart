import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/widgets/appearance_action.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/widgets/live_workspace_connection.dart';
import '../../auth/logic/auth_provider.dart';
import '../../auth/logic/demo_provider.dart';
import '../../auth/presentation/demo_portal.dart';
import '../../notifications/presentation/notification_settings_screen.dart';
import '../../ngo/presentation/donor_community_screen.dart';
import '../../emergency_contact/presentation/emergency_contact_consent_screen.dart';
import '../../organization_review/presentation/organization_review_queue.dart';
import '../logic/donor_provider.dart';
import '../data/donor_achievements_service.dart';
import 'donor_profile_setup.dart';
import '../data/donor_service.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/widgets/request_card.dart';
import 'emergency_card_screen.dart';
import 'donor_records_screen.dart';

class DonorHome extends StatefulWidget {
  const DonorHome({super.key, this.loadMatches});
  final Future<List<Map<String, dynamic>>> Function(String)? loadMatches;

  @override
  State<DonorHome> createState() => _DonorHomeState();
}

class _DonorHomeState extends State<DonorHome> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  void _loadProfile() {
    if (context.read<DemoProvider>().isDemoMode) return;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        context.read<DonorProvider>().loadProfile(userId);
      }
    } catch (_) {
      // Supabase not initialized — demo mode
    }
  }

  Future<void> _refreshMissingProfile(String userId) async {
    if (!mounted) return;
    final provider = context.read<DonorProvider>();
    if (!provider.hasProfile && !provider.isLoading) {
      await provider.loadProfile(userId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DonorProvider>();

    final demo = context.watch<DemoProvider>().isDemoMode;
    if (demo) return const DemoPortal(hospital: false);
    if (provider.isLoading && !provider.hasProfile) {
      return const Scaffold(
        body: LifePulsePage(
          child: Column(
            children: [
              LpSkeleton(height: 180),
              SizedBox(height: 24),
              LpSkeleton(),
            ],
          ),
        ),
      );
    }
    if (provider.error != null && !provider.hasProfile) {
      return Scaffold(
        body: LiveWorkspaceConnection(
          onRefresh: _refreshMissingProfile,
          child: LifePulsePage(
            child: LpEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Your profile is taking a moment',
              message: 'Check your connection and try again.',
              onRetry: _loadProfile,
            ),
          ),
        ),
      );
    }
    if (!provider.hasProfile && !provider.isLoading) {
      return const DonorProfileSetup();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('BlooDonor'),
        actions: [
          const AppearanceAction(),
          const OrganizationReviewerAction(),
          IconButton(
            tooltip: 'Notification settings',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const NotificationSettingsScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthProvider>().signOut(),
          ),
        ],
      ),
      body: LiveWorkspaceConnection(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final content = Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: [
                  _HeroWallTab(
                    provider: provider,
                    loadMatches: widget.loadMatches,
                  ),
                  _HistoryTab(
                    key: ValueKey(provider.profile?.id),
                    donorId: provider.profile?.id,
                  ),
                  _ProfileTab(provider: provider),
                ][_currentIndex],
              ),
            );
            if (constraints.maxWidth < 900) return content;
            return Row(
              children: [
                NavigationRail(
                  selectedIndex: _currentIndex,
                  onDestinationSelected: (index) =>
                      setState(() => _currentIndex = index),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.favorite_outline),
                      label: Text('Overview'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.history),
                      label: Text('History'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.person_outline),
                      label: Text('Profile'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= 900
          ? null
          : NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (index) =>
                  setState(() => _currentIndex = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.favorite_outline),
                  selectedIcon: Icon(Icons.favorite),
                  label: 'Overview',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history_outlined),
                  selectedIcon: Icon(Icons.history),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
    );
  }
}

class _HeroWallTab extends StatelessWidget {
  final DonorProvider provider;
  final Future<List<Map<String, dynamic>>> Function(String)? loadMatches;
  const _HeroWallTab({required this.provider, this.loadMatches});
  @override
  Widget build(BuildContext context) {
    final profile = provider.profile;
    if (profile == null) return const LpSkeleton();
    final cooldownEnd = profile.cooldownEndDate;
    final hasCooldownRecord = cooldownEnd != null || profile.cooldownActive;
    return LifePulsePage(
      maxWidth: 1000,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LpHeader(
            eyebrow: 'YOUR DONOR SPACE',
            title: 'A little of you.\nA world of possibility.',
            subtitle: 'Stay connected. Give when it is right for you.',
          ),
          const SizedBox(height: 28),
          LpEntrance(
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primaryDark, AppColors.primary],
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'YOUR BLOOD GROUP',
                    style: TextStyle(color: Colors.white70, letterSpacing: 2),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    profile.bloodGroupLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 64,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      Chip(
                        avatar: const Icon(
                          Icons.location_on_outlined,
                          size: 18,
                        ),
                        label: Text(profile.city),
                      ),
                      Chip(
                        label: Text(
                          profile.matchingLocationConfirmed
                              ? '${profile.radiusKm} km alert radius'
                              : 'Matching location needed',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const LpSection(title: 'Your next step'),
          const SizedBox(height: 12),
          LpCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LpStatus(
                  label: hasCooldownRecord
                      ? 'Recovery record'
                      : 'Your availability',
                  icon: hasCooldownRecord
                      ? Icons.hourglass_top
                      : Icons.favorite_outline,
                ),
                const SizedBox(height: 16),
                Text(
                  hasCooldownRecord
                      ? 'The server checks your cooldown when matching requests. Your hospital confirms donation eligibility.'
                      : 'Availability helps matching. It does not replace screening by the hospital.',
                ),
                if (cooldownEnd != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Recorded cooldown end: ${MaterialLocalizations.of(context).formatMediumDate(cooldownEnd)}',
                    ),
                  ),
                const Divider(height: 32),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Available for requests'),
                  subtitle: Text(
                    profile.dndMode
                        ? 'Do Not Disturb is also enabled'
                        : 'You control when you can help',
                  ),
                  value: profile.availability,
                  onChanged: (_) async {
                    try {
                      await provider.toggleAvailability();
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Could not update availability. Please retry.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LpMetric(
            value: '${profile.points}',
            label: 'Recognition points on your profile',
            icon: Icons.auto_awesome_outlined,
          ),
          const SizedBox(height: 24),
          _MatchedRequests(
            key: ValueKey(profile.id),
            donorId: profile.id,
            loadMatches: loadMatches,
          ),
          const SizedBox(height: 24),
          const LpCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Every donation starts with care.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 8),
                Text(
                  'Your health comes first. Review requests carefully and follow the hospital team’s guidance.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchedRequests extends StatefulWidget {
  const _MatchedRequests({super.key, required this.donorId, this.loadMatches});
  final String donorId;
  final Future<List<Map<String, dynamic>>> Function(String)? loadMatches;
  @override
  State<_MatchedRequests> createState() => _MatchedRequestsState();
}

class _MatchedRequestsState extends State<_MatchedRequests> {
  late Future<List<Map<String, dynamic>>> _future;
  int? _refreshRevision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = LiveWorkspaceConnection.refreshRevisionOf(context);
    if (_refreshRevision != revision) {
      _refreshRevision = revision;
      _load();
    }
  }

  void _load() {
    _future = Future.sync(
      () => (widget.loadMatches ?? DonorService().getMatchedRequests)(
        widget.donorId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const LpSection(
        title: 'Requests matched to you',
        subtitle: 'Latest 20 active matches. Refresh to check for updates.',
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => setState(_load),
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh requests'),
        ),
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LpSkeleton();
          }
          if (snapshot.hasError) {
            return LpEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Requests could not load',
              message: 'Check your connection and try again.',
              onRetry: () => setState(_load),
            );
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return const LpCard(
              child: LpEmptyState(
                icon: Icons.favorite_border,
                title: 'No active matches right now',
                message:
                    'Keep your availability up to date. Matched hospital requests will appear here.',
              ),
            );
          }
          return Column(
            children: rows.map((row) {
              final request = BloodRequest.fromJson(row);
              final hospital = row['hospitals'] as Map?;
              return RequestCard(
                request: request,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EmergencyCardScreen(
                      request: request,
                      hospitalName:
                          hospital?['hospital_name'] as String? ??
                          'Requesting hospital',
                      distanceKm: -1,
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    ],
  );
}

class _HistoryTab extends StatefulWidget {
  final String? donorId;

  const _HistoryTab({super.key, this.donorId});

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  final _service = DonorAchievementsService();
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _todaysHeroes = [];
  Map<String, dynamic>? _achievements;
  bool _isLoading = true;
  bool _failed = false;
  int? _refreshRevision;
  int _loadGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = LiveWorkspaceConnection.refreshRevisionOf(context);
    if (_refreshRevision != revision) {
      _refreshRevision = revision;
      _loadData();
    }
  }

  void _loadData() async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      if (widget.donorId != null) {
        final results = await Future.wait([
          _service.getDonationHistory(widget.donorId!),
          _service.getTodaysHeroes(),
          _service.getAchievements(widget.donorId!),
        ]);
        if (!mounted || generation != _loadGeneration) return;
        _history = results[0] as List<Map<String, dynamic>>;
        _todaysHeroes = results[1] as List<Map<String, dynamic>>;
        _achievements = results[2] as Map<String, dynamic>?;
      }
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      _failed = true;
    }
    if (mounted && generation == _loadGeneration) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_failed) {
      return LpEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'History could not load',
        message: 'Your donation records are safe. Please retry.',
        onRetry: _loadData,
      );
    }
    return LifePulsePage(
      maxWidth: 1000,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.donorId case final donorId?) ...[
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final kind in DonorRecordKind.values)
                  OutlinedButton.icon(
                    icon: Icon(kind.icon),
                    label: Text(kind.title),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            DonorRecordsScreen(donorId: donorId, kind: kind),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          // Badges section
          Text(
            'Your Badges',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _BadgesGrid(achievements: _achievements),
          const SizedBox(height: 24),

          // Today's Heroes
          Text(
            "Today's Heroes",
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (_todaysHeroes.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.emoji_events,
                    size: 40,
                    color: AppColors.urgent,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No recognition records to show yet',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else
            ...List.generate(
              _todaysHeroes.length > 5 ? 5 : _todaysHeroes.length,
              (i) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppColors.urgent.withValues(
                          alpha: 0.15,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.urgent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Anonymous Hero',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const Icon(
                        Icons.volunteer_activism,
                        color: AppColors.critical,
                        size: 20,
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 24),

          // Donation history
          Text(
            'Donation History',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (_history.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(Icons.history, size: 40, color: scheme.onSurfaceVariant),
                  const SizedBox(height: 8),
                  Text(
                    'Your donation history will appear here.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else
            ..._history.map((donation) {
              final request =
                  donation['blood_requests'] as Map<String, dynamic>?;
              final bloodGroup = request?['blood_group'] ?? '';
              final rhFactor = request?['rh_factor'] ?? '';
              final label =
                  '${bloodGroup.toString().toUpperCase()}${rhFactor == 'positive' ? '+' : '-'}';
              final date = donation['accepted_at'] != null
                  ? DateTime.tryParse(donation['accepted_at'])
                  : null;
              final dateStr = date != null
                  ? '${date.day}/${date.month}/${date.year}'
                  : 'Unknown';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.eligible.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.critical.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Center(
                        child: Icon(Icons.bloodtype, color: AppColors.critical),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            dateStr,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.check_circle, color: AppColors.eligible),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _BadgesGrid extends StatelessWidget {
  final Map<String, dynamic>? achievements;

  const _BadgesGrid({this.achievements});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final caution = AppStatusColors.foreground(scheme, AppColors.urgent);
    final success = AppStatusColors.foreground(scheme, AppColors.eligible);
    final livesSaved = achievements?['lives_saved'] ?? 0;

    final badges = [
      _Badge(
        icon: Icons.volunteer_activism,
        label: 'Life Saver',
        unlocked: livesSaved >= 1,
        requirement: '1 donation',
      ),
      _Badge(
        icon: Icons.repeat,
        label: '3x Donor',
        unlocked: livesSaved >= 3,
        requirement: '3 donations',
      ),
      _Badge(
        icon: Icons.flash_on,
        label: 'First Responder',
        unlocked: achievements?['first_responder'] == true,
        requirement: 'Respond first',
      ),
      _Badge(
        icon: Icons.star,
        label: 'Elite Donor',
        unlocked: livesSaved >= 10,
        requirement: '10 donations',
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.3,
      children: badges.map((badge) {
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: badge.unlocked
                ? Color.alphaBlend(
                    caution.withValues(alpha: .08),
                    scheme.surface,
                  )
                : scheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: badge.unlocked
                  ? caution.withValues(alpha: 0.3)
                  : scheme.outlineVariant,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                badge.icon,
                size: 32,
                color: badge.unlocked ? caution : scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                badge.label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: badge.unlocked
                      ? scheme.onSurface
                      : scheme.onSurfaceVariant,
                ),
              ),
              Text(
                badge.unlocked ? '✅ Unlocked' : badge.requirement,
                style: TextStyle(
                  fontSize: 11,
                  color: badge.unlocked ? success : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _Badge {
  final IconData icon;
  final String label;
  final bool unlocked;
  final String requirement;

  const _Badge({
    required this.icon,
    required this.label,
    required this.unlocked,
    required this.requirement,
  });
}

class _ProfileTab extends StatelessWidget {
  final DonorProvider provider;

  const _ProfileTab({required this.provider});

  @override
  Widget build(BuildContext context) {
    final profile = provider.profile;
    if (profile == null) return const SizedBox.shrink();

    return LifePulsePage(
      maxWidth: 1000,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Availability toggle
          _ToggleCard(
            title: 'Available for Donations',
            subtitle: 'Allow emergency requests to match with you',
            icon: Icons.notifications_active,
            value: profile.availability,
            onChanged: (_) =>
                _savePreference(context, provider.toggleAvailability),
          ),
          const SizedBox(height: 12),

          // DND toggle
          _ToggleCard(
            title: 'Do Not Disturb',
            subtitle: 'Pause new matches while enabled',
            icon: Icons.do_not_disturb_on,
            value: profile.dndMode,
            onChanged: (_) => _savePreference(context, provider.toggleDndMode),
          ),
          const SizedBox(height: 24),

          // Profile info
          Text(
            'Profile Details',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _InfoTile(
            icon: Icons.bloodtype,
            label: 'Blood Group',
            value: profile.bloodGroupLabel,
          ),
          _InfoTile(
            icon: Icons.location_on,
            label: 'City',
            value: profile.city,
          ),
          _InfoTile(
            icon: Icons.radar,
            label: 'Saved radius preference',
            value: '${profile.radiusKm} km',
          ),
          _InfoTile(
            icon: Icons.place_outlined,
            label: 'Matching location',
            value: profile.matchingLocationConfirmed
                ? 'Saved'
                : 'Needs your location',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_location_alt_outlined),
            label: const Text('Edit location and alert radius'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DonorProfileSetup(initialProfile: profile),
              ),
            ),
          ),
          const SizedBox(height: 12),
          LpButton(
            label: 'Community organizations',
            icon: Icons.groups_outlined,
            secondary: true,
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const DonorCommunityScreen()),
            ),
          ),
          if (profile.emergencyContactName != null) ...[
            const SizedBox(height: 16),
            Text(
              'Emergency Contact',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _InfoTile(
              icon: Icons.person,
              label: 'Name',
              value: profile.emergencyContactName!,
            ),
            _InfoTile(
              icon: Icons.phone,
              label: 'Phone',
              value: profile.emergencyContactPhone ?? 'Not set',
            ),
          ],
          const SizedBox(height: 12),
          LpButton(
            label: 'Emergency contact permissions',
            icon: Icons.contact_phone_outlined,
            secondary: true,
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const EmergencyContactConsentScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _savePreference(
  BuildContext context,
  Future<void> Function() save,
) async {
  try {
    await save();
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not save your preference. Try again.'),
      ),
    );
  }
}

class _ToggleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: value
                ? AppStatusColors.foreground(scheme, AppColors.eligible)
                : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            label: title,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
