import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'config/env/env_config.dart';
import 'config/theme/app_theme.dart';
import 'config/theme/appearance_controller.dart';
import 'config/constants/app_constants.dart';
import 'core/services/navigation_service.dart';
import 'core/network/supabase_client.dart';
import 'features/auth/logic/auth_provider.dart';
import 'features/hospital/logic/hospital_provider.dart';
import 'features/donor/logic/donor_provider.dart';
import 'features/matching/logic/matching_provider.dart';
import 'features/notifications/logic/notification_provider.dart';
import 'features/donor_journey/logic/donor_journey_provider.dart';
import 'features/auth/logic/demo_provider.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/auth/presentation/temporary_phone_login_screen.dart';

// Uncomment if you have firebase_options.dart
// import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase (skip on web/Windows where it may not be configured)
  if (!TemporaryPhoneLoginScreen.enabled &&
      !kIsWeb &&
      defaultTargetPlatform != TargetPlatform.windows) {
    try {
      // Uncomment when firebase_options.dart is generated:
      // await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      await Firebase.initializeApp(); // Assuming google-services.json is setup
    } catch (_) {
      debugPrint('Firebase is unavailable on this device');
    }
  }

  if (TemporaryPhoneLoginScreen.enabled) {
    debugPrint(
      'Temporary local phone login enabled — backend authentication skipped',
    );
  } else if (EnvConfig.hasPublicSupabaseConfig) {
    try {
      await SupabaseConfig.initialize();
    } catch (_) {
      debugPrint('Supabase initialization failed');
    }
  } else {
    debugPrint('Supabase not configured — running in demo mode');
  }

  final appearance = await AppearanceController.savedMode();
  runApp(BlooDonorApp(appearance: appearance));
}

class BlooDonorApp extends StatelessWidget {
  const BlooDonorApp({super.key, this.appearance = ThemeMode.light});
  final ThemeMode appearance;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppearanceController(appearance)),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => HospitalProvider()),
        ChangeNotifierProvider(create: (_) => DonorProvider()),
        ChangeNotifierProvider(create: (_) => MatchingProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => DonorJourneyProvider()),
        ChangeNotifierProvider(create: (_) => DemoProvider()),
      ],
      child: Consumer<AppearanceController>(
        builder: (context, appearance, _) => MaterialApp(
          title: AppConstants.appName,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: appearance.mode,
          debugShowCheckedModeBanner: false,
          navigatorKey: NavigationService.navigatorKey,
          home: const AuthGate(),
        ),
      ),
    );
  }
}
