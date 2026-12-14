import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bloodonor/config/theme/app_theme.dart';
import 'package:bloodonor/features/hospital/data/hospital_service.dart';
import 'package:bloodonor/features/hospital/logic/hospital_provider.dart';
import 'package:bloodonor/features/hospital/presentation/hospital_home.dart';
import 'package:bloodonor/features/hospital/presentation/hospital_analytics.dart';
import 'package:bloodonor/features/hospital/presentation/create_request_screen.dart';
import 'package:bloodonor/features/hospital/presentation/hospital_profile_setup.dart';
import 'package:bloodonor/features/hospital/presentation/request_detail_screen.dart';
import 'package:bloodonor/features/hospital/presentation/leads_screen.dart';
import 'package:bloodonor/shared/models/hospital_profile.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/enums.dart';

final request = BloodRequest(
  id: 'test-request',
  hospitalId: 'test-hospital',
  bloodGroup: BloodGroup.o,
  rhFactor: RhFactor.positive,
  units: 3,
  unitsFulfilled: 1,
  urgency: Urgency.critical,
  createdAt: DateTime(2026),
);

class HospitalDesignService implements HospitalService {
  @override
  Future<HospitalProfile?> getHospitalProfile(String userId) async =>
      HospitalProfile(
        id: 'test-hospital',
        userId: userId,
        hospitalName: 'Test Hospital',
        address: 'Test address',
        verified: true,
      );
  @override
  Future<List<BloodRequest>> getHospitalRequests(String id) async => [request];
  @override
  Future<List<Map<String, dynamic>>> getLeads(String id) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets(
      'hospital overview shows real loaded metrics and responsive navigation $width',
      (t) async {
        t.view.physicalSize = Size(width, 1100);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final p = HospitalProvider(service: HospitalDesignService());
        await p.loadProfile('test-user');
        await t.pumpWidget(
          ChangeNotifierProvider.value(
            value: p,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const HospitalHome(),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.byType(width >= 900 ? NavigationRail : NavigationBar),
          findsOneWidget,
        );
        expect(find.text('Open requests'), findsOneWidget);
        expect(find.text('Units recorded'), findsOneWidget);
        expect(find.text('Hospital verified'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        p.dispose();
      },
    );
  }
  for (final screen in <String, Widget>{
    'analytics': const HospitalAnalytics(),
    'request form': const CreateRequestScreen(),
    'profile form': const HospitalProfileSetup(),
    'detail': RequestDetailScreen(request: request),
    'leads': const LeadsScreen(requestId: 'test-request', bloodGroup: 'O+'),
  }.entries) {
    testWidgets(
      'hospital ${screen.key} fits narrow viewport with larger text',
      (t) async {
        t.view.physicalSize = const Size(390, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final p = HospitalProvider(service: HospitalDesignService());
        await p.loadProfile('test-user');
        await t.pumpWidget(
          ChangeNotifierProvider.value(
            value: p,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: screen.value,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (screen.key == 'leads') {
          expect(find.text('No referrals yet'), findsOneWidget);
        }
        await t.pumpWidget(const SizedBox());
        p.dispose();
      },
    );
  }
}
