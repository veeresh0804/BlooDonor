// Synthetic fixtures only: renders UI without Auth, database or provider traffic.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bloodonor/config/theme/app_theme.dart';
import 'package:bloodonor/features/auth/logic/auth_provider.dart';
import 'package:bloodonor/features/auth/logic/demo_provider.dart';
import 'package:bloodonor/features/auth/presentation/login_screen.dart';
import 'package:bloodonor/features/auth/presentation/demo_portal.dart';
import 'package:bloodonor/features/community/presentation/community_sos_screen.dart';
import 'package:bloodonor/features/donor/data/donor_service.dart';
import 'package:bloodonor/features/donor/logic/donor_provider.dart';
import 'package:bloodonor/features/donor/presentation/donor_home.dart';
import 'package:bloodonor/features/hospital/data/hospital_service.dart';
import 'package:bloodonor/features/hospital/logic/hospital_provider.dart';
import 'package:bloodonor/features/hospital/presentation/hospital_home.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/donor_profile.dart';
import 'package:bloodonor/shared/models/hospital_profile.dart';
import 'package:bloodonor/shared/models/enums.dart';

class PreviewDonorService implements DonorService {
  @override
  Future<DonorProfile?> getDonorProfile(String id) async => DonorProfile(
    id: 'fixture-donor',
    userId: id,
    bloodGroup: BloodGroup.o,
    rhFactor: RhFactor.positive,
    points: 300,
  );
  @override
  Future<List<Map<String, dynamic>>> getMatchedRequests(String id) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PreviewHospitalService implements HospitalService {
  @override
  Future<HospitalProfile?> getHospitalProfile(String id) async =>
      HospitalProfile(
        id: 'fixture-hospital',
        userId: id,
        hospitalName: 'Example City Hospital',
        address: 'Synthetic QA address',
        verified: true,
      );
  @override
  Future<List<BloodRequest>> getHospitalRequests(String id) async => [
    fixtureRequest(),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class PreviewAuth extends ChangeNotifier implements AuthProvider {
  @override
  bool get isLoading => false;
  @override
  String? get error => null;
  @override
  UserRole? get selectedRole => UserRole.donor;
  @override
  bool get isAuthenticated => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BloodRequest fixtureRequest() => BloodRequest(
  id: 'fixture-request',
  hospitalId: 'fixture-hospital',
  bloodGroup: BloodGroup.a,
  rhFactor: RhFactor.negative,
  units: 3,
  unitsFulfilled: 1,
  urgency: Urgency.urgent,
  donorsNotified: 8,
  createdAt: DateTime(2026, 11, 15),
);
const writePreviews = bool.fromEnvironment('WRITE_UI_PREVIEWS');

void main() {
  setUpAll(() async {
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final width in [390.0, 1440.0]) {
    for (final kind in [
      'donor',
      'hospital',
      'sos',
      'login',
      'donor-portal',
      'hospital-portal',
    ]) {
      testWidgets('LifePulse $kind layout at $width', (tester) async {
        tester.view.physicalSize = Size(width, width < 600 ? 1000 : 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final donor = DonorProvider(service: PreviewDonorService());
        final hospital = HospitalProvider(service: PreviewHospitalService());
        final auth = PreviewAuth();
        final demo = DemoProvider();
        await donor.loadProfile('fixture-user');
        await hospital.loadProfile('fixture-owner');
        const boundary = ValueKey('preview');
        final Widget screen = switch (kind) {
          'donor' => DonorHome(loadMatches: (_) async => []),
          'hospital' => const HospitalHome(),
          'login' => const LoginScreen(),
          'donor-portal' => const DemoPortal(hospital: false),
          'hospital-portal' => const DemoPortal(hospital: true),
          _ => CommunitySosScreen(
            request: fixtureRequest(),
            hospitalName: 'Example City Hospital',
            submitLead: (_, name, phone) async {},
          ),
        };
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<DonorProvider>.value(value: donor),
              ChangeNotifierProvider<HospitalProvider>.value(value: hospital),
              ChangeNotifierProvider<AuthProvider>.value(value: auth),
              ChangeNotifierProvider<DemoProvider>.value(value: demo),
            ],
            child: RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.lightTheme,
                home: Stack(
                  fit: StackFit.expand,
                  children: [
                    screen,
                    const Positioned(
                      right: 12,
                      bottom: 82,
                      child: IgnorePointer(
                        child: Material(
                          color: Color(0xFF17212D),
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            child: Text(
                              'Synthetic QA preview',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 10,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (writePreviews) {
          await expectLater(
            find.byKey(boundary),
            matchesGoldenFile(
              '../docs/design/previews/$kind-${width.toInt()}.png',
            ),
          );
        }
        await tester.pumpWidget(const SizedBox());
        donor.dispose();
        hospital.dispose();
        auth.dispose();
        demo.dispose();
      });
    }
  }
  testWidgets('SOS stays usable with large text on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 900),
            textScaler: TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: CommunitySosScreen(
            request: fixtureRequest(),
            hospitalName: 'Example City Hospital',
            submitLead: (_, name, phone) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    expect(find.byType(CheckboxListTile), findsOneWidget);
  });
}
