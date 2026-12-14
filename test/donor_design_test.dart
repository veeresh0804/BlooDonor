import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/config/theme/app_theme.dart';
import 'package:bloodonor/features/donor/presentation/certificate_screen.dart';
import 'package:bloodonor/features/donor/presentation/health_check_screen.dart';
import 'package:bloodonor/features/donor/presentation/emergency_card_screen.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/enums.dart';
import 'package:provider/provider.dart';
import 'package:bloodonor/features/donor/presentation/donor_home.dart';
import 'package:bloodonor/features/donor/data/donor_service.dart';
import 'package:bloodonor/features/donor/logic/donor_provider.dart';
import 'package:bloodonor/features/auth/logic/demo_provider.dart';
import 'package:bloodonor/shared/models/donor_profile.dart';
import 'package:bloodonor/shared/widgets/request_card.dart';

class DesignDonorService implements DonorService {
  @override
  Future<DonorProfile?> getDonorProfile(String userId) async => DonorProfile(
    id: 'synthetic',
    userId: userId,
    bloodGroup: BloodGroup.a,
    rhFactor: RhFactor.positive,
    points: 42,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('donor overview adapts navigation at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final donor = DonorProvider(service: DesignDonorService());
      await donor.loadProfile('synthetic');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: donor),
            ChangeNotifierProvider(create: (_) => DemoProvider()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: DonorHome(loadMatches: (_) async => []),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Lives Saved'), findsNothing);
      expect(find.text('A+'), findsOneWidget);
      expect(
        find.byType(width >= 900 ? NavigationRail : NavigationBar),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      donor.dispose();
    });
  }
  final request = BloodRequest(
    id: 'synthetic',
    hospitalId: 'synthetic',
    bloodGroup: BloodGroup.a,
    rhFactor: RhFactor.positive,
    units: 2,
    urgency: Urgency.critical,
    createdAt: DateTime(2026),
  );
  testWidgets(
    'matched request retries a failed load and opens real row details',
    (tester) async {
      final donor = DonorProvider(service: DesignDonorService());
      await donor.loadProfile('synthetic');
      var calls = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: donor),
            ChangeNotifierProvider(create: (_) => DemoProvider()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: DonorHome(
              loadMatches: (donorId) async {
                expect(donorId, 'synthetic');
                calls++;
                if (calls == 1) throw StateError('offline');
                return [
                  {
                    ...request.toJson(),
                    'hospitals': {'hospital_name': 'Synthetic Hospital'},
                  },
                ];
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Requests could not load'), findsOneWidget);
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(RequestCard), findsOneWidget);
      await tester.ensureVisible(find.byType(RequestCard));
      await tester.tap(find.byType(RequestCard));
      await tester.pumpAndSettle();
      expect(find.byType(EmergencyCardScreen), findsOneWidget);
      expect(find.text('Synthetic Hospital'), findsOneWidget);
      expect(find.text('Distance unavailable'), findsOneWidget);
      expect(calls, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      donor.dispose();
    },
  );
  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: screen,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('certificate is honest about export availability', (
    tester,
  ) async {
    await show(
      tester,
      CertificateScreen(
        donorName: 'Sample Donor',
        bloodGroup: 'A+',
        hospitalName: 'Sample Hospital',
        city: 'Hyderabad',
        donatedAt: DateTime(2026),
        donationType: DonationType.whole_blood,
      ),
    );
    expect(
      find.textContaining(
        'official downloadable certificate is not yet available',
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.download))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('health preflight communicates clinical boundary', (
    tester,
  ) async {
    await show(
      tester,
      HealthCheckScreen(
        request: request,
        hospitalName: 'Sample Hospital',
        distanceKm: -1,
      ),
    );
    expect(find.textContaining('not medical clearance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('emergency respects reduced motion and unknown distance', (
    tester,
  ) async {
    await show(
      tester,
      EmergencyCardScreen(
        request: request,
        hospitalName: 'Sample Hospital',
        distanceKm: -1,
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('You could make a difference.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
