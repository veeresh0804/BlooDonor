import '../../../shared/widgets/lifepulse.dart';
import 'auth_surface.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared/models/enums.dart';
import '../logic/demo_provider.dart';
import 'login_screen.dart';
import 'temporary_phone_login_screen.dart';
import 'role_router.dart';
import '../../hospital/presentation/hospital_home.dart';
import '../../donor/presentation/donor_home.dart';
import '../../donor/logic/donor_provider.dart';
import '../../hospital/logic/hospital_provider.dart';
import '../../donor_journey/logic/donor_journey_provider.dart';
import '../../notifications/data/device_token_lifecycle.dart';
import '../../notifications/logic/notification_provider.dart';
import '../../../core/services/navigation_service.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    if (TemporaryPhoneLoginScreen.enabled) return;
    try {
      final client = Supabase.instance.client;
      var previousUser = client.auth.currentUser?.id;
      _authSub = client.auth.onAuthStateChange.listen((state) {
        if (!mounted) return;
        final userId = state.session?.user.id;
        if (userId == previousUser) return;
        previousUser = userId;
        context.read<NotificationProvider>().invalidateSession();
        if (userId == null) deviceTokenLifecycle.suspend();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || client.auth.currentUser?.id != userId) return;
          context.read<DonorProvider>().reset();
          context.read<HospitalProvider>().reset();
          context.read<DonorJourneyProvider>().reset();
          NavigationService.navigatorKey.currentState?.popUntil(
            (r) => r.isFirst,
          );
        });
      });
    } catch (_) {
      // Demo mode has no live authentication state.
    }
  }

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (TemporaryPhoneLoginScreen.enabled) {
      return const TemporaryPhoneLoginScreen();
    }
    // Check if Supabase is initialized
    bool supabaseReady = false;
    try {
      Supabase.instance.client;
      supabaseReady = true;
    } catch (_) {
      supabaseReady = false;
    }

    if (!supabaseReady) {
      return const _DemoModeScreen();
    }

    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;

        if (session == null) {
          return const LoginScreen();
        }

        // Signed in: RoleRouter resolves the role (or profile completion / retry).
        return RoleRouter(key: ValueKey(session.user.id));
      },
    );
  }
}

/// Clearly isolated preview; no real request or donor account is created.
class _DemoModeScreen extends StatelessWidget {
  const _DemoModeScreen();
  void _enter(BuildContext context, UserRole role) {
    context.read<DemoProvider>().enterDemoMode(role: role);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            role == UserRole.donor ? const DonorHome() : const HospitalHome(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AuthSurface(
    eyebrow: 'Welcome to BlooDonor',
    title: 'Every connection can change a life.',
    description:
        'A thoughtful space for blood donors and hospital teams to come together.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LpStatus(label: 'DEMO MODE', icon: Icons.science_outlined),
        const SizedBox(height: 20),
        Text(
          'Take a look around',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(
          'Supabase is not configured. These previews use sample data; actions do not create real blood requests or donations.',
        ),
        const SizedBox(height: 24),
        LpButton(
          label: 'Enter as Donor',
          icon: Icons.volunteer_activism_outlined,
          onPressed: () => _enter(context, UserRole.donor),
        ),
        const SizedBox(height: 12),
        LpButton(
          label: 'Enter as Hospital',
          icon: Icons.local_hospital_outlined,
          secondary: true,
          onPressed: () => _enter(context, UserRole.hospital),
        ),
        const SizedBox(height: 28),
        const Divider(),
        const SizedBox(height: 16),
        const _FeatureChip(
          icon: Icons.radar_outlined,
          title: 'Find your community',
          description: 'Explore nearby requests and donor journeys.',
        ),
        const SizedBox(height: 16),
        const _FeatureChip(
          icon: Icons.favorite_outline,
          title: 'Care at every step',
          description: 'Preview health checks, arrival and donation history.',
        ),
      ],
    ),
  );
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title, description;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(description, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ],
  );
}
