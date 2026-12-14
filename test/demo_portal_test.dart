import 'package:bloodonor/config/theme/app_theme.dart';
import 'package:bloodonor/features/auth/presentation/demo_portal.dart';
import 'package:bloodonor/shared/widgets/request_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    required bool hospital,
    double width = 390,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 1000),
            textScaler: TextScaler.linear(scale),
          ),
          child: DemoPortal(hospital: hospital),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final hospital in [false, true]) {
    for (final width in [390.0, 1440.0]) {
      testWidgets(
        '${hospital ? 'hospital' : 'donor'} portal navigation at $width',
        (tester) async {
          await show(tester, hospital: hospital, width: width);
          expect(find.text('Explore your features'), findsOneWidget);
          await tap(tester, 'Features');
          expect(find.text('All your features.'), findsOneWidget);
          expect(
            find.text(hospital ? 'Lead management' : 'Community SOS'),
            findsOneWidget,
          );
          expect(
            find.byType(width >= 900 ? NavigationRail : NavigationBar),
            findsOneWidget,
          );
          await tap(tester, 'Requests');
          expect(find.byType(RequestCard), findsNWidgets(2));
          await tester.ensureVisible(find.byType(RequestCard).first);
          await tester.tap(find.byType(RequestCard).first);
          await tester.pumpAndSettle();
          expect(find.text('Request details'), findsNWidgets(2));
          expect(find.text('Example City Hospital'), findsOneWidget);
          await tap(
            tester,
            hospital ? 'View donor responses' : 'Try accepting in preview',
          );
          expect(find.text('Donation confirmed'), findsWidgets);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final hospital in [false, true]) {
    testWidgets('every feature opens without a backend, hospital=$hospital', (
      tester,
    ) async {
      await show(tester, hospital: hospital);
      await tap(tester, 'Features');
      final features = hospital
          ? [
              'Request tracker',
              'Lead management',
              'Donation confirmation',
              'Ratings',
              'Analytics',
              'Hospital profile',
            ]
          : [
              'My journey',
              'Donation history',
              'Community SOS',
              'Emergency card',
              'Health check',
              'Achievements',
              'Certificates',
              'Cooldown information',
            ];
      for (final feature in features) {
        await tap(tester, feature);
        expect(find.text(feature), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tap(tester, 'Profile');
      for (final feature in ['Notifications', 'Settings']) {
        await tap(tester, feature);
        expect(find.text(feature), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets(
    'sample request creation updates the portal and validates units',
    (tester) async {
      await show(tester, hospital: true);
      await tap(tester, 'Create request');
      final units = find.widgetWithText(TextFormField, 'Required units');
      await tester.enterText(units, '0');
      await tap(tester, 'Save in preview');
      expect(find.text('Enter 1 to 20 units'), findsOneWidget);
      await tester.enterText(units, '4');
      await tap(tester, 'Save in preview');
      expect(find.textContaining('Saved in this preview only'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'Requests');
      expect(find.byType(RequestCard), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sample referral needs consent and is visible in lead management',
    (tester) async {
      await show(tester, hospital: true);
      await tap(tester, 'Lead management');
      await tap(tester, 'Add sample referral');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Referral name'),
        'Sample Friend',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sample phone number'),
        '9000000001',
      );
      await tap(tester, 'Save in preview');
      expect(find.textContaining('Consent is required'), findsOneWidget);
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tap(tester, 'Save in preview');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Sample Friend'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'profile and availability edits stay local and reset in a new portal',
    (tester) async {
      await show(tester, hospital: false);
      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      await tap(tester, 'Profile');
      await tap(tester, 'Edit profile');
      await tester.enterText(find.byType(TextFormField), 'Local Donor');
      await tap(tester, 'Save in preview');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Local Donor'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await show(tester, hospital: false);
      expect(find.text('Alex · Sample profile'), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
    },
  );

  for (final hospital in [false, true]) {
    testWidgets('portal supports narrow large text, hospital=$hospital', (
      tester,
    ) async {
      await show(tester, hospital: hospital, width: 320, scale: 2);
      expect(tester.takeException(), isNull);
      await tap(tester, 'Requests');
      expect(tester.takeException(), isNull);
      await tap(tester, 'Profile');
      expect(tester.takeException(), isNull);
    });
  }
}
