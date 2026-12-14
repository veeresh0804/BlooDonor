import 'package:bloodonor/features/donor/data/donor_achievements_service.dart';
import 'package:bloodonor/features/donor/data/donor_service.dart';
import 'package:bloodonor/features/donor/logic/donor_provider.dart';
import 'package:bloodonor/features/donor/presentation/donor_records_screen.dart';
import 'package:bloodonor/features/donor/presentation/journey_screen.dart';
import 'package:bloodonor/features/donor_journey/data/donor_journey_service.dart';
import 'package:bloodonor/features/donor_journey/logic/donor_journey_provider.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/donor_profile.dart';
import 'package:bloodonor/shared/models/enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _DonorService extends DonorService {
  @override
  Future<DonorProfile?> getDonorProfile(String userId) async => DonorProfile(
    id: 'donor',
    userId: userId,
    bloodGroup: BloodGroup.o,
    rhFactor: RhFactor.negative,
  );
}

class _JourneyService extends DonorJourneyService {
  RequestStatus requestStatus = RequestStatus.active;

  @override
  Future<DonorJourneyState?> getJourney({
    required String requestId,
    required String donorId,
  }) async {
    expect(requestId, 'request');
    expect(donorId, 'donor');
    return (
      status: DonorResponseStatus.delayed,
      requestStatus: requestStatus,
      isCooldownOverride: false,
    );
  }
}

class _RecordsService extends DonorAchievementsService {
  @override
  Future<List<Map<String, dynamic>>> getCertificates(String donorId) async {
    expect(donorId, 'donor');
    return [
      {
        'hospital_name': 'Test hospital',
        'blood_group': 'a-positive',
        'donated_at': '2026-11-21',
        'donation_type': 'whole_blood',
      },
    ];
  }
}

void main() {
  testWidgets(
    'journey reloads saved status and hides writes for a closed request',
    (tester) async {
      final donor = DonorProvider(service: _DonorService());
      final service = _JourneyService();
      final journey = DonorJourneyProvider(service: service);
      addTearDown(donor.dispose);
      addTearDown(journey.dispose);
      await donor.loadProfile('user');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: donor),
            ChangeNotifierProvider.value(value: journey),
          ],
          child: MaterialApp(
            home: JourneyScreen(
              request: BloodRequest(
                id: 'request',
                hospitalId: 'hospital',
                bloodGroup: BloodGroup.a,
                rhFactor: RhFactor.positive,
                units: 1,
                urgency: Urgency.urgent,
                createdAt: DateTime(2026, 11, 22),
              ),
              hospitalName: 'Test hospital',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('I Have Arrived'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Get Directions'),
            )
            .onPressed,
        isNull,
      );

      service.requestStatus = RequestStatus.cancelled;
      await tester.tap(find.byTooltip('Refresh journey'));
      await tester.pumpAndSettle();
      expect(
        find.text('The hospital has closed this request.'),
        findsOneWidget,
      );
      expect(find.text('I Have Arrived'), findsNothing);
    },
  );

  testWidgets('recorded certificate opens with saved metadata', (tester) async {
    final donor = DonorProvider(service: _DonorService());
    addTearDown(donor.dispose);
    await donor.loadProfile('user');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: donor,
        child: MaterialApp(
          home: DonorRecordsScreen(
            donorId: 'donor',
            kind: DonorRecordKind.certificates,
            service: _RecordsService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test hospital'));
    await tester.pumpAndSettle();
    expect(find.text('Test hospital'), findsOneWidget);
    expect(find.text('Whole Blood'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton &&
                  widget.tooltip == 'PDF export is not yet available',
            ),
          )
          .onPressed,
      isNull,
    );
  });
}
