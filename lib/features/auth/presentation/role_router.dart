import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/lifepulse.dart';
import 'auth_surface.dart';
import '../../../shared/models/enums.dart';
import '../../donor/presentation/donor_home.dart';
import '../../hospital/presentation/hospital_home.dart';
import '../../ngo/presentation/ngo_home.dart';
import '../../notifications/logic/notification_provider.dart';
import '../logic/auth_provider.dart';
import 'complete_profile_screen.dart';

/// Shown once a session exists. Resolves the user's role and routes:
///   role found       -> that role's home (and arms push notifications)
///   no profile row   -> CompleteProfileScreen (instead of bouncing to Login)
///   lookup failed    -> retry screen (instead of pretending there's no profile)
class RoleRouter extends StatefulWidget {
  const RoleRouter({super.key});

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  late Future<UserRole?> _roleFuture;

  @override
  void initState() {
    super.initState();
    _roleFuture = context.read<AuthProvider>().getUserRole();
  }

  void _reload() {
    setState(() {
      _roleFuture = context.read<AuthProvider>().getUserRole();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserRole?>(
      future: _roleFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AuthSurface(
            eyebrow: 'Getting things ready',
            title: 'Welcome to your community.',
            description: 'Loading your account and finding your place.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LpSkeleton(height: 100),
                LpSkeleton(height: 100),
                Text('Loading your account…'),
              ],
            ),
          );
        }

        if (snapshot.hasError) {
          return AuthSurface(
            eyebrow: 'A moment to reconnect',
            title: 'Let’s try that again.',
            description:
                'Your account is still here. We couldn’t load its details right now.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LpEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: "We couldn't load your account.",
                  message: 'Check your connection and try again.',
                  onRetry: _reload,
                ),
                TextButton(
                  onPressed: () => context.read<AuthProvider>().signOut(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          );
        }

        final role = snapshot.data;
        if (role == null) {
          return CompleteProfileScreen(onCompleted: _reload);
        }

        // Arm FCM now that we know who is signed in. initialize() is
        // idempotent and attempts at most once per app session.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.read<NotificationProvider>().initialize();
        });

        return switch (role) {
          UserRole.hospital => const HospitalHome(),
          UserRole.donor => const DonorHome(),
          UserRole.ngo => const NgoHome(),
        };
      },
    );
  }
}
